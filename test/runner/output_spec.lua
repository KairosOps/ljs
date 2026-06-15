-- Tests for runner.output — output-handler registry + plain formatter (#1130).
--
-- The plain handler emits exactly one self-contained line per test plus a
-- single greppable summary line. Format unit tests use hand-crafted records
-- driven through the 3-callback interface (suite_start/test_result/summary)
-- via a buffer-collecting `write`.

local output = require("runner.output")

-- Buffer-collecting write + counting flush, injected via output.get opts.
local function make_buf_io()
  local buf = {}
  return {
    write = function(s)
      buf[#buf + 1] = s
    end,
    flush = function() end,
    collect = function()
      return table.concat(buf)
    end,
    raw = buf,
  }
end

local function make_counting_flush()
  local n = 0
  return {
    write = function() end,
    flush = function()
      n = n + 1
    end,
    count = function()
      return n
    end,
  }
end

-- Drive a plain handler through a record list as the orchestrator (#1122)
-- does: suite_start → test_result (×N) → summary.
local function run_handler(h, records)
  h.suite_start(#records)
  for _, rec in ipairs(records) do
    h.test_result(rec)
  end
  h.summary(nil)
end

-- Mask the wall-clock summary timing "(ran in Ns)" → "(ran in Ts)" so the
-- integer-second value doesn't make assertions non-deterministic.
local function mask_runtime(out)
  return out:gsub("%(ran in %d+s%)", "(ran in Ts)")
end

describe("runner.output registry", function()
  it("get('plain') returns a handler with the 3 callbacks", function()
    local h = output.get("plain", { write = function() end, flush = function() end })
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_result))
    assert.are.equal("function", type(h.summary))
  end)

  it("get() with no args defaults to plain", function()
    local h = output.get(nil, { write = function() end, flush = function() end })
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_result))
    assert.are.equal("function", type(h.summary))
  end)

  it("get() with truly no arguments defaults to plain", function()
    local h = output.get()
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_result))
    assert.are.equal("function", type(h.summary))
  end)

  it("get('bogus') raises an error mentioning the handler name and 'plain'", function()
    local ok, err = pcall(function()
      output.get("bogus", { write = function() end, flush = function() end })
    end)
    assert.is_false(ok)
    assert.is_truthy(tostring(err):find("plain", 1, true), "error should mention plain: " .. tostring(err))
    assert.is_truthy(tostring(err):find("bogus", 1, true), "error should mention the bad name: " .. tostring(err))
  end)
end)

