-- runner.output.plain — one-line-per-test output formatter (#1130).
--
-- Emits EXACTLY one self-contained line per test result record:
--
--   <STATUS>  <file>:<line>  <fullname>  (<N.NN ms>)[  <detail>]
--
-- followed by a single greppable summary line:
--
--   <N> passed, <M> failed, <X> errored, <Y> skipped  (ran in <T>s)
--
-- STATUS ∈ {PASS, FAIL, SKIP, ERROR} (natural length, NOT padded) is the first
-- token on the line, so `grep '^FAIL'` returns exactly the failure lines.
-- Fields are separated by exactly TWO spaces; detail is LAST and optional
-- (omitted for pass; present for fail/error/skip when a message survives
-- sanitization). The lowercase summary keywords ("passed"/"failed"/...) match
-- ONLY the summary line (per-test lines use UPPERCASE status), so CI can grep
-- `\d+(?= passed)` cleanly.
--
-- The handler SELF-TALLIES counts from the test_result stream and SELF-TIMES
-- via os.time() recorded at suite_start → delta at summary. The summary_arg
-- passed by the orchestrator is IGNORED (the orchestrator computes counts for
-- its own exit-code return; the handler doesn't trust it) — so it is fully
-- testable with summary(nil) and a fake record stream.
--
-- I/O via injected write/flush; flush ONLY at suite_start and summary — never
-- per record (avoids a per-test flush storm). The plain handler emits NO
-- header line; output begins immediately with per-test lines.
--
-- Pure Lua stdlib only (string, table, os, io); no runner.* or ljs.* imports.

local M = {}

local STATUS_UPPER = {
  pass = "PASS",
  fail = "FAIL",
  skip = "SKIP",
  error = "ERROR",
}

--- Full name = space-joined describe_path + " " + name (or just name).
local function fullname(rec)
  if rec.describe_path and #rec.describe_path > 0 then
    return table.concat(rec.describe_path, " ") .. " " .. rec.name
  end
  return rec.name
end

--- Inline message = prefix of `trace` before the first "\nstack traceback:".
--- Returns nil when there is no trace. Returns the whole trace when no stack
--- marker is present (strictly richer than rec.message, which is only the
--- first line).
local function message_prefix(trace)
  if not trace then
    return nil
  end
  local msg = trace:match("^(.-)\nstack traceback:")
  return msg or trace
end

--- Sanitize a detail string to a single line:
---   1. strip a leading "<path>:<line>: " location prefix (raw error() carries
---      it; luassert diffs don't; the file:line is already on the line, so the
---      prefix is redundant — stripping is a no-op when absent)
---   2. collapse internal newlines to single spaces (one-line invariant)
---   3. trim leading/trailing whitespace
--- Returns nil when the result is empty → the caller omits detail entirely.
local function sanitize(s)
  if s == nil then
    return nil
  end
  local out = s:gsub("^[^:%s]+:%d+: ", "") -- strip leading "path:line: "
  out = out:gsub("\r?\n", " ")             -- collapse newlines to spaces
  out = out:gsub("^%s+", "")               -- trim leading whitespace
  out = out:gsub("%s+$", "")               -- trim trailing whitespace
  if out == "" then
    return nil
  end
  return out
end

--- Extract the detail string for a record (nil = omit the detail field).
---   pass        → nil
---   fail/error  → message_prefix(trace) OR rec.message, then sanitize
---   skip        → rec.message, then sanitize
local function detail(rec)
  if rec.status == "pass" then
    return nil
  end
  local raw
  if rec.status == "skip" then
    raw = rec.message
  else -- "fail" or "error"
    raw = message_prefix(rec.trace)
    if raw == nil then
      raw = rec.message
    end
  end
  return sanitize(raw)
end

--- Construct a plain handler.
-- @param opts (table|nil) { write = fn(string), flush = fn() };
--   defaults to io.write/io.flush
-- @return table handler with suite_start / test_result / summary
function M.new(opts)
  opts = opts or {}
  local h = {
    write = opts.write or io.write,
    flush = opts.flush or io.flush,
    totals = { pass = 0, fail = 0, error = 0, skip = 0 },
    t0 = nil, -- wall-clock start in seconds (os.time)
  }

  --- Record the wall-clock start. Emits no header; flushes any pending bytes.
  function h.suite_start(total_tests)
    h.t0 = os.time()
    h.flush()
  end

  --- Emit one self-contained line for a result record and tally the outcome.
  function h.test_result(rec)
    local status = STATUS_UPPER[rec.status] or "ERROR"
    if h.totals[rec.status] ~= nil then
      h.totals[rec.status] = h.totals[rec.status] + 1
    end
    local line = string.format("%s  %s:%d  %s  (%.2f ms)",
      status, rec.file, rec.line or 0, fullname(rec), rec.duration_ms or 0)
    local d = detail(rec)
    if d then
      line = line .. "  " .. d
    end
    h.write(line .. "\n")
  end

  --- Emit the summary line (preceded by one blank line) and flush. The
  --- summary_arg is ignored — counts come from the self-tallied stream.
  function h.summary(summary_arg)
    local elapsed = h.t0 and (os.time() - h.t0) or 0
    local line = string.format(
      "%d passed, %d failed, %d errored, %d skipped  (ran in %ds)",
      h.totals.pass, h.totals.fail, h.totals.error, h.totals.skip, elapsed)
    h.write("\n" .. line .. "\n")
    h.flush()
  end

  return h
end

return M
