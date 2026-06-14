-- runner.orchestrator — parallel test-runner parent (process worker pool).
--
-- WIRE PROTOCOL (line-delimited, over stdout → per-slot tmpfile):
--   Parent writes ALL work items to one items-file (one serialized item per line).
--   Each worker is spawned as:  timeout T lua <runner_script> --worker \
--       --items-file=F --item-index=I  > <tmpfile> 2> <errfile>
--   Worker emits to its stdout (→ tmpfile):
--     READY\n
--     <record-line-1>\n ...
--     DONE <pass> <fail> <error> <skip>\n
--   Each <record-line-N> is a single-line serialized record (see serialize()).
--   Worker MUST io.flush() then os.exit(0, true) after DONE.
--
-- PER-ITEM SUBPROCESS MODEL (deviation from the #1122 issue's per-shard wording):
--   One fresh subprocess per work item (NOT per shard). This is FORCED by the
--   Delta-1 acceptance of #1121: test/helpers/transpile.lua:run_lua_source does
--   `load(code)` with NO env, so spec files write to process _G. A shared shard
--   process would let an earlier file's _G pollution leak into later files (e.g.
--   strict_mode's `y = 1` ReferenceError check fails once an earlier spec set
--   _G.y). Only a fresh process per item guarantees fresh _G, which makes
--   --jobs=1 byte-identical to --jobs=N AND fixes Delta 1. The Phase-3 shard
--   slice in runner.discovery stays in place but is unused by dispatch
--   (available for a future test262 per-shard optimization).
--
-- SERIALIZATION: a custom byte-wise quote() (NOT string.format("%q") — Lua 5.5's
--   %q emits ACTUAL newlines inside literals for readability, which would
--   shatter the line-delimited protocol). Generic recursive serialize() handles
--   strings/numbers/booleans/nil/tables; SEQUENCE tables (keys 1..n) are emitted
--   positionally so ipairs works after deserialize via load("return "..line)().
--
-- TEMP-FILE FAN-OUT: each worker writes its record stream to its OWN tmpfile
--   via shell redirection; the parent launches up to `jobs` workers concurrently
--   via io.popen, reaps round-robin via close(), and reads each tmpfile AFTER its
--   worker exits (file is complete; no partial reads, no pipe-buffer deadlock).
--   Tradeoff: no live progress streaming (accepted for v1).
--
-- LAYERING: pure Lua stdlib only (io, os, string, table, math). NO imports of
--   runner.* or ljs.*. The output handler and runner-script path are passed IN
--   via opts (the parent — bin/runner — wires the layers and calls M.run).

local M = {}

-- ===========================================================================
-- Serialization
-- ===========================================================================

