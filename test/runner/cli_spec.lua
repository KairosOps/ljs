-- Arg-parsing + flag-behavior tests for bin/runner (#1121).
--
-- Pure CLI surface: exit codes, stderr/stdout text, and observable
-- side-effects of flag parsing. Exercises bin/runner via subprocess so the
-- test process's globals / package.loaded are untouched.
--
-- These tests assert CLI behavior; end-to-end discovery/run behavior is in
-- cli_e2e_spec.lua.

local function run(args)
  -- args: array of CLI arg strings (already shell-safe in these tests).
  -- Returns exit_code (number) and combined stdout+stderr (string).
  local quoted = {}
  for i, a in ipairs(args) do
    -- Wrap values containing spaces in single quotes; bare flags pass through.
    if a:find(" ", 1, true) or a:find("'", 1, true) then
      quoted[i] = "'" .. a .. "'"
    else
      quoted[i] = a
    end
  end
  local cmd = "lua bin/runner " .. table.concat(quoted, " ")
  local p = io.popen(cmd .. ' 2>&1; printf "\\n__EXIT__%d" "$?"', "r")
  local out = p:read("*a")
  p:close()
  local code_str = out:match("__EXIT__(%d+)%s*$")
  out = out:gsub("__EXIT__%d+%s*$", "")
  return tonumber(code_str) or -1, out
end

describe("bin/runner CLI", function()
  describe("--help / -h", function()
    it("exits 0 with --help", function()
      local code, out = run({ "--help" })
      assert.are.equal(0, code)
      assert.is_truthy(out:lower():find("usage"), "should print usage; got:\n" .. out)
    end)

    it("exits 0 with -h alias", function()
      local code = run({ "-h" })
      assert.are.equal(0, code)
    end)
  end)

  describe("unknown flag", function()
    it("exits 2 and names the flag on stderr", function()
      local code, out = run({ "--bogus-flag" })
      assert.are.equal(2, code)
      assert.is_truthy(out:find("unknown flag"), "should mention 'unknown flag'; got:\n" .. out)
      assert.is_truthy(out:find("%-%-bogus%-flag"), "should echo the bad flag; got:\n" .. out)
    end)

    it("exits 2 on a positional arg (not a flag)", function()
      local code = run({ "positional_arg" })
      assert.are.equal(2, code)
    end)
  end)

  describe("--jobs (lanes_pool)", function()
    it("omitted defaults to 4 and runs via lanes_pool (exit 0 on empty run)", function()
      -- --list against a nonexistent root yields 0 items, exit 0.
      local code = run({ "--list", "--suite=ljs", "--root=does/not/exist" })
      assert.are.equal(0, code)
    end)

    it("--jobs=1 runs via lanes_pool (exit 0)", function()
      local code = run({ "--list", "--suite=ljs", "--jobs=1", "--root=does/not/exist" })
      assert.are.equal(0, code)
    end)

    it("--jobs=0 is clamped to 1 (exit 0)", function()
      local code = run({ "--list", "--suite=ljs", "--jobs=0", "--root=does/not/exist" })
      assert.are.equal(0, code)
    end)

    it("--jobs=2 is accepted (runs via lanes_pool; exit 0 on empty run)", function()
      local code, out = run({ "--suite=ljs", "--jobs=2", "--root=does/not/exist" })
      assert.are.equal(
        0,
        code,
        "--jobs=2 should run via lanes_pool and exit 0; got:\n" .. out
      )
      assert.is_falsy(
        out:find("--jobs>1 not yet supported"),
        "the #1121 gate message must be gone; got:\n" .. out
      )
    end)

    it("--jobs=5 (space form) is accepted (exit 0 on empty run)", function()
      local code, out = run({ "--suite=ljs", "--jobs", "5", "--root=does/not/exist" })
      assert.are.equal(0, code)
      assert.is_falsy(out:find("--jobs>1 not yet supported"))
    end)

    it("--jobs=abc (non-numeric) exits 2", function()
      local code, out = run({ "--jobs=abc", "--root=does/not/exist" })
      assert.are.equal(2, code)
      assert.is_truthy(out:find("%-%-jobs"), "should mention --jobs in the error; got:\n" .. out)
    end)
  end)

  describe("--timeout (hang watchdog flag)", function()
    it("--timeout=10 is accepted (exit 0 on empty run)", function()
      local code, out = run({ "--suite=ljs", "--timeout=10", "--root=does/not/exist" })
      assert.are.equal(0, code,
        "--timeout=10 should be accepted; got:\n" .. out)
    end)

    it("--timeout appears in --help", function()
      local code, out = run({ "--help" })
      assert.are.equal(0, code)
      assert.is_truthy(out:find("--timeout"),
        "usage should mention --timeout; got:\n" .. out)
    end)

    it("--timeout (space form) is accepted (exit 0 on empty run)", function()
      local code, out = run({ "--suite=ljs", "--timeout", "10", "--root=does/not/exist" })
      assert.are.equal(0, code)
    end)

    it("--timeout with no value exits 2", function()
      local code = run({ "--timeout" })
      assert.are.equal(2, code)
    end)

    it("--timeout=0 is rejected (exit 2)", function()
      local code, out = run({ "--timeout=0", "--root=does/not/exist" })
      assert.are.equal(2, code)
      assert.is_truthy(out:find("--timeout"),
        "error should mention --timeout; got:\n" .. out)
    end)

    it("--timeout=abc (non-numeric) exits 2", function()
      local code, out = run({ "--timeout=abc", "--root=does/not/exist" })
      assert.are.equal(2, code)
      assert.is_truthy(out:find("--timeout"),
        "error should mention --timeout; got:\n" .. out)
    end)
  end)

  describe("--suite selection", function()
    it("unknown suite exits 2", function()
      local code, out = run({ "--suite=bogus", "--root=does/not/exist" })
      assert.are.equal(2, code)
      assert.is_truthy(
        out:find("unknown suite"),
        "should surface the unknown-suite error; got:\n" .. out
      )
    end)
  end)

  describe("missing flag value", function()
    it("--filter with no value exits 2", function()
      local code = run({ "--filter" })
      assert.are.equal(2, code)
    end)

    it("--suite with no value exits 2", function()
      local code = run({ "--suite" })
      assert.are.equal(2, code)
    end)
  end)

  describe("--output", function()
    it("unknown output handler exits 2", function()
      local code, out = run({ "--output=robotfairy", "--root=does/not/exist" })
      assert.are.equal(2, code)
      assert.is_truthy(
        out:find("unknown output"),
        "should surface output.get's error; got:\n" .. out
      )
    end)
  end)

  describe("no default exclude of test/runner/ (D6 dropped)", function()
    -- Runner self-specs are first-class: they use no busted hooks, so they're
    -- discovered and run like any other ljs spec. The dev-time default exclude
    -- (#1117 D5) was removed once the runner specs were refactored.
    it("--list --root=test discovers test/runner/*_spec.lua (no default exclude)", function()
      local code, out = run({ "--list", "--suite=ljs", "--root=test" })
      assert.are.equal(0, code)
      local saw_runner_spec = false
      for line in out:gmatch("[^\n]+") do
        if line:find("^test/runner/.*_spec%.lua$") then
          saw_runner_spec = true
          break
        end
      end
      assert.is_truthy(
        saw_runner_spec,
        "test/runner/*_spec.lua should be discovered (no default exclude); got:\n" .. out
      )
    end)

    it("--filter-out drops matching ids", function()
      -- User passes --filter-out matching the runner specs; they disappear.
      local code, out =
        run({ "--list", "--suite=ljs", "--root=test/runner", "--filter-out=cli_spec" })
      assert.are.equal(0, code)
      for line in out:gmatch("[^\n]+") do
        assert.is_not_truthy(line:find("cli_spec"), "cli_spec should be filtered out: " .. line)
      end
    end)
  end)
end)
