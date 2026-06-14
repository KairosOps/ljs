-- runner.output.gtest — gtest-compatible output formatter.
--
-- Byte-compatible with `busted --output=gtest` (the CI-critical handler) modulo
-- the documented masks in the diff harness:
--   * tag-strip (see #977 pending, single line)
--   * fail inline-message location prefix (root cause in #1118's table binding;
--     raw error() status="error" KEEPS the prefix — no mask needed there)
--   * timing values (os.clock CPU sums vs busted wall-clock)
--   * color: NONE emitted (zero-dep; matches CI/non-tty; tty-only divergence)
--
-- The handler self-tallies counts + failure/skip/error lists from the test_end
-- stream; `suite_end(summary)` triggers emission (summary arg ignored for
-- testability — fully drivable with suite_end(nil) and a fake record stream).
-- File boundaries inferred from `record.file` transitions. I/O via injected
-- write/flush; flush ONLY at suite_start, file boundaries, suite_end — never
-- per record (avoids busted's per-test io_flush storm).

local M = {}

-- Bracket tags (each is "[" + exactly 10 chars + "]"), copied verbatim from
-- busted's gtest handler.
local TAG = {
  ran = "[==========] Running tests from scanned files.\n",
  setup = "[----------] Global test environment setup.\n",
  teardown = "[----------] Global test environment teardown.\n",
  file_start = "[----------] Running tests from %s\n",
  file_end = "[----------] %d %s from %s (%.2f ms total)\n\n",
  run = "[ RUN      ] %s:%d: %s\n",
  ok = "[       OK ] %s:%d: %s (%.2f ms)\n",
  skipped = "[ SKIPPED  ] %s:%d: %s (%.2f ms)\n",
  failed = "[  FAILED  ] %s:%d: %s (%.2f ms)\n",
  errored = "[  ERROR   ] %s:%d: %s (%.2f ms)\n",
  suite_end = "[==========] %d %s from %d test %s ran. (%.2f ms total)\n",
  passed = "[  PASSED  ] %d %s.\n",
  skip_header = "[ SKIPPED  ] %d %s, listed below:\n",
  skip_name = "[ SKIPPED  ] %s:%d: %s\n",
  fail_header = "[  FAILED  ] %d %s, listed below:\n",
  fail_name = "[  FAILED  ] %s:%d: %s\n",
  error_header = "[  ERROR   ] %d %s, listed below:\n",
  error_name = "[  ERROR   ] %s:%d: %s\n",
  footer_skip = " %d SKIPPED %s\n",
  footer_fail = " %d FAILED %s\n",
  footer_error = " %d %s\n", -- note: NO status keyword (matches busted)
}

-- Pluralization helpers (reproduce busted exactly).
local function tests_word(n)
  return n == 1 and "test" or "tests"
end

local function files_word(n)
  return n == 1 and "file" or "files"
end

local function errors_word(n)
  return n == 1 and "error" or "errors"
end

local function tests_UPPER(n)
  return n == 1 and "TEST" or "TESTS"
end

local function errors_UPPER(n)
  return n == 1 and "ERROR" or "ERRORS"
end

--- Full name = space-joined describe_path + " " + name (or just name).
local function fullname(rec)
  if #rec.describe_path > 0 then
    return table.concat(rec.describe_path, " ") .. " " .. rec.name
  end
  return rec.name
end

--- Inline message = prefix of `trace` before the first "\nstack traceback:".
-- busted's failure.message ≈ tostring(err); our `trace` =
-- debug.traceback(tostring(err), 2) so the prefix reproduces it exactly.
-- Returns nil if no trace (pass/skip) — caller skips emission.
local function message_prefix(trace)
  if not trace then
    return nil
  end
  local msg = trace:match("^(.-)\nstack traceback:")
  return msg or trace
end

--- Construct a gtest handler.
-- @param opts (table|nil) { write = fn(string), flush = fn() }; default io.write/io.flush
-- @return table handler
function M.new(opts)
  opts = opts or {}
  local h = {
    write = opts.write or io.write,
    flush = opts.flush or io.flush,
    -- running state
    cur_file = nil,
    file_test_count = 0,
    file_duration = 0,
    totals = { pass = 0, skip = 0, fail = 0, error = 0, duration = 0 },
    skips = {},   -- records, in arrival order
    fails = {},
    errors = {},
    files_seen = {}, -- set of files for the file-count
  }

  -- Emit the file-end block for the current file and reset per-file counters.
  function h.close_file()
    if h.cur_file then
      h.write(string.format(TAG.file_end,
        h.file_test_count, tests_word(h.file_test_count),
        h.cur_file, h.file_duration))
      h.flush()
      h.file_test_count = 0
      h.file_duration = 0
    end
  end

  -- Ensure cur_file matches rec.file; close the old file if it changed.
  function h.ensure_file(rec)
    if rec.file ~= h.cur_file then
      h.close_file()
      h.cur_file = rec.file
      h.files_seen[rec.file] = true
      h.write(string.format(TAG.file_start, rec.file))
      h.flush()
    end
  end

  function h.suite_start(total_tests, suite_count)
    h.write(TAG.ran)
    h.write(TAG.setup)
    h.flush()
  end

  function h.test_start(rec)
    h.ensure_file(rec)
    h.write(string.format(TAG.run, rec.file, rec.line, fullname(rec)))
  end

  function h.test_end(rec)
    h.ensure_file(rec)
    h.file_test_count = h.file_test_count + 1
    h.totals.duration = h.totals.duration + (rec.duration_ms or 0)
    h.file_duration = h.file_duration + (rec.duration_ms or 0)

    if rec.status == "pass" then
      h.totals.pass = h.totals.pass + 1
    elseif rec.status == "skip" then
      h.totals.skip = h.totals.skip + 1
      h.skips[#h.skips + 1] = rec
    elseif rec.status == "fail" then
      h.totals.fail = h.totals.fail + 1
      h.fails[#h.fails + 1] = rec
    elseif rec.status == "error" then
      h.totals.error = h.totals.error + 1
      h.errors[#h.errors + 1] = rec
    end

    -- Inline message (fail/error only), then the result line.
    if rec.status == "fail" or rec.status == "error" then
      local msg = message_prefix(rec.trace)
      if msg then
        h.write(msg .. "\n")
      end
    end

    if rec.status == "pass" then
      h.write(string.format(TAG.ok, rec.file, rec.line, fullname(rec), rec.duration_ms or 0))
    elseif rec.status == "skip" then
      h.write(string.format(TAG.skipped, rec.file, rec.line, fullname(rec), rec.duration_ms or 0))
    elseif rec.status == "fail" then
      h.write(string.format(TAG.failed, rec.file, rec.line, fullname(rec), rec.duration_ms or 0))
    elseif rec.status == "error" then
      h.write(string.format(TAG.errored, rec.file, rec.line, fullname(rec), rec.duration_ms or 0))
    end
  end

  function h.suite_end(summary)
    h.close_file()
    local file_count = 0
    for _ in pairs(h.files_seen) do
      file_count = file_count + 1
    end
    local total_tests = h.totals.pass + h.totals.skip + h.totals.fail + h.totals.error

    h.write(TAG.teardown)
    h.write(string.format(TAG.suite_end,
      total_tests, tests_word(total_tests),
      file_count, files_word(file_count), h.totals.duration))
    h.write(string.format(TAG.passed, h.totals.pass, tests_word(h.totals.pass)))

    local listed = h.totals.skip + h.totals.fail + h.totals.error

    if h.totals.skip > 0 then
      h.write(string.format(TAG.skip_header, h.totals.skip, tests_word(h.totals.skip)))
      for _, rec in ipairs(h.skips) do
        h.write(string.format(TAG.skip_name, rec.file, rec.line, fullname(rec)))
      end
    end
    if h.totals.fail > 0 then
      h.write(string.format(TAG.fail_header, h.totals.fail, tests_word(h.totals.fail)))
      for _, rec in ipairs(h.fails) do
        h.write(string.format(TAG.fail_name, rec.file, rec.line, fullname(rec)))
      end
    end
    if h.totals.error > 0 then
      h.write(string.format(TAG.error_header, h.totals.error, errors_word(h.totals.error)))
      for _, rec in ipairs(h.errors) do
        h.write(string.format(TAG.error_name, rec.file, rec.line, fullname(rec)))
      end
    end

    if listed > 0 then
      h.write("\n")
    end
    if h.totals.skip > 0 then
      h.write(string.format(TAG.footer_skip, h.totals.skip, tests_UPPER(h.totals.skip)))
    end
    if h.totals.fail > 0 then
      h.write(string.format(TAG.footer_fail, h.totals.fail, tests_UPPER(h.totals.fail)))
    end
    if h.totals.error > 0 then
      h.write(string.format(TAG.footer_error, h.totals.error, errors_UPPER(h.totals.error)))
    end

    h.flush()
  end

  return h
end

return M
