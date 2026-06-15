-- End-to-end subprocess tests for the parallel orchestrator (#1122).
--
-- Drives bin/runner --jobs=N against throwaway spec files to exercise the full
-- parent/worker pipeline: items-file fan-out, per-item subprocess isolation,
-- stable submission-order emission, and crash/hang containment. Each
-- invocation is a fresh parent subprocess (its own pool of worker subprocesses).

local lfs = require("lfs")

local RUNNER = "bin/runner"

local function write_spec(dir, name, body)
  local path = dir .. "/" .. name
  local f = assert(io.open(path, "w"))
  f:write(body)
  f:close()
  return path
end

local function run(args)
  local cmd = "lua " .. RUNNER .. " " .. table.concat(args, " ")
  local p = io.popen(cmd .. ' 2>&1; printf "\\n__EXIT__%d" "$?"', "r")
  local out = p:read("*a")
  p:close()
  local code_str = out:match("__EXIT__(%d+)%s*$")
  out = out:gsub("__EXIT__%d+%s*$", "")
  return tonumber(code_str) or -1, out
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

-- Inlined per-test tmpdir lifecycle (replaces busted before_each/after_each).
local function with_tmpdir(body)
  local dir = make_tmpdir()
  local ok, err = pcall(body, dir)
  rm_rf(dir)
  if not ok then error(err) end
end

-- Mask every "(N.NN ms...)" per-test timing field AND the summary's
-- "(ran in Ns)" wall-clock seconds so comparison ignores run-to-run noise.
local function mask_timing(out)
  out = out:gsub("%(%d+%.%d+ ms[^)]*%)", "(T ms)")
  out = out:gsub("%(ran in %d+s%)", "(ran in Ts)")
  return out
end

-- True iff some line of `out` begins with `prefix` (a status prefix like
-- "PASS " or "FAIL "). Robust to the prefix appearing at the very start.
local function has_line(out, prefix)
  if out:sub(1, #prefix) == prefix then
    return true
  end
  return out:find("\n" .. prefix, 1, true) ~= nil
end

-- Return a shallow copy of `arr` with `extra` appended.
local function with_arg(arr, extra)
  local out = {}
  for i = 1, #arr do out[i] = arr[i] end
  out[#out + 1] = extra
  return out
end

describe("bin/runner parallel orchestrator (end-to-end)", function()
  describe("--jobs=2 happy paths", function()
    it("all-passing specs exit 0 with PASS lines", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "a_spec.lua", [[
        describe("A", function()
          it("passes one", function() assert.is_true(true) end)
          it("passes two", function() assert.are.equal(1, 1) end)
        end)
      ]])
        write_spec(tmp, "b_spec.lua", [[
        describe("B", function()
          it("also passes", function() assert.is_true(true) end)
        end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp, "--jobs=2" })
        assert.are.equal(0, code, "should exit 0; got:\n" .. out)
        assert.is_truthy(has_line(out, "PASS "), "should emit PASS lines; got:\n" .. out)
        assert.is_truthy(out:find("3 passed,", 1, true),
          "should report 3 passed; got:\n" .. out)
        assert.is_falsy(has_line(out, "FAIL "))
      end)
    end)

    it("a failing spec exits 1 with a FAIL line", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "ok_spec.lua", [[
        describe("OK", function() it("passes", function() assert.is_true(true) end) end)
      ]])
        write_spec(tmp, "bad_spec.lua", [[
        describe("Bad", function()
          it("fails", function() assert.are.equal(4, 5) end)
        end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp, "--jobs=2" })
        assert.are.equal(1, code, "should exit 1; got:\n" .. out)
        assert.is_truthy(has_line(out, "FAIL "), "should emit a FAIL line; got:\n" .. out)
        -- The passing item still passed (other slot, isolated).
        assert.is_truthy(has_line(out, "PASS "))
      end)
    end)
  end)

  describe("streaming: records appear as workers complete (not buffered to the end)", function()
    -- The one-line-per-test format is self-contained per test, so the orchestrator
    -- must STREAM each work item's records the moment its worker finishes, not
    -- buffer everything and dump at the end. This test asserts the first result
    -- line appears well before the whole run completes: a slow spec (sleep) is
    -- placed alongside a fast one; under streaming, the fast spec's PASS line
    -- appears while the slow spec is still running.
    it("first result line appears before the slowest spec finishes", function()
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
        -- Read the parent's stdout incrementally; capture time to first result
        -- line. (bin/runner's setup_lua_path resolves modules from its own
        -- location, so no LUA_PATH prefix is needed — same as the run() helper.)
        local p = io.popen("lua " .. RUNNER .. " --suite=ljs --root=" .. tmp .. " --jobs=2", "r")
        local t0 = os.clock()
        local first_line = p:read("*l") -- blocks until the FIRST line is flushed
        local t_first = os.clock() - t0
        p:read("*a") -- drain the rest so the process exits cleanly
        p:close()
        -- Under streaming, the fast spec's line appears within ~1s (worker spawn
        -- + the fast test), far before the slow spec's 2s sleep. Under the old
        -- buffer-all behavior, nothing would appear until BOTH specs finished
        -- (>2s). Assert a comfortable margin below the slow spec's runtime.
        assert.is_string(first_line)
        assert.truthy(first_line:match("^PASS") or first_line:match("^FAIL") or first_line:match("^ERROR"),
          "first line should be a result line, got: " .. tostring(first_line))
        assert.is_true(t_first < 1.5,
          "first result line took " .. tostring(t_first) .. "s — streaming not working (expected < 1.5s)")
      end)
    end)
  end)

  describe("order independence (set-equality contract)", function()
    it("--jobs=1 and --jobs=4 produce the same SET of masked lines", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "a_spec.lua", [[
        describe("A", function()
          it("passes one", function() assert.is_true(true) end)
          describe("nested", function()
            it("passes two", function() assert.are.equal(1, 1) end)
          end)
        end)
      ]])
        write_spec(tmp, "b_spec.lua", [[
        describe("B", function()
          it("passes three", function() assert.is_true(true) end)
          it("errors", function() error("boom") end)
        end)
      ]])
        local args = { "--suite=ljs", "--root=" .. tmp }
        local _, out1 = run(with_arg(args, "--jobs=1"))
        local _, out4 = run(with_arg(args, "--jobs=4"))
        local function sorted_lines(out)
          local lines = {}
          for line in (mask_timing(out) .. "\n"):gmatch("([^\n]*)\n") do
            if line ~= "" then lines[#lines + 1] = line end
          end
          table.sort(lines)
          return lines
        end
        assert.are.same(sorted_lines(out1), sorted_lines(out4),
          "masked --jobs=1 and --jobs=4 outputs should be set-equal\n"
            .. "--- jobs=1 ---\n" .. out1 .. "\n--- jobs=4 ---\n" .. out4)
      end)
    end)
  end)

  describe("per-item isolation (Delta-1 microcosm)", function()
    it("spec A pollutes _G; spec B asserts it is nil — BOTH pass under --jobs=2", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "a_spec.lua", [[
        describe("A", function()
          it("leaks a global", function()
            _G.leaked = "x"
            assert.are.equal("x", _G.leaked)
          end)
        end)
      ]])
        write_spec(tmp, "b_spec.lua", [[
        describe("B", function()
          it("sees a fresh _G", function()
            assert.is_nil(_G.leaked)
          end)
        end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp, "--jobs=2" })
        assert.are.equal(0, code,
          "both specs should pass (fresh _G per item); got:\n" .. out)
        assert.is_truthy(out:find("2 passed,", 1, true),
          "both tests should pass; got:\n" .. out)
      end)
    end)
  end)

  describe("crash containment", function()
    it("a spec that os.exit(99) yields an error record; the other item passes", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "crash_spec.lua", [[
        describe("Crash", function()
          it("crashes the worker", function() os.exit(99) end)
        end)
      ]])
        write_spec(tmp, "ok_spec.lua", [[
        describe("OK", function() it("passes", function() assert.is_true(true) end) end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp, "--jobs=2" })
        assert.are.equal(1, code, "should exit 1 (one error); got:\n" .. out)
        assert.is_truthy(has_line(out, "ERROR "),
          "should synthesize an ERROR record for the crash; got:\n" .. out)
        assert.is_truthy(has_line(out, "PASS "),
          "the other item should still pass; got:\n" .. out)
      end)
    end)
  end)

  describe("hang containment (timeout)", function()
    it("a hanging spec is killed by --timeout; the other item still passes", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "hang_spec.lua", [[
        describe("Hang", function()
          it("hangs forever", function() while true do end end)
        end)
      ]])
        write_spec(tmp, "ok_spec.lua", [[
        describe("OK", function() it("passes", function() assert.is_true(true) end) end)
      ]])
        local code, out = run({
          "--suite=ljs", "--root=" .. tmp, "--jobs=2", "--timeout=2",
        })
        assert.are.equal(1, code, "should exit 1 (one error); got:\n" .. out)
        assert.is_truthy(has_line(out, "ERROR "),
          "should synthesize an ERROR record for the hang; got:\n" .. out)
        assert.is_truthy(has_line(out, "PASS "),
          "the other item should still pass; got:\n" .. out)
      end)
    end)
  end)
end)
