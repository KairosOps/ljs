-- Isolated unit/integration tests for runner.lanes_pool (#1142, B1).
--
-- Drives M.run directly against throwaway ljs spec files (no bin/runner, no
-- dispatcher). Exercises: set-equality across job counts, live streaming,
-- intra-lane per-item isolation (the #1136 sandbox under lanes — the
-- load-bearing Delta-1 assertion), <register>-time error containment, and
-- lane-crash containment.

local lfs = require("lfs")
local lanes_pool = require("runner.lanes_pool")

local function write_spec(dir, name, body)
  local path = dir .. "/" .. name
  local f = assert(io.open(path, "w"))
  f:write(body)
  f:close()
  return path
end

local function make_tmpdir()
  local tmp = os.tmpname()
  os.remove(tmp)
  assert(lfs.mkdir(tmp), "could not mkdir " .. tmp)
  return tmp
end

local function rm_rf(dir)
  if dir and lfs.attributes(dir) then
    for f in lfs.dir(dir) do
      if f ~= "." and f ~= ".." then
        os.remove(dir .. "/" .. f)
      end
    end
    lfs.rmdir(dir)
  end
end

local function with_tmpdir(body)
  local dir = make_tmpdir()
  local ok, err = pcall(body, dir)
  rm_rf(dir)
  if not ok then error(err) end
end

local function item(path)
  return { suite = "ljs", id = path, payload = path }
end

local function capture_handler()
  local h = { records = {}, n = nil, summarized = false }
  function h.suite_start(n) h.n = n end
  function h.test_result(rec) h.records[#h.records + 1] = rec end
  function h.summary(_) h.summarized = true end
  return h
end

local function signature(rec)
  return (rec.status or "?") .. "|" .. (rec.file or "?") .. "|" .. (rec.name or "?")
end

local function record_set(handler)
  local set = {}
  for _, r in ipairs(handler.records) do
    local sig = signature(r)
    set[sig] = (set[sig] or 0) + 1
  end
  return set
end

describe("runner.lanes_pool", function()
  describe("M.run basics", function()
    it("empty item list returns zero summary and calls start/summary with no records", function()
      local h = capture_handler()
      local summary = lanes_pool.run({}, { jobs = 4, handler = h })
      assert.are.equal(0, h.n)
      assert.is_true(h.summarized)
      assert.are.equal(0, #h.records)
      assert.are.same({ pass = 0, fail = 0, error = 0, skip = 0 }, summary)
    end)

    it("jobs defaults to a positive number when omitted/clamped", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "a_spec.lua", [[
          describe("A", function() it("passes", function() assert.is_true(true) end) end)
        ]])
        local h = capture_handler()
        local s1 = lanes_pool.run({ item(tmp .. "/a_spec.lua") }, { handler = h })
        assert.are.equal(1, s1.pass)
        local h2 = capture_handler()
        local s0 = lanes_pool.run({ item(tmp .. "/a_spec.lua") }, { jobs = 0, handler = h2 })
        assert.are.equal(1, s0.pass, "jobs=0 should be clamped to 1")
      end)
    end)
  end)

  describe("set-equality contract", function()
    it("jobs=1 and jobs=N produce the same multiset of (status,file,name)", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "a_spec.lua", [[
          describe("A", function()
            it("one", function() assert.is_true(true) end)
            describe("nested", function()
              it("two", function() assert.are.equal(1, 1) end)
            end)
          end)
        ]])
        write_spec(tmp, "b_spec.lua", [[
          describe("B", function()
            it("three", function() assert.is_true(true) end)
            it("errors", function() error("boom") end)
          end)
        ]])
        local items = { item(tmp .. "/a_spec.lua"), item(tmp .. "/b_spec.lua") }

        local h1 = capture_handler()
        lanes_pool.run(items, { jobs = 1, handler = h1 })
        local h4 = capture_handler()
        lanes_pool.run(items, { jobs = 4, handler = h4 })

        assert.are.same(record_set(h1), record_set(h4),
          "jobs=1 and jobs=N must yield the same set of result records\n"
            .. "jobs=1: " .. #h1.records .. " recs, jobs=N: " .. #h4.records .. " recs")
      end)
    end)
  end)

  describe("live streaming", function()
    it("a fast item's record is emitted before a slow item finishes", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "fast_spec.lua", [[
          describe("fast", function()
            it("finishes immediately", function() assert.is_true(true) end)
          end)
        ]])
        write_spec(tmp, "slow_spec.lua", [[
          describe("slow", function()
            it("sleeps", function() os.execute("sleep 2") assert.is_true(true) end)
          end)
        ]])
        local items = { item(tmp .. "/fast_spec.lua"), item(tmp .. "/slow_spec.lua") }

        local h = capture_handler()
        local t_first
        function h.test_result(rec)
          h.records[#h.records + 1] = rec
          if not t_first then t_first = os.time() end
        end
        local t0 = os.time()
        lanes_pool.run(items, { jobs = 2, handler = h })
        assert.is_truthy(t_first, "expected at least one record")
        local elapsed = os.difftime(t_first, t0)
        assert.is_true(elapsed < 2,
          "first record took " .. tostring(elapsed) .. "s; streaming not working (expected < 2s)")
      end)
    end)
  end)

  describe("per-item isolation under lanes (Delta-1, load-bearing)", function()
    it("item A's transpiled JS global does not leak to item B on the same lane", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "a_spec.lua", [[
          local H = require("test.helpers.transpile")
          describe("A", function()
            it("writes a JS global", function()
              H.run_js("__ljs_lane_marker = 1;")
            end)
          end)
        ]])
        write_spec(tmp, "b_spec.lua", [[
          describe("B", function()
            it("sees a fresh _G (no leak from A)", function()
              assert.is_nil(rawget(_G, "__ljs_lane_marker"))
            end)
          end)
        ]])
        local items = {
          item(tmp .. "/a_spec.lua"),
          item(tmp .. "/b_spec.lua"),
        }
        local h = capture_handler()
        local summary = lanes_pool.run(items, { jobs = 1, handler = h })
        assert.are.equal(2, summary.pass,
          "both items must pass under jobs=1 (same lane in sequence); got:\n"
            .. table.concat((function()
              local out = {}
              for _, r in ipairs(h.records) do
                out[#out + 1] = r.status .. " " .. r.name .. (r.message and (" - " .. r.message) or "")
              end
              return out
            end)()), "\n")
        assert.are.equal(0, summary.error)
      end)
    end)
  end)

  describe("<register>-time error containment", function()
    it("a register-time throw yields one <register> error record; other items pass", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "hook_spec.lua", [[
          before_each(function() end)
          describe("Hooks", function()
            it("never runs", function() end)
          end)
        ]])
        write_spec(tmp, "ok_spec.lua", [[
          describe("OK", function() it("passes", function() assert.is_true(true) end) end)
        ]])
        local items = { item(tmp .. "/hook_spec.lua"), item(tmp .. "/ok_spec.lua") }
        local h = capture_handler()
        local summary = lanes_pool.run(items, { jobs = 2, handler = h })

        local register_errors = 0
        for _, r in ipairs(h.records) do
          if r.status == "error" and r.name == "<register>" then
            register_errors = register_errors + 1
          end
        end
        assert.are.equal(1, register_errors,
          "expected exactly one <register> error record; got " .. register_errors)
        assert.are.equal(1, summary.error)
        assert.are.equal(1, summary.pass, "the other item should still pass")
      end)
    end)
  end)

  describe("lane-crash containment", function()
    it("a lane that errors is surfaced as one <lane> error record; the run continues", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "ok_spec.lua", [[
          describe("OK", function() it("passes", function() assert.is_true(true) end) end)
        ]])
        local items = {
          42,
          item(tmp .. "/ok_spec.lua"),
        }
        local h = capture_handler()
        local summary = lanes_pool.run(items, { jobs = 2, handler = h })

        local lane_errors = 0
        for _, r in ipairs(h.records) do
          if r.status == "error" and r.name == "<lane>" then
            lane_errors = lane_errors + 1
          end
        end
        assert.are.equal(1, lane_errors,
          "expected one synthetic <lane> error record for the crashed lane; got " .. lane_errors)
        assert.are.equal(1, summary.error)
        assert.are.equal(1, summary.pass, "the well-formed item should still pass")
      end)
    end)

    it("real crash with no surviving lanes (jobs=1) respawns and completes", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "ok_spec.lua", [[
          describe("OK", function() it("passes", function() assert.is_true(true) end) end)
        ]])
        local items = {
          42,
          item(tmp .. "/ok_spec.lua"),
        }
        local h = capture_handler()
        local summary = lanes_pool.run(items, { jobs = 1, handler = h })

        local lane_errors = 0
        for _, r in ipairs(h.records) do
          if r.status == "error" and r.name == "<lane>" then
            lane_errors = lane_errors + 1
          end
        end
        assert.are.equal(1, lane_errors,
          "expected one <lane> error record for the crashed lane; got " .. lane_errors)
        assert.are.equal(1, summary.error)
        assert.are.equal(1, summary.pass, "the respawned lane should pick up the remaining ok item")
      end)
    end)

    it("all lanes crash with remaining items (jobs=2, n=3) terminates", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "ok_spec.lua", [[
          describe("OK", function() it("passes", function() assert.is_true(true) end) end)
        ]])
        local items = {
          42,
          42,
          item(tmp .. "/ok_spec.lua"),
        }
        local h = capture_handler()
        local summary = lanes_pool.run(items, { jobs = 2, handler = h })

        local lane_errors = 0
        for _, r in ipairs(h.records) do
          if r.status == "error" and r.name == "<lane>" then
            lane_errors = lane_errors + 1
          end
        end
        assert.are.equal(2, lane_errors,
          "expected two <lane> error records; got " .. lane_errors)
        assert.are.equal(2, summary.error)
        assert.are.equal(1, summary.pass, "a respawned lane should pick up the remaining ok item")
      end)
    end)
  end)

  describe("hang containment (per-item watchdog)", function()
    it("a pure-Lua hang yields exactly one <hang> error; the other item still passes", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "hang_spec.lua", [[
          describe("Hang", function()
            it("hangs forever", function() while true do end end)
          end)
        ]])
        write_spec(tmp, "ok_spec.lua", [[
          describe("OK", function() it("passes", function() assert.is_true(true) end) end)
        ]])
        local items = { item(tmp .. "/hang_spec.lua"), item(tmp .. "/ok_spec.lua") }
        local h = capture_handler()
        local summary = lanes_pool.run(items, {
          jobs = 2, handler = h, timeout = 2,
        })

        local hang_errors = 0
        for _, r in ipairs(h.records) do
          if r.status == "error" and r.name == "<hang>" then
            hang_errors = hang_errors + 1
          end
        end
        assert.are.equal(1, hang_errors,
          "expected exactly one <hang> error record; got " .. hang_errors)
        assert.are.equal(1, summary.error)
        assert.are.equal(1, summary.pass, "the other item should still pass")
      end)
    end)

    it("watchdog fires with no parallelism (jobs=1)", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "hang_spec.lua", [[
          describe("Hang", function()
            it("hangs forever", function() while true do end end)
          end)
        ]])
        write_spec(tmp, "ok_spec.lua", [[
          describe("OK", function() it("passes", function() assert.is_true(true) end) end)
        ]])
        local items = { item(tmp .. "/hang_spec.lua"), item(tmp .. "/ok_spec.lua") }
        local h = capture_handler()
        local summary = lanes_pool.run(items, {
          jobs = 1, handler = h, timeout = 2,
        })

        local hang_errors = 0
        for _, r in ipairs(h.records) do
          if r.status == "error" and r.name == "<hang>" then
            hang_errors = hang_errors + 1
          end
        end
        assert.are.equal(1, hang_errors,
          "expected exactly one <hang> error record (jobs=1); got " .. hang_errors)
        assert.are.equal(1, summary.error)
        assert.are.equal(1, summary.pass, "the other item should still pass (jobs=1)")
      end)
    end)
  end)
end)
