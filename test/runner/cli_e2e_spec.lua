-- End-to-end subprocess tests for bin/runner (#1121).
--
-- Spawns `bin/runner --suite=ljs --root=<tmp>` against throwaway spec files to
-- exercise the full register/collect/run seam + gtest output. Asserts exit
-- codes and key output markers. Isolation: each invocation is a fresh
-- subprocess, so the test process's _G / package.loaded are untouched.

local lfs = require("lfs")

-- Resolve bin/runner as a path relative to the busted CWD (repo root).
local RUNNER = "bin/runner"

-- Write a spec file under `dir` with the given content; return its full path.
local function write_spec(dir, name, body)
  local path = dir .. "/" .. name
  local f = assert(io.open(path, "w"))
  f:write(body)
  f:close()
  return path
end

-- Run bin/runner with the given args; return (exit_code, combined_output).
local function run(args)
  local cmd = "lua " .. RUNNER .. " " .. table.concat(args, " ")
  local p = io.popen(cmd .. ' 2>&1; printf "\\n__EXIT__%d" "$?"', "r")
  local out = p:read("*a")
  p:close()
  local code_str = out:match("__EXIT__(%d+)%s*$")
  out = out:gsub("__EXIT__%d+%s*$", "")
  return tonumber(code_str) or -1, out
end

-- Create a fresh tmp dir; the caller is responsible for cleanup.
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

describe("bin/runner end-to-end", function()
  describe("--list", function()
    it("prints each discovered work-item id (file path for ljs)", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "alpha_spec.lua", [[
        describe("Alpha", function()
          it("passes", function() assert.is_true(true) end)
        end)
      ]])
        local code, out = run({ "--list", "--suite=ljs", "--root=" .. tmp })
        assert.are.equal(0, code)
        assert.is_truthy(out:find(tmp .. "/alpha_spec%.lua"),
          "should print the discovered file id; got:\n" .. out)
      end)
    end)
  end)

  describe("all-passing spec", function()
    it("exits 0 and emits gtest [       OK ] lines", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "ok_spec.lua", [[
        describe("OK Group", function()
          it("passes a basic equality", function()
            assert.are.equal(1, 1)
          end)
          describe("nested", function()
            it("also passes", function()
              assert.is_true(true)
            end)
          end)
        end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp })
        assert.are.equal(0, code)
        assert.is_truthy(out:find("%[       OK %]"),
          "should emit an OK line; got:\n" .. out)
        assert.is_truthy(out:find("%[  PASSED  %] 2 tests"),
          "should report 2 passed; got:\n" .. out)
        -- No failure markers.
        assert.is_falsy(out:find("%[  FAILED  %]"))
        assert.is_falsy(out:find("%[  ERROR   %]"))
      end)
    end)
  end)

  describe("spec with a failure", function()
    it("exits 1 and emits a gtest [  FAILED  ] line", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "fail_spec.lua", [[
        describe("Fail Group", function()
          it("fails an assertion", function()
            assert.are.equal(4, 5)
          end)
        end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp })
        assert.are.equal(1, code)
        assert.is_truthy(out:find("%[  FAILED  %]"),
          "should emit a FAILED line; got:\n" .. out)
        assert.is_truthy(out:find("fails an assertion"),
          "should name the failing test; got:\n" .. out)
      end)
    end)

    it("an error() inside a body exits 1 and emits [  ERROR   ]", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "err_spec.lua", [[
        describe("Err Group", function()
          it("errors out", function()
            error("kaboom")
          end)
        end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp })
        assert.are.equal(1, code)
        assert.is_truthy(out:find("%[  ERROR   %]"),
          "should emit an ERROR line; got:\n" .. out)
        assert.is_truthy(out:find("kaboom"),
          "should carry the error message; got:\n" .. out)
      end)
    end)
  end)

  describe("--filter narrows discovery", function()
    it("keeps only matching work items", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "keep_spec.lua", [[
        describe("Keep", function()
          it("passes", function() assert.is_true(true) end)
        end)
      ]])
        write_spec(tmp, "drop_spec.lua", [[
        describe("Drop", function()
          it("passes", function() assert.is_true(true) end)
        end)
      ]])
        -- --list is the cheapest observable: only keep_spec's id appears.
        local code, out = run({
          "--list", "--suite=ljs", "--root=" .. tmp, "--filter=keep_spec",
        })
        assert.are.equal(0, code)
        assert.is_truthy(out:find("keep_spec%.lua"),
          "keep_spec should be present; got:\n" .. out)
        assert.is_falsy(out:find("drop_spec%.lua"),
          "drop_spec should be filtered out; got:\n" .. out)
      end)
    end)
  end)

  describe("multiple files", function()
    it("emits per-file boundary lines and a correct file count", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "a_spec.lua", [[
        describe("A", function() it("passes", function() end) end)
      ]])
        write_spec(tmp, "b_spec.lua", [[
        describe("B", function() it("passes", function() end) end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp })
        assert.are.equal(0, code)
        -- The summary line: "N tests from M test files ran."
        local files_str = out:match("from (%d+) test files? ran")
        assert.is_truthy(files_str, "summary should report file count; got:\n" .. out)
        assert.are.equal(2, tonumber(files_str))
      end)
    end)
  end)

  describe("--jobs parallel", function()
    it("--jobs=2 runs successfully via the orchestrator (no longer gated)", function()
      with_tmpdir(function(tmp)
        write_spec(tmp, "ok_spec.lua", [[
        describe("OK", function() it("passes", function() assert.is_true(true) end) end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp, "--jobs=2" })
        assert.are.equal(0, code,
          "--jobs=2 should run via the orchestrator and exit 0; got:\n" .. out)
        assert.is_truthy(out:find("%[       OK %]"),
          "should emit an OK line; got:\n" .. out)
      end)
    end)
  end)

  describe("collect-error synthetic record", function()
    it("a spec that throws at register-time yields an error record, exit 1", function()
      with_tmpdir(function(tmp)
        -- A spec whose top-level body calls a global that doesn't exist in the
        -- worker env (before_each is busted-only; #1117 D5 minimal env) forces
        -- the pcall(collect, register) branch in bin/runner. The synthetic
        -- record has name '<register>', status=error, line=0.
        write_spec(tmp, "hook_spec.lua", [[
        before_each(function() end)
        describe("Hooks", function()
          it("never runs", function() end)
        end)
      ]])
        local code, out = run({ "--suite=ljs", "--root=" .. tmp })
        assert.are.equal(1, code)
        assert.is_truthy(out:find("%[  ERROR   %]"),
          "should emit an ERROR line for the synthetic record; got:\n" .. out)
        assert.is_truthy(out:find("<register>"),
          "synthetic record should be named '<register>'; got:\n" .. out)
      end)
    end)
  end)
end)
