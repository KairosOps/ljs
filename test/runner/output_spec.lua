-- Tests for runner.output — output-handler registry + gtest formatter (#1119).
--
-- The gtest handler must be byte-compatible with real `busted --output=gtest`
-- (modulo the documented masks in the golden-diff harness). Format unit tests
-- use hand-crafted records and a buffer-collecting `write`; golden-diff tests
-- feed synthetic records that mirror test/runner/fixtures/sample_*.lua and diff
-- against captured `.gtest.golden` files.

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

-- Drive a handler through a record list as the orchestrator (#1122) would.
local function run_handler(h, records)
  h.suite_start(#records, 1)
  for _, rec in ipairs(records) do
    h.test_start(rec)
    h.test_end(rec)
  end
  h.suite_end(nil)
end

describe("runner.output registry", function()
  it("get('gtest') returns a handler with the 4 callbacks", function()
    local h = output.get("gtest", { write = function() end, flush = function() end })
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_start))
    assert.are.equal("function", type(h.test_end))
    assert.are.equal("function", type(h.suite_end))
  end)

  it("get() with no args defaults to gtest", function()
    local h = output.get(nil, { write = function() end, flush = function() end })
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_end))
  end)

  it("get() with truly no arguments defaults to gtest", function()
    local h = output.get()
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_end))
  end)

  it("get('bogus') raises an error mentioning the handler name and 'gtest'", function()
    local ok, err = pcall(function()
      output.get("bogus", { write = function() end, flush = function() end })
    end)
    assert.is_false(ok)
    assert.is_truthy(tostring(err):find("gtest", 1, true), "error should mention gtest: " .. tostring(err))
    assert.is_truthy(tostring(err):find("bogus", 1, true), "error should mention the bad name: " .. tostring(err))
  end)
end)

