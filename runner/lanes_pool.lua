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

local lanes = require("lanes").configure({ with_timers = false })

local M = {}

local function lane_main(work_q, results, job_id)
  local ok, err = xpcall(function()
    local definition = require("runner.definition")
    local executor = require("runner.executor")
    local suite_mod = require("runner.suite")
    local assert_mod = require("luassert")

    local function synth(suite, file, name, msg)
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

    while true do
      local key, item = work_q:receive(nil, "item", "stop")
      if key == "stop" then
        break
      end

      local suite = item.suite
      local file = item.id
      local on_record = function(rec) results:send("rec", rec) end

      definition.reset()
      local env = executor.make_worker_env(definition, assert_mod)

      local cok, tree_or_err = pcall(definition.collect, function()
        suite_mod.get(suite).register(item, env)
      end)

      if cok then
        executor.run(tree_or_err, { suite = suite, file = file }, on_record)
      else
        on_record(synth(suite, file, "<register>", tree_or_err))
      end
    end
  end, function(e)
    return tostring(e)
  end)

  if ok then
    results:send("lane_done", { job = job_id })
  else
    results:send("lane_err", { job = job_id, err = err })
  end
end

function M.run(work_items, opts)
  opts = opts or {}
  local jobs = opts.jobs or 4
  if jobs < 1 then jobs = 1 end
  local handler = opts.handler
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

  local handles = {}
  for j = 1, jobs do
    handles[j] = gen(work_q, results, j)
  end

  local done = 0
  while done < jobs do
    local key, val = results:receive(nil, "rec", "lane_done", "lane_err")
    if key == "rec" then
      if handler then handler.test_result(val) end
      local st = val.status
      if st == "pass" then summary.pass = summary.pass + 1
      elseif st == "fail" then summary.fail = summary.fail + 1
      elseif st == "error" then summary.error = summary.error + 1
      elseif st == "skip" then summary.skip = summary.skip + 1 end
    elseif key == "lane_done" then
      done = done + 1
    elseif key == "lane_err" then
      local rec = {
        suite = "?",
        file = "?",
        describe_path = {},
        name = "<lane>",
        status = "error",
        duration_ms = 0,
        message = "lane " .. tostring(val.job) .. " crashed: " .. tostring(val.err),
        trace = nil,
        line = 0,
      }
      if handler then handler.test_result(rec) end
      summary.error = summary.error + 1
      done = done + 1
    end
  end

  for _, h in ipairs(handles) do
    pcall(function() return h[1] end)
  end

  if handler then handler.summary(nil) end
  return summary
end

return M