describe("runner.output.plain: one-line-per-test format", function()
  describe("single passing test", function()
    it("emits exactly one status line + blank + summary", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "test/x_spec.lua", describe_path = {}, name = "passes",
          status = "pass", duration_ms = 0.03, line = 5, message = nil, trace = nil },
      })
      local expected = "PASS  test/x_spec.lua:5  passes  (0.03 ms)\n"
        .. "\n"
        .. "1 passed, 0 failed, 0 errored, 0 skipped  (ran in Ts)\n"
      assert.are.equal(expected, mask_runtime(io.collect()))
    end)
  end)

  describe("fullname (describe_path join)", function()
    it("space-joins describe_path + name", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "test/x_spec.lua",
          describe_path = { "Utilities", "escape_string" },
          name = "plain text", status = "pass", duration_ms = 0.05, line = 12 },
      })
      local out = io.collect()
      assert.is_truthy(
        out:find("PASS  test/x_spec.lua:12  Utilities escape_string plain text  (0.05 ms)\n", 1, true),
        "fullname should be space-joined; got:\n" .. out)
    end)

    it("uses just the name when describe_path is empty", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "solo",
          status = "pass", duration_ms = 0.1, line = 1 },
      })
      local out = io.collect()
      assert.is_truthy(out:find("PASS  f.lua:1  solo  (0.10 ms)\n", 1, true))
    end)
  end)

  describe("status prefixes", function()
    it("emits FAIL/SKIP/ERROR as the first token (natural length, not padded)", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "boom",
          status = "fail", duration_ms = 0.35, line = 6, trace = "x\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "sk",
          status = "skip", duration_ms = 0.01, line = 3, message = "reason" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "err",
          status = "error", duration_ms = 0.28, line = 9, trace = "y\nstack traceback:\n" },
      })
      local out = io.collect()
      assert.is_truthy(out:find("FAIL  f.lua:6  boom  (0.35 ms)", 1, true))
      assert.is_truthy(out:find("SKIP  f.lua:3  sk  (0.01 ms)", 1, true))
      assert.is_truthy(out:find("ERROR  f.lua:9  err  (0.28 ms)", 1, true))
    end)
  end)

  describe("detail extraction", function()
    it("fail: collapses a multi-line trace prefix to single-line + trims", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      local trace = "Expected objects to be equal.\nPassed in:\n(number) 4\n"
        .. "Expected:\n(number) 5\nstack traceback:\n\t[fake]"
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "boom",
          status = "fail", duration_ms = 0.35, line = 6, trace = trace },
      })
      local out = io.collect()
      local expected_detail = "Expected objects to be equal. Passed in: (number) 4 Expected: (number) 5"
      assert.is_truthy(
        out:find("FAIL  f.lua:6  boom  (0.35 ms)  " .. expected_detail .. "\n", 1, true),
        "detail should be collapsed + trimmed; got:\n" .. out)
    end)

    it("error: strips a leading path:line: prefix from the trace", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      local trace = "f.lua:10: kaboom\nstack traceback:\n\t[fake]"
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "err",
          status = "error", duration_ms = 0.28, line = 9, trace = trace },
      })
      local out = io.collect()
      assert.is_truthy(out:find("ERROR  f.lua:9  err  (0.28 ms)  kaboom\n", 1, true),
        "path:line: prefix should be stripped; got:\n" .. out)
    end)

    it("skip: detail is rec.message", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "sk",
          status = "skip", duration_ms = 0.01, line = 3,
          message = "unsupported feature: generators" },
      })
      local out = io.collect()
      assert.is_truthy(
        out:find("SKIP  f.lua:3  sk  (0.01 ms)  unsupported feature: generators\n", 1, true),
        "skip detail should be rec.message; got:\n" .. out)
    end)

    it("pass: emits no detail field", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "ok",
          status = "pass", duration_ms = 0.02, line = 1 },
      })
      local out = io.collect()
      assert.is_truthy(out:find("PASS  f.lua:1  ok  (0.02 ms)\n", 1, true))
      -- line ends right after the ms field: no two-space detail separator
      assert.is_falsy(out:find("PASS  f.lua:1  ok  (0.02 ms)  ", 1, true))
    end)

    it("traceless fail falls back to rec.message", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "x",
          status = "fail", duration_ms = 0.1, line = 1, trace = nil, message = "boom" },
      })
      local out = io.collect()
      assert.is_truthy(out:find("FAIL  f.lua:1  x  (0.10 ms)  boom\n", 1, true),
        "traceless fail should fall back to rec.message; got:\n" .. out)
    end)

    it("traceless fail with no message omits detail entirely", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "x",
          status = "fail", duration_ms = 0.1, line = 1, trace = nil, message = nil },
      })
      local out = io.collect()
      assert.is_truthy(out:find("FAIL  f.lua:1  x  (0.10 ms)\n", 1, true))
      assert.is_falsy(out:find("FAIL  f.lua:1  x  (0.10 ms)  ", 1, true))
    end)

    it("drops detail when it sanitizes to empty", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      -- message_prefix returns the whole trace when no stack marker; here it
      -- is just a path:line: prefix that sanitizes away to empty.
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "x",
          status = "error", duration_ms = 0.1, line = 1, trace = "f.lua:1: " },
      })
      local out = io.collect()
      assert.is_truthy(out:find("ERROR  f.lua:1  x  (0.10 ms)\n", 1, true))
      assert.is_falsy(out:find("ERROR  f.lua:1  x  (0.10 ms)  ", 1, true))
    end)
  end)

  describe("greppability", function()
    it("status prefix is the first token — ^STATUS selects exactly that set", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "p1",
          status = "pass", duration_ms = 0.01, line = 1 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "fa1",
          status = "fail", duration_ms = 0.01, line = 2, trace = "boom\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "sk1",
          status = "skip", duration_ms = 0.01, line = 3, message = "because" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "er1",
          status = "error", duration_ms = 0.01, line = 4, trace = "err\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "p2",
          status = "pass", duration_ms = 0.01, line = 5 },
      })
      local out = io.collect()
      local pass_n, fail_n, skip_n, error_n = 0, 0, 0, 0
      for line in out:gmatch("([^\n]*)\n") do
        if line:find("^PASS ") then pass_n = pass_n + 1 end
        if line:find("^FAIL ") then fail_n = fail_n + 1 end
        if line:find("^SKIP ") then skip_n = skip_n + 1 end
        if line:find("^ERROR ") then error_n = error_n + 1 end
      end
      assert.are.equal(2, pass_n, "PASS lines")
      assert.are.equal(1, fail_n, "FAIL lines")
      assert.are.equal(1, skip_n, "SKIP lines")
      assert.are.equal(1, error_n, "ERROR lines")
    end)
  end)

  describe("one-line-per-test invariant", function()
    it("a multi-line trace still produces a single test line", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      local trace = "line one\nline two\nline three\nstack traceback:\n\t[fake]"
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "multi",
          status = "fail", duration_ms = 0.5, line = 7, trace = trace },
      })
      local out = io.collect()
      local first_nl = out:find("\n", 1, true)
      assert.is_truthy(first_nl)
      local test_line = out:sub(1, first_nl - 1)
      assert.is_truthy(test_line:find("^FAIL "), "first line should be the test line")
      -- collapsed detail present, no raw newline within the test line
      assert.is_truthy(test_line:find("line one line two line three", 1, true),
        "multi-line trace should be collapsed to spaces; got: " .. test_line)
    end)
  end)

  describe("summary", function()
    it("matches the exact shape with all four counts in pass/fail/error/skip order", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "p",
          status = "pass", duration_ms = 0.01, line = 1 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "fa",
          status = "fail", duration_ms = 0.01, line = 2, trace = "b\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "er",
          status = "error", duration_ms = 0.01, line = 3, trace = "e\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "sk",
          status = "skip", duration_ms = 0.01, line = 4, message = "r" },
      })
      local out = mask_runtime(io.collect())
      local summary_line = nil
      for line in out:gmatch("([^\n]*)\n") do
        if line:find("passed,") then summary_line = line end
      end
      assert.is_truthy(summary_line, "should emit a summary line; got:\n" .. out)
      assert.is_truthy(
        summary_line:match("^%d+ passed, %d+ failed, %d+ errored, %d+ skipped  %(ran in Ts%)$"),
        "summary shape; got: " .. tostring(summary_line))
      assert.is_truthy(summary_line:find("^1 passed, 1 failed, 1 errored, 1 skipped"),
        "counts should reflect the record stream; got: " .. tostring(summary_line))
    end)

    it("emits all four counts even when all zero (empty record stream)", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {})
      local out = mask_runtime(io.collect())
      assert.is_truthy(out:find("0 passed, 0 failed, 0 errored, 0 skipped  (ran in Ts)", 1, true),
        "empty stream should still emit a full summary; got:\n" .. out)
    end)

    it("is preceded by exactly one blank line", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "p",
          status = "pass", duration_ms = 0.01, line = 1 },
      })
      local out = mask_runtime(io.collect())
      assert.is_truthy(out:find("(0.01 ms)\n\n1 passed", 1, true),
        "summary should be separated by exactly one blank line; got:\n" .. out)
    end)
  end)

  describe("flush discipline", function()
    it("flushes at most twice for a multi-record stream (no per-record flush)", function()
      local cf = make_counting_flush()
      local h = output.get("plain", { write = cf.write, flush = cf.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "a",
          status = "pass", duration_ms = 0.1, line = 1 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "b",
          status = "pass", duration_ms = 0.1, line = 2 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "c",
          status = "pass", duration_ms = 0.1, line = 3 },
      })
      assert.is_true(cf.count() <= 2,
        "flush count should be <= 2 (no per-record flush); got " .. tostring(cf.count()))
    end)
  end)
end)
