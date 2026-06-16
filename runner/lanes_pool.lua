-- runner.lanes_pool — parallel test-runner dispatcher (Lua Lanes substrate).
--
-- Spawns `jobs` OS threads (lanes), each with its own Lua state, fed from a
-- shared work-queue linda; each lane streams result records back over a
-- results linda via the executor's on_record seam (#1137). True per-test
-- streaming, one process (Ctrl+C kills everything — no orphaned workers), no
-- shell/tmpfile/wire-protocol.
--
-- LAYERING: module-level imports are stdlib + lanes ONLY. runner.* and luassert
-- are required INSIDE each lane body (lanes inherit the parent's package.path,
-- so require("runner.*") resolves identically). The output handler is passed in
-- via opts; the parent (bin/runner) wires the layers.
--
-- Per-item isolation relies on #1136's helper load() sandbox: a lane processes
-- MANY items in its lifetime sharing one Lua state, but each item's transpiled
-- JS executes in a fresh load() env (not the lane's _G), so intra-lane global
-- writes do not leak across items.
--
-- PROTOCOL: each lane tags every results message with its unique monotonic
-- `lane_id` so the parent can attribute activity (and, with the hang watchdog,
-- per-lane deadlines). Message slots: "started" (picked up an item), "rec"
-- (per-test record), "item_done" (item finished), "lane_done" (clean exit on
-- stop sentinel), "lane_err" (xpcall caught an error).

local lanes = require("lanes").configure({ with_timers = false })

local M = {}

local HOOKCOUNT = 1000
local CANCEL_TIMEOUT = 2.0

local now = lanes.now_secs

local function item_field(item, field)
  if type(item) == "table" then
    return item[field]
  end
  return nil
end

local function synth_err(suite, file, name, msg)
  return {
    suite = suite,
    file = file,
    describe_path = {},
    name = name,
    status = "error",
    duration_ms = 0,
    message = tostring(msg),
    trace = nil,
    line = 0,
  }
end

local function synth_lane_err(lane_id, item, err)
  local suite = item_field(item, "suite") or "?"
  local file = item_field(item, "id") or "?"
  return synth_err(suite, file, "<lane>",
    "lane " .. tostring(lane_id) .. " crashed: " .. tostring(err))
end

local function synth_hang(item, timeout)
  local suite = item_field(item, "suite") or "?"
  local file = item_field(item, "id") or "?"
  return {
    suite = suite,
    file = file,
    describe_path = {},
    name = "<hang>",
    status = "error",
    duration_ms = math.floor(timeout * 1000),
    message = "spec exceeded --timeout=" .. timeout .. "s (hang watchdog)",
    trace = nil,
    line = 0,
  }
end

local function lane_main(work_q, results, lane_id)
  local ok, err = xpcall(function()
    local definition = require("runner.definition")
    local executor = require("runner.executor")
    local suite_mod = require("runner.suite")
    local assert_mod = require("luassert")

    while true do
      local key, item = work_q:receive(nil, "item", "stop")
      if key == "stop" then
        break
      end

      results:send("started", { lane_id = lane_id, item = item })

      local suite = item.suite
      local file = item.id
      local on_record = function(rec)
        results:send("rec", { lane_id = lane_id, rec = rec })
      end

      definition.reset()
      local env = executor.make_worker_env(definition, assert_mod)

      local cok, tree_or_err = pcall(definition.collect, function()
        suite_mod.get(suite).register(item, env)
      end)

      if cok then
        executor.run(tree_or_err, { suite = suite, file = file }, on_record)
      else
        on_record(synth_err(suite, file, "<register>", tree_or_err))
      end

      results:send("item_done", { lane_id = lane_id, item_id = file })
    end
  end, function(e)
    return e
  end)

  if ok then
    results:send("lane_done", { lane_id = lane_id })
  else
    results:send("lane_err", { lane_id = lane_id, err = err })
  end
end

function M.run(work_items, opts)
  opts = opts or {}
  local jobs = opts.jobs or 4
  if jobs < 1 then jobs = 1 end
  local handler = opts.handler
  local hang_timeout = opts.timeout or 300
  if hang_timeout < 1 then hang_timeout = 1 end
  local n = #work_items

  local summary = { pass = 0, fail = 0, error = 0, skip = 0 }

  if handler then handler.suite_start(n) end
  if n == 0 then
    if handler then handler.summary(nil) end
    return summary
  end

  local work_q = lanes.linda{ name = "work_q" }
  local results = lanes.linda{ name = "results" }

  for i = 1, n do
    work_q:send("item", work_items[i])
  end
  for _ = 1, jobs do
    work_q:send("stop", true)
  end

  local gen = lanes.gen("*",
    { required = { "runner.definition", "runner.executor", "runner.suite", "luassert" } },
    lane_main)

  local lane_state = {}
  local handles = {}
  local next_lane_id = 0

  local function spawn_lane(slot)
    next_lane_id = next_lane_id + 1
    local id = next_lane_id
    local h = gen(work_q, results, id)
    lane_state[id] = {
      handle = h,
      slot = slot,
      current_item = nil,
      started_at = nil,
      dead = false,
      terminated = false,
    }
    handles[#handles + 1] = h
    return id
  end

  for j = 1, jobs do
    spawn_lane(j)
  end

  local function next_timeout()
    local earliest
    for _, st in pairs(lane_state) do
      if not st.terminated and not st.dead and st.started_at then
        local d = st.started_at + hang_timeout
        if not earliest or d < earliest then
          earliest = d
        end
      end
    end
    if not earliest then
      return nil
    end
    local remaining = earliest - now()
    if remaining < 0 then remaining = 0 end
    return remaining
  end

  local accounted = 0
  local lanes_alive = jobs

  while accounted < n or lanes_alive > 0 do
    local wait = next_timeout()
    local key, val = results:receive(wait, "started", "rec", "item_done", "lane_done", "lane_err")

    if key == nil then
      local clock = now()
      for id, st in pairs(lane_state) do
        if not st.terminated and not st.dead and st.started_at
           and (st.started_at + hang_timeout) <= clock then
          local rec = synth_hang(st.current_item, hang_timeout)
          if handler then handler.test_result(rec) end
          summary.error = summary.error + 1
          accounted = accounted + 1
          st.dead = true
          st.started_at = nil
          local ok_cancel, reason = st.handle:cancel("line", HOOKCOUNT, CANCEL_TIMEOUT)
          if ok_cancel == false and reason == "timeout" then
            st.handle:cancel("all", HOOKCOUNT, 5.0)
          end
          spawn_lane(st.slot)
        end
      end

    elseif key == "started" then
      local st = lane_state[val.lane_id]
      if st and not st.dead then
        st.current_item = val.item
        st.started_at = now()
      end

    elseif key == "rec" then
      local st = lane_state[val.lane_id]
      if st and not st.dead then
        if handler then handler.test_result(val.rec) end
        local status = val.rec.status
        if status == "pass" then summary.pass = summary.pass + 1
        elseif status == "fail" then summary.fail = summary.fail + 1
        elseif status == "error" then summary.error = summary.error + 1
        elseif status == "skip" then summary.skip = summary.skip + 1
        else summary.error = summary.error + 1 end
        st.started_at = now()
      end

    elseif key == "item_done" then
      local st = lane_state[val.lane_id]
      if st and not st.dead then
        st.current_item = nil
        st.started_at = nil
        accounted = accounted + 1
      end

    elseif key == "lane_done" then
      local st = lane_state[val.lane_id]
      if st and not st.terminated then
        st.terminated = true
        lanes_alive = lanes_alive - 1
      end

    elseif key == "lane_err" then
      local st = lane_state[val.lane_id]
      if st and not st.terminated then
        st.terminated = true
        lanes_alive = lanes_alive - 1
        if not st.dead and val.err ~= lanes.cancel_error then
          local rec = synth_lane_err(val.lane_id, st.current_item, val.err)
          if handler then handler.test_result(rec) end
          summary.error = summary.error + 1
          accounted = accounted + 1
          spawn_lane(st.slot)
        end
      end
    end
  end

  for _, h in ipairs(handles) do
    pcall(function() return h[1] end)
  end

  if handler then handler.summary(nil) end
  return summary
end

return M
