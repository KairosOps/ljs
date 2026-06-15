-- Unit tests for runner.orchestrator wire helpers (#1122).
--
-- These exercise the PURE serialization/protocol helpers in isolation (no
-- subprocess spawning): quote(), serialize(), deserialize_line(),
-- parse_worker_output(), synthesize_error(), build_worker_cmd(), nproc().
-- The concurrent run() loop is exercised by orchestrator_e2e_spec.lua.

local orchestrator = require("runner.orchestrator")

-- A representative result record (matches runner.executor's frozen schema).

describe("runner.orchestrator wire helpers", function()

  describe("quote()", function()
    it("round-trips a plain ASCII string", function()
      local s = "hello world"
      assert.are.equal(s, orchestrator.deserialize_line(orchestrator.quote(s)))
    end)

    it("round-trips quotes, backslashes, newlines, tabs, CR", function()
      local s = 'he said "hi"\nline2\ttab\\cr\r'
      local q = orchestrator.quote(s)
      -- MUST stay on one physical line (the %q-regression guard).
      assert.is_falsy(q:find("\n", 1, true),
        "quote() output must contain NO actual newlines; got:\n" .. q)
      assert.are.equal(s, orchestrator.deserialize_line(q))
    end)

    it("round-trips a NUL byte and other control chars", function()
      local s = "a\0b\1\2\127c"
      local q = orchestrator.quote(s)
      assert.is_falsy(q:find("\n", 1, true))
      assert.are.equal(s, orchestrator.deserialize_line(q))
    end)

    it("round-trips non-ASCII (utf-8) bytes", function()
      local s = "café — ☃ — 日本語"
      local q = orchestrator.quote(s)
      assert.is_falsy(q:find("\n", 1, true))
      assert.are.equal(s, orchestrator.deserialize_line(q))
    end)

    it("stays one line for a multi-line stack trace", function()
      local trace = "err msg\nstack traceback:\n\tfoo:1\n\tbar:2"
      local q = orchestrator.quote(trace)
      assert.is_falsy(q:find("\n", 1, true),
        "trace quote must be one line; got:\n" .. q)
      assert.are.equal(trace, orchestrator.deserialize_line(q))
    end)
  end)

  describe("serialize()", function()
    it("serializes scalars", function()
      assert.are.equal('"abc"', orchestrator.serialize("abc"))
      assert.are.equal("42", orchestrator.serialize(42))
      assert.are.equal("true", orchestrator.serialize(true))
      assert.are.equal("nil", orchestrator.serialize(nil))
    end)

    it("round-trips a full record (hash table) via deserialize_line", function()
      local rec = {
        suite = "ljs",
        file = "test/x_spec.lua",
        describe_path = { "Utilities", "escape" },
        name = "plain text",
        status = "pass",
        duration_ms = 0.5,
        message = nil,
        trace = nil,
        line = 487,
      }
      local s = orchestrator.serialize(rec)
      -- One line, no embedded newlines.
      assert.is_falsy(s:find("\n", 1, true))
      local got = orchestrator.deserialize_line(s)
      assert.are.equal("ljs", got.suite)
      assert.are.equal("test/x_spec.lua", got.file)
      assert.are.equal("plain text", got.name)
      assert.are.equal("pass", got.status)
      assert.are.equal(0.5, got.duration_ms)
      assert.are.equal(487, got.line)
    end)

    it("emits describe_path as a positional sequence so ipairs works after deserialize", function()
      local rec = { describe_path = { "Utilities", "escape", "deeper" } }
      local got = orchestrator.deserialize_line(orchestrator.serialize(rec))
      assert.are.equal("table", type(got.describe_path))
      local joined = {}
      for i, v in ipairs(got.describe_path) do joined[i] = v end
      assert.are.same({ "Utilities", "escape", "deeper" }, joined)
    end)

    it("round-trips a record with a trace containing newlines", function()
      local rec = {
        suite = "ljs", file = "f", describe_path = {}, name = "boom",
        status = "error", duration_ms = 1, line = 9,
        message = "first line",
        trace = "boom\nstack traceback:\n\tf:9",
      }
      local s = orchestrator.serialize(rec)
      assert.is_falsy(s:find("\n", 1, true),
        "serialized record must be one line; got:\n" .. s)
      local got = orchestrator.deserialize_line(s)
      assert.are.equal("boom\nstack traceback:\n\tf:9", got.trace)
    end)
  end)

  describe("deserialize_line()", function()
    it("returns nil for a malformed line", function()
      assert.is_nil(orchestrator.deserialize_line("{not valid lua"))
    end)
  end)

  describe("parse_worker_output()", function()
    -- Every protocol line is prefixed with the sentinel; stray lines (e.g.
    -- console.log output from the code under test) are ignored.
    local P = orchestrator.PROTO_PREFIX
    local function rec(name, status)
      return P .. orchestrator.serialize({
        suite = "ljs", file = "f", describe_path = {}, name = name,
        status = status, duration_ms = 0, line = 1, message = nil, trace = nil,
      })
    end

    it("parses a valid READY/records/DONE block", function()
      local text = table.concat({
        P .. "READY",
        rec("a", "pass"),
        rec("b", "fail"),
        rec("c", "skip"),
        P .. "DONE 1 1 0 1",
      }, "\n") .. "\n"
      local parsed = orchestrator.parse_worker_output(text)
      assert.is_truthy(parsed, "should parse")
      assert.are.equal(3, #parsed.records)
      assert.are.same({ pass = 1, fail = 1, error = 0, skip = 1 }, parsed.counts)
    end)

    it("accepts an empty record stream (READY then DONE 0 0 0 0)", function()
      local text = P .. "READY\n" .. P .. "DONE 0 0 0 0\n"
      local parsed = orchestrator.parse_worker_output(text)
      assert.is_truthy(parsed)
      assert.are.equal(0, #parsed.records)
    end)

    it("ignores stray non-prefixed lines (robust to console.log leaks)", function()
      -- Mirrors issue_755: a spec's console.log leaks "42\n" onto the worker's
      -- stdout. Sentinel-prefixed protocol lines survive; stray lines ignored.
      local text = table.concat({
        "42",                       -- stray (before READY)
        P .. "READY",
        "stray mid-stream line",    -- stray (between READY and records)
        rec("a", "pass"),
        rec("b", "pass"),
        "1 2 3",                    -- stray (between records)
        P .. "DONE 2 0 0 0",
        "leftover junk",            -- stray (after DONE)
      }, "\n") .. "\n"
      local parsed = orchestrator.parse_worker_output(text)
      assert.is_truthy(parsed, "should parse despite stray lines")
      assert.are.equal(2, #parsed.records)
      assert.are.same({ pass = 2, fail = 0, error = 0, skip = 0 }, parsed.counts)
    end)

    it("returns nil when READY is missing", function()
      local text = rec("a", "pass") .. "\n" .. P .. "DONE 1 0 0 0\n"
      assert.is_nil(orchestrator.parse_worker_output(text))
    end)

    it("returns nil when DONE is missing", function()
      local text = P .. "READY\n" .. rec("a", "pass") .. "\n"
      assert.is_nil(orchestrator.parse_worker_output(text))
    end)

    it("returns nil when record count != DONE tally", function()
      local text = P .. "READY\n" .. rec("a", "pass") .. "\n" .. P .. "DONE 2 0 0 0\n"
      assert.is_nil(orchestrator.parse_worker_output(text))
    end)

    it("returns nil for empty/nil input", function()
      assert.is_nil(orchestrator.parse_worker_output(""))
      assert.is_nil(orchestrator.parse_worker_output(nil))
    end)
  end)

  describe("synthesize_error()", function()
    it("builds an error record with line=0 and the work item's suite/id", function()
      local wi = { suite = "ljs", id = "test/x_spec.lua", payload = "test/x_spec.lua" }
      local r = orchestrator.synthesize_error(wi, "some stderr\n")
      assert.are.equal("ljs", r.suite)
      assert.are.equal("test/x_spec.lua", r.file)
      assert.are.equal("error", r.status)
      assert.are.equal(0, r.line)
      assert.are.same({}, r.describe_path)
      assert.are.equal("some stderr\n", r.trace)
      assert.is_truthy(r.message)
    end)

    it("trace is nil when stderr is empty/nil", function()
      local wi = { suite = "ljs", id = "f", payload = "f" }
      assert.is_nil(orchestrator.synthesize_error(wi, nil).trace)
      assert.is_nil(orchestrator.synthesize_error(wi, "").trace)
    end)
  end)

  describe("build_worker_cmd()", function()
    it("produces a shell command with timeout, --worker, items-file, item-index, and redirections", function()
      local cmd = orchestrator.build_worker_cmd(
        "/usr/local/bin/runner", "/tmp/items.txt", 7,
        "/tmp/out.txt", "/tmp/err.txt", 120)
      assert.is_truthy(cmd:find("^timeout 120 lua ", 1),
        "should start with 'timeout 120 lua '; got: " .. cmd)
      assert.is_truthy(cmd:find("--worker", 1, true))
      assert.is_truthy(cmd:find("--items-file=", 1, true))
      assert.is_truthy(cmd:find("--item-index=7", 1, true))
      assert.is_truthy(cmd:find(">", 1, true))
      assert.is_truthy(cmd:find("2>", 1, true))
    end)

    it("defaults timeout to 300 when nil", function()
      local cmd = orchestrator.build_worker_cmd(
        "/r", "/i.txt", 1, "/o.txt", "/e.txt", nil)
      assert.is_truthy(cmd:find("^timeout 300 lua ", 1))
    end)

    it("shell-quotes paths containing spaces", function()
      local cmd = orchestrator.build_worker_cmd(
        "/path with space/runner", "/items file.txt", 1,
        "/out file.txt", "/err file.txt", 5)
      -- Spaces in the path must be inside single quotes, not breaking the cmd.
      assert.is_truthy(cmd:find("'/path with space/runner'"))
      assert.is_truthy(cmd:find("'/out file.txt'"))
    end)
  end)

  describe("nproc()", function()
    it("returns a positive integer", function()
      local n = orchestrator.nproc()
      assert.is_truthy(n >= 1, "nproc should be >= 1; got " .. tostring(n))
      assert.are.equal(n, math.floor(n))
    end)
  end)
end)

-- ---------------------------------------------------------------------------
-- run() parent-loop tests (mock-worker subprocesses).
-- These exercise the parent loop (launch/reap/buffer-by-index/emit/summary) via
-- tiny mock worker scripts instead of the real bin/runner, for fast isolated
-- coverage. Full end-to-end coverage lives in orchestrator_e2e_spec.lua.
-- ---------------------------------------------------------------------------

local lfs = require("lfs")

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

-- Write a mock worker lua script that emits one pass record per item, tagged
-- with the item index so the test can assert submission-order emission.
-- Protocol lines carry the sentinel prefix (mirrors the real worker).
local function write_pass_worker(tmp)
  local path = tmp .. "/worker.lua"
  local f = assert(io.open(path, "w"))
  f:write([[
    local P = "\x01"
    local items_file, index
    local i = 1
    while i <= #arg do
      local a = arg[i]
      local v = a:match("^%-%-items%-file=(.*)$"); if v then items_file = v end
      local idx = a:match("^%-%-item%-index=(.*)$"); if idx then index = tonumber(idx) end
      i = i + 1
    end
    io.write(P .. "READY\n")
    io.write(P .. '{["suite"]="mock",["file"]="item' .. index .. '",["describe_path"]={},["name"]="test' .. index .. '",["status"]="pass",["duration_ms"]=0.1,["line"]=1}\n')
    io.write(P .. "DONE 1 0 0 0\n")
    io.flush()
    os.exit(0, true)
  ]])
  f:close()
  return path
end

-- A mock worker that crashes (nonzero exit, no DONE) to exercise synthesize.
local function write_crash_worker(tmp)
  local path = tmp .. "/crash_worker.lua"
  local f = assert(io.open(path, "w"))
  f:write([[
    local P = "\x01"
    io.write(P .. "READY\n")
    io.flush()
    os.exit(99)
  ]])
  f:close()
  return path
end

describe("runner.orchestrator run() parent loop", function()
  it("buffers records by item index and emits in submission order (jobs=2)", function()
    with_tmpdir(function(tmp)
      local worker = write_pass_worker(tmp)
      local items = {}
      for i = 1, 3 do
        items[i] = { suite = "mock", id = "item" .. i, payload = "item" .. i }
      end

      -- Capture handler calls in arrival order.
      local seen = {}
      local handler = {
        suite_start = function() end,
        test_start = function(r) seen[#seen + 1] = "S:" .. r.name end,
        test_end = function(r) seen[#seen + 1] = "E:" .. r.name end,
        suite_end = function() end,
      }

      local summary = orchestrator.run(items, {
        jobs = 2, handler = handler, runner_script = worker, timeout = 10,
      })

      -- Submission order is test1, test2, test3 regardless of completion order.
      assert.are.same({
        "S:test1", "E:test1", "S:test2", "E:test2", "S:test3", "E:test3",
      }, seen)
      assert.are.same({ pass = 3, fail = 0, error = 0, skip = 0 }, summary)
    end)
  end)

  it("synthesizes one error record when a worker crashes (exit nonzero)", function()
    with_tmpdir(function(tmp)
      local worker = write_crash_worker(tmp)
      local items = { { suite = "mock", id = "boom", payload = "boom" } }
      local errs = {}
      local handler = {
        suite_start = function() end,
        test_start = function() end,
        test_end = function(r) errs[#errs + 1] = r end,
        suite_end = function() end,
      }
      local summary = orchestrator.run(items, {
        jobs = 1, handler = handler, runner_script = worker, timeout = 10,
      })
      assert.are.equal(1, #errs)
      assert.are.equal("error", errs[1].status)
      assert.are.equal(0, errs[1].line)
      assert.are.same({ pass = 0, fail = 0, error = 1, skip = 0 }, summary)
    end)
  end)

  it("handles an empty work-item list without spawning or erroring", function()
    with_tmpdir(function(tmp)
      local handler = {
        suite_start = function() end,
        test_start = function() error("should not be called") end,
        test_end = function() error("should not be called") end,
        suite_end = function() end,
      }
      local summary = orchestrator.run({}, {
        jobs = 4, handler = handler, runner_script = "/nonexistent", timeout = 5,
      })
      assert.are.same({ pass = 0, fail = 0, error = 0, skip = 0 }, summary)
    end)
  end)
end)