describe("runner.output.gtest: format", function()
  describe("single passing test", function()
    it("emits the exact gtest byte format", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        {
          suite = "ljs",
          file = "test/x_spec.lua",
          describe_path = {},
          name = "passes",
          status = "pass",
          duration_ms = 0.03,
          message = nil,
          trace = nil,
          line = 5,
        },
      })
      local expected = table.concat({
        "[==========] Running tests from scanned files.",
        "[----------] Global test environment setup.",
        "[----------] Running tests from test/x_spec.lua",
        "[ RUN      ] test/x_spec.lua:5: passes",
        "[       OK ] test/x_spec.lua:5: passes (0.03 ms)",
        "[----------] 1 test from test/x_spec.lua (0.03 ms total)",
        "",
        "[----------] Global test environment teardown.",
        "[==========] 1 test from 1 test file ran. (0.03 ms total)",
        "[  PASSED  ] 1 test.",
        "",
      }, "\n")
      assert.are.equal(expected, io.collect())
    end)
  end)

  describe("describe_path", function()
    it("space-joins ancestor names + the it name", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        {
          suite = "ljs",
          file = "test/x_spec.lua",
          describe_path = { "Utilities", "escape_string" },
          name = "plain text",
          status = "pass",
          duration_ms = 0.1,
          line = 12,
        },
      })
      local out = io.collect()
      assert.is_truthy(out:find("[ RUN      ] test/x_spec.lua:12: Utilities escape_string plain text\n", 1, true),
        "fullname should be space-joined")
    end)

    it("uses just the name when describe_path is empty", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        {
          suite = "ljs",
          file = "f.lua",
          describe_path = {},
          name = "solo",
          status = "pass",
          duration_ms = 0.1,
          line = 1,
        },
      })
      local out = io.collect()
      assert.is_truthy(out:find("[ RUN      ] f.lua:1: solo\n", 1, true))
    end)
  end)

  describe("result-line statuses", function()
    it("emits [ SKIPPED  ] for a skip record", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "sk",
          status = "skip", duration_ms = 0.01, line = 3 },
      })
      local out = io.collect()
      assert.is_truthy(out:find("[ SKIPPED  ] f.lua:3: sk (0.01 ms)\n", 1, true))
      assert.is_falsy(out:find("[ RUN ", 1, true) and false) -- RUN still emitted by test_start
      assert.is_truthy(out:find("[ RUN      ] f.lua:3: sk\n", 1, true))
    end)

    it("emits the inline message then [  FAILED  ] for a fail record", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      local trace = "Expected objects to be equal.\nPassed in:\n(number) 4\n"
        .. "Expected:\n(number) 5\nstack traceback:\n\t[fake]"
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "boom",
          status = "fail", duration_ms = 0.35, line = 6, trace = trace },
      })
      local out = io.collect()
      -- inline message block (everything before stack traceback) comes first
      assert.is_truthy(out:find("Expected objects to be equal.\nPassed in:\n(number) 4\nExpected:\n(number) 5\n", 1, true))
      -- then the FAILED line with duration
      assert.is_truthy(out:find("[  FAILED  ] f.lua:6: boom (0.35 ms)\n", 1, true))
      -- inline message must precede the FAILED line
      local msg_pos = out:find("Expected objects", 1, true)
      local fail_pos = out:find("FAILED  ] f.lua:6", 1, true)
      assert.is_truthy(msg_pos and fail_pos and msg_pos < fail_pos)
      -- the stack traceback must NOT appear (non-verbose)
      assert.is_falsy(out:find("stack traceback", 1, true))
    end)

    it("emits the inline message then [  ERROR   ] for an error record", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      local trace = "f.lua:10: kaboom\nstack traceback:\n\t[fake]"
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "err",
          status = "error", duration_ms = 0.28, line = 9, trace = trace },
      })
      local out = io.collect()
      assert.is_truthy(out:find("f.lua:10: kaboom\n", 1, true))
      assert.is_truthy(out:find("[  ERROR   ] f.lua:9: err (0.28 ms)\n", 1, true))
    end)

    it("emits no inline message for a traceless fail (defensive)", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "x",
          status = "fail", duration_ms = 0.1, line = 1, trace = nil },
      })
      local out = io.collect()
      assert.is_truthy(out:find("[  FAILED  ] f.lua:1: x (0.10 ms)\n", 1, true))
    end)
  end)

  describe("file transitions", function()
    it("emits a file-end block then a new file-start when record.file changes", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "a_spec.lua", describe_path = {}, name = "a1",
          status = "pass", duration_ms = 0.1, line = 1 },
        { suite = "ljs", file = "b_spec.lua", describe_path = {}, name = "b1",
          status = "pass", duration_ms = 0.2, line = 2 },
      })
      local out = io.collect()
      -- first file-start
      assert.is_truthy(out:find("[----------] Running tests from a_spec.lua\n", 1, true))
      -- first file-end with \n\n trailing
      assert.is_truthy(out:find("[----------] 1 test from a_spec.lua (0.10 ms total)\n\n", 1, true))
      -- second file-start
      assert.is_truthy(out:find("[----------] Running tests from b_spec.lua\n", 1, true))
      -- second file-end
      assert.is_truthy(out:find("[----------] 1 test from b_spec.lua (0.20 ms total)\n\n", 1, true))
      -- suite summary reports 2 test FILES
      assert.is_truthy(out:find("[==========] 2 tests from 2 test files ran.", 1, true))
    end)
  end)

  describe("pluralization", function()
    it("uses singular 'test'/'file' at count==1 and plural 'tests'/'files' at count>1", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "a.lua", describe_path = {}, name = "a1",
          status = "pass", duration_ms = 0.1, line = 1 },
        { suite = "ljs", file = "a.lua", describe_path = {}, name = "a2",
          status = "pass", duration_ms = 0.1, line = 2 },
      })
      local out = io.collect()
      -- count==2 in one file → "2 tests", "1 test file"
      assert.is_truthy(out:find("[----------] 2 tests from a.lua", 1, true))
      assert.is_truthy(out:find("[==========] 2 tests from 1 test file ran.", 1, true))
      assert.is_truthy(out:find("[  PASSED  ] 2 tests.\n", 1, true))
    end)

    it("pluralizes the summary footers (SKIPPED TESTS / FAILED TESTS / ERRORS)", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "s1",
          status = "skip", duration_ms = 0, line = 1 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "s2",
          status = "skip", duration_ms = 0, line = 2 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "fa1",
          status = "fail", duration_ms = 0.1, line = 3, trace = "boom\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "fa2",
          status = "fail", duration_ms = 0.1, line = 4, trace = "boom\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "e1",
          status = "error", duration_ms = 0.1, line = 5, trace = "err\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "e2",
          status = "error", duration_ms = 0.1, line = 6, trace = "err\nstack traceback:\n" },
      })
      local out = io.collect()
      assert.is_truthy(out:find(" 2 SKIPPED TESTS\n", 1, true))
      assert.is_truthy(out:find(" 2 FAILED TESTS\n", 1, true))
      assert.is_truthy(out:find(" 2 ERRORS\n", 1, true)) -- ERROR plural, no keyword
      -- headers use lowercase plural
      assert.is_truthy(out:find("[ SKIPPED  ] 2 tests, listed below:\n", 1, true))
      assert.is_truthy(out:find("[  FAILED  ] 2 tests, listed below:\n", 1, true))
      assert.is_truthy(out:find("[  ERROR   ] 2 errors, listed below:\n", 1, true))
    end)

    it("uses singular in the summary footers at count==1 (TEST / ERROR)", function()
      local io = make_buf_io()
      local h = output.get("gtest", { write = io.write, flush = io.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "s1",
          status = "skip", duration_ms = 0, line = 1 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "fa1",
          status = "fail", duration_ms = 0.1, line = 2, trace = "boom\nstack traceback:\n" },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "e1",
          status = "error", duration_ms = 0.1, line = 3, trace = "err\nstack traceback:\n" },
      })
      local out = io.collect()
      assert.is_truthy(out:find(" 1 SKIPPED TEST\n", 1, true))
      assert.is_truthy(out:find(" 1 FAILED TEST\n", 1, true))
      assert.is_truthy(out:find(" 1 ERROR\n", 1, true)) -- singular, no keyword
    end)
  end)

  describe("flush frequency (no per-record flush storms)", function()
    it("flushes exactly 4 times for a single-file suite (start, file-open, file-close, final)", function()
      local cf = make_counting_flush()
      local h = output.get("gtest", { write = cf.write, flush = cf.flush })
      run_handler(h, {
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "a",
          status = "pass", duration_ms = 0.1, line = 1 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "b",
          status = "pass", duration_ms = 0.1, line = 2 },
        { suite = "ljs", file = "f.lua", describe_path = {}, name = "c",
          status = "pass", duration_ms = 0.1, line = 3 },
      })
      -- 3 records, but only 4 flushes: suite_start, file-open, file-close, final.
      assert.are.equal(4, cf.count())
    end)

    it("flushes 2*F+2 times for F files (no per-record flush)", function()
      local cf = make_counting_flush()
      local h = output.get("gtest", { write = cf.write, flush = cf.flush })
      local records = {}
      for i = 1, 5 do
        records[#records + 1] = { suite = "ljs", file = "file" .. i .. ".lua",
          describe_path = {}, name = "t", status = "pass", duration_ms = 0.1, line = 1 }
        records[#records + 1] = { suite = "ljs", file = "file" .. i .. ".lua",
          describe_path = {}, name = "t2", status = "pass", duration_ms = 0.1, line = 2 }
      end
      run_handler(h, records)
      -- F=5 files, 10 records. Flushes = suite_start(1) + first-open(1) +
      -- 4 transitions*(close+open=2) + suite_end(close+final=2) = 1+1+8+2 = 12.
      assert.are.equal(12, cf.count())
    end)
  end)