--- Byte-wise one-line string quoter. Emits a Lua string literal with ZERO
--- actual newlines (newline → backslash-n), so the result is safe for a
--- line-delimited protocol. NOT string.format("%q") (Lua 5.5 %q spans multiple
--- lines for readability). Round-trips via load("return "..quote(s))().
-- @param s (any) coerced to string
-- @return string a one-line Lua string literal
function M.quote(s)
  s = tostring(s)
  local out = { '"' }
  for i = 1, #s do
    local b = s:byte(i)
    if b == 34 then
      out[#out + 1] = '\\"'      -- "
    elseif b == 92 then
      out[#out + 1] = '\\\\'     -- \
    elseif b == 10 then
      out[#out + 1] = '\\n'      -- newline -> literal \n
    elseif b == 13 then
      out[#out + 1] = '\\r'
    elseif b == 9 then
      out[#out + 1] = '\\t'
    elseif b == 0 then
      out[#out + 1] = '\\0'
    elseif b < 32 or b == 127 then
      out[#out + 1] = string.format('\\%d', b)
    else
      out[#out + 1] = s:sub(i, i)  -- printable byte as-is
    end
  end
  out[#out + 1] = '"'
  return table.concat(out)
end

--- True iff t is a 1-based integer sequence: keys are exactly 1..#t (no hash
--- part). Used by serialize to emit describe_path positionally so ipairs works
--- after deserialize.
local function is_sequence(t)
  local n = #t
  if n == 0 then
    return false  -- empty table: ambiguous, treat as empty hash (serializes to {})
  end
  local count = 0
  for _ in pairs(t) do
    count = count + 1
  end
  return count == n
end

--- Generic recursive value serializer. Strings via quote(); numbers/booleans/nil
--- verbatim; tables as positional sequences (when keys are 1..n) or [key]=value
--- hash literals. Output is ONE line (no embedded newlines).
-- @param v (any)
-- @return string
function M.serialize(v)
  local t = type(v)
  if t == "string" then
    return M.quote(v)
  elseif t == "number" then
    return tostring(v)
  elseif t == "boolean" then
    return tostring(v)
  elseif t == "nil" then
    return "nil"
  elseif t == "table" then
    if is_sequence(v) then
      local parts = {}
      for i = 1, #v do
        parts[#parts + 1] = M.serialize(v[i])
      end
      return "{" .. table.concat(parts, ",") .. "}"
    end
    local parts = {}
    for k, val in pairs(v) do
      parts[#parts + 1] = "[" .. M.quote(tostring(k)) .. "]=" .. M.serialize(val)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  -- functions/threads/userdata: stringify defensively
  return M.quote(tostring(v))
end

--- Deserialize one line (a serialized Lua literal) back to a value.
--- Returns nil on malformed input.
-- @param line (string) a single serialized line
-- @return value|nil
function M.deserialize_line(line)
  if line == nil or line == "" then
    return nil
  end
  local fn, err = load("return " .. line)
  if not fn then
    return nil
  end
  return fn()
end

-- ===========================================================================
-- Worker-output protocol parsing
-- ===========================================================================

--- Parse a worker's complete stdout (captured to a tmpfile and read in full).
--- Expected shape:
---   READY\n
---   <record-line>...\n   (zero or more)
---   DONE <pass> <fail> <error> <skip>\n
--- Returns { records = {rec,...}, counts = {pass,fail,error,skip} } or nil if
--- the protocol is violated (no READY, no DONE, malformed DONE, count mismatch,
--- or a corrupt record line). Partial output is NEVER trusted.
-- @param text (string|nil) the worker's full stdout
-- @return table|nil
function M.parse_worker_output(text)
  if text == nil or text == "" then
    return nil
  end
  local lines = {}
  for ln in (text .. "\n"):gmatch("([^\n]*)\n") do
    lines[#lines + 1] = ln
  end

  -- Skip leading blank lines, then require READY.
  local idx = 1
  while idx <= #lines and lines[idx] == "" do
    idx = idx + 1
  end
  if idx > #lines or lines[idx] ~= "READY" then
    return nil
  end
  idx = idx + 1

  -- Collect record lines until DONE.
  local records = {}
  while idx <= #lines do
    local line = lines[idx]
    if line == "DONE" or line:sub(1, 5) == "DONE " then
      break
    end
    if line ~= "" then
      local rec = M.deserialize_line(line)
      if rec == nil then
        return nil  -- corrupt record line
      end
      records[#records + 1] = rec
    end
    idx = idx + 1
  end
  if idx > #lines then
    return nil  -- ran off the end with no DONE
  end

  local done_line = lines[idx]
  local p, f, e, s = done_line:match("^DONE%s+(%-?%d+)%s+(%-?%d+)%s+(%-?%d+)%s+(%-?%d+)$")
  if not p then
    return nil  -- malformed DONE
  end
  local counts = {
    pass = tonumber(p),
    fail = tonumber(f),
    error = tonumber(e),
    skip = tonumber(s),
  }
  local total = counts.pass + counts.fail + counts.error + counts.skip
  if #records ~= total then
    return nil  -- count mismatch
  end
  return { records = records, counts = counts }
end

--- Build a single error record for a work item whose worker crashed/timed out/
--- exited nonzero. Shape mirrors bin/runner's <register> synthetic record;
--- line=0 so gtest's %d format is happy. The worker's stderr (if any) is folded
--- into `trace` for diagnosis.
-- @param work_item (table) { suite=, id=, ... }
-- @param stderr_text (string|nil) the worker's captured stderr
-- @return table result record
function M.synthesize_error(work_item, stderr_text)
  local trace = nil
  if stderr_text and stderr_text ~= "" then
    trace = stderr_text
  end
  return {
    suite = work_item.suite,
    file = work_item.id,
    describe_path = {},
    name = "<worker>",
    status = "error",
    duration_ms = 0,
    message = "worker crashed, timed out, or exited nonzero",
    trace = trace,
    line = 0,
  }
end

-- ===========================================================================
-- Subprocess command construction
-- ===========================================================================

--- Shell-single-quote a value (POSIX-safe): wrap in '...' and escape embedded
--- single-quotes as '\''.
local function shell_quote(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

--- Build the shell command for one worker subprocess (used by M.run). All path
--- args are shell-quoted; the result is safe to pass to io.popen.
-- @param runner_script (string) path to bin/runner
-- @param items_file (string) path to the shared items-file
-- @param index (number) 1-based item index this worker reads
-- @param tmpfile (string) per-slot stdout tmpfile
-- @param errfile (string) per-slot stderr tmpfile
-- @param timeout_s (number|nil) per-worker timeout (default 300)
-- @param extra_args (table|nil) array of extra argv strings echoed to the worker
-- @return string shell command
function M.build_worker_cmd(runner_script, items_file, index, tmpfile, errfile, timeout_s, extra_args)
  timeout_s = timeout_s or 300
  local cmd = {
    "timeout", tostring(timeout_s), "lua", shell_quote(runner_script), "--worker",
    "--items-file=" .. shell_quote(items_file),
    "--item-index=" .. tostring(index),
  }
  for _, a in ipairs(extra_args or {}) do
    cmd[#cmd + 1] = shell_quote(a)
  end
  cmd[#cmd + 1] = "> " .. shell_quote(tmpfile)
  cmd[#cmd + 1] = "2> " .. shell_quote(errfile)
  return table.concat(cmd, " ")
end

--- Best-effort CPU count via `nproc`; fallback 1.
-- @return number >= 1
function M.nproc()
  local p = io.popen("nproc 2>/dev/null")
  if not p then
    return 1
  end
  local out = p:read("*l") or ""
  p:close()
  local n = tonumber(out:match("^%s*(%d+)%s*$"))
  if not n or n < 1 then
    return 1
  end
  return n
end

return M