end)

-- ---------------------------------------------------------------------------
-- Golden-fixture diff tests (byte-compat with real `busted --output=gtest`).
--
-- For each sample fixture, synthetic records that MIRROR the fixture (known
-- file/line/name/status/trace) are fed through the handler; the masked output
-- is diffed against the captured `.gtest.golden`. With the documented masks
-- applied the diff MUST be empty — this is the #1119 byte-compat acceptance
-- criterion. The golden files are regenerated via:
--   busted --output=gtest test/runner/fixtures/sample_<name>.lua \
--     > test/runner/fixtures/sample_<name>.gtest.golden
-- ---------------------------------------------------------------------------

local FIXTURE_DIR = "test/runner/fixtures"

--- Read a fixture golden file. Errors loudly if missing (the fixture + golden
--- must exist before the test runs).
local function read_golden(name)
  local path = FIXTURE_DIR .. "/" .. name .. ".gtest.golden"
  local f, err = io.open(path, "r")
  if not f then
    error("golden-diff: cannot open " .. path .. ": " .. tostring(err), 2)
  end
  local s = f:read("*a")
  f:close()
  return s
end

--- Apply the documented byte-compat masks (handoff §6):
---   * timing — `(<n> ms` -> `(N.NN ms`  (per-test AND "X ms total")
---   * tag-strip — drop the literal ` #977` token (#1118 tag filter; busted
---     shows it, our definition.lua strips it)
---   * fail/error inline-message — drop a leading `<path>:<line>: ` location
---     prefix on any line. busted's luassert failures carry it; our #1118 table
---     binding drops it for FAILs (content identical). Raw error() KEEPS it for
---     ERRORs (stays a string), so stripping on both sides is a harmless no-op
---     there. Bracket-prefixed result lines never match (they start with `[`).
local function mask(s)
  local out = {}
  for line in (s .. "\n"):gmatch("([^\n]*)\n") do
    local masked = line:gsub("%([0-9.]+ ms", "(N.NN ms)")
    masked = masked:gsub(" #977", "")
    masked = masked:gsub("^[^:%s]+:%d+: ", "")
    out[#out + 1] = masked
  end
  return table.concat(out, "\n")
end

--- Drive the handler with synthetic records and assert the masked output equals
--- the masked golden. On divergence, fail with a readable first-differing-line.
local function assert_golden_diff(name, records)
  local golden = mask(read_golden(name))
  local buf = make_buf_io()
  local h = output.get("gtest", { write = buf.write, flush = buf.flush })
  run_handler(h, records)
  local got = mask(buf.collect())
  if golden == got then
    return
  end
  local g_lines, o_lines = {}, {}
  for line in (golden .. "\n"):gmatch("([^\n]*)\n") do
    g_lines[#g_lines + 1] = line
  end
  for line in (got .. "\n"):gmatch("([^\n]*)\n") do
    o_lines[#o_lines + 1] = line
  end
  local n = math.max(#g_lines, #o_lines)
  for i = 1, n do
    if g_lines[i] ~= o_lines[i] then
      local function show(l)
        return l == nil and "<EOF>" or ("[" .. l .. "]")
      end
      error(string.format(
        "golden-diff %q: first divergence at line %d\n  golden: %s\n  ours:   %s",
        name, i, show(g_lines[i]), show(o_lines[i])
      ), 2)
    end
  end
  error(string.format("golden-diff %q: masked outputs differ (%d vs %d bytes)",
    name, #golden, #got), 2)
end

describe("runner.output.gtest: golden-diff (byte-compat with busted)", function()
  it("sample_pass: empty masked diff vs busted golden", function()
    local file = "test/runner/fixtures/sample_pass.lua"
    assert_golden_diff("sample_pass", {
      { suite = "ljs", file = file, describe_path = { "Sample Pass" },
        name = "passes a basic equality", status = "pass",
        duration_ms = 0.10, line = 11 },
      { suite = "ljs", file = file, describe_path = { "Sample Pass", "nested group" },
        name = "also passes", status = "pass", duration_ms = 0.10, line = 15 },
    })
  end)

  it("sample_skip: empty masked diff (exercises tag-strip mask)", function()
    local file = "test/runner/fixtures/sample_skip.lua"
    assert_golden_diff("sample_skip", {
      { suite = "ljs", file = file, describe_path = { "Sample Skip" },
        name = "passes normally", status = "pass", duration_ms = 0.10, line = 10 },
      { suite = "ljs", file = file, describe_path = { "Sample Skip" },
        name = "is skipped unconditionally", status = "skip",
        duration_ms = 0.01, line = 13 },
      -- name has ` #977` STRIPPED (definition.lua tag rule); the mask drops the
      -- token from the golden so both sides align.
      { suite = "ljs", file = file, describe_path = { "Sample Skip" },
        name = "documents a parser limitation, see", status = "skip",
        duration_ms = 0.01, line = 14 },
    })
  end)

  it("sample_fail: empty masked diff (exercises fail-msg prefix mask)", function()
    local file = "test/runner/fixtures/sample_fail.lua"
    assert_golden_diff("sample_fail", {
      { suite = "ljs", file = file, describe_path = { "Sample Fail" },
        name = "passes", status = "pass", duration_ms = 0.10, line = 13 },
      { suite = "ljs", file = file, describe_path = { "Sample Fail" },
        name = "fails an assertion", status = "fail", duration_ms = 0.10, line = 16,
        trace = "Expected objects to be equal.\nPassed in:\n(number) 5\n"
          .. "Expected:\n(number) 4\nstack traceback:\n\t[fake]" },
      { suite = "ljs", file = file, describe_path = { "Sample Fail" },
        name = "errors out", status = "error", duration_ms = 0.10, line = 19,
        -- raw error() stays a string WITH the location prefix (§2.5); kept here
        -- to mirror real executor output. The mask strips it from both sides.
        trace = "test/runner/fixtures/sample_fail.lua:20: kaboom\nstack traceback:\n\t[fake]" },
      { suite = "ljs", file = file, describe_path = { "Sample Fail" },
        name = "is skipped", status = "skip", duration_ms = 0.01, line = 22 },
    })
  end)
end)

-- ---------------------------------------------------------------------------
-- runner.output.plain — one-line-per-test handler (#1130).
--
-- Drives the 3-callback interface (suite_start/test_result/summary) with
-- synthetic records via the same buffer-collecting write. The plain handler
-- self-tallies + self-times (os.time() at suite_start → delta at summary);
-- summary(nil) is the test-friendly call (the orchestrator's summary arg is
-- ignored).
-- ---------------------------------------------------------------------------

-- Drive a plain handler through a record list as the orchestrator will once
-- the interface collapses to suite_start/test_result/summary.
local function run_plain_handler(h, records)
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

describe("runner.output.plain: one-line-per-test format", function()
  it("get('plain') returns a handler with suite_start/test_result/summary", function()
    local h = output.get("plain", { write = function() end, flush = function() end })
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_result))
    assert.are.equal("function", type(h.summary))
  end)

  describe("single passing test", function()
    it("emits exactly one status line + blank + summary", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
      run_plain_handler(h, {})
      local out = mask_runtime(io.collect())
      assert.is_truthy(out:find("0 passed, 0 failed, 0 errored, 0 skipped  (ran in Ts)", 1, true),
        "empty stream should still emit a full summary; got:\n" .. out)
    end)

    it("is preceded by exactly one blank line", function()
      local io = make_buf_io()
      local h = output.get("plain", { write = io.write, flush = io.flush })
      run_plain_handler(h, {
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
      run_plain_handler(h, {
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
