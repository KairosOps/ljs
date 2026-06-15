-- runner.orchestrator — parallel test-runner parent (process worker pool).
--
-- WIRE PROTOCOL (line-delimited, over stdout → per-slot tmpfile):
--   Parent writes ALL work items to one items-file (one serialized item per line).
--   Each worker is spawned as:  timeout T lua <runner_script> --worker \
--       --items-file=F --item-index=I  > <tmpfile> 2> <errfile>
--   Worker emits to its stdout (→ tmpfile), EVERY protocol line prefixed with
--   PROTO_PREFIX (a 0x01 sentinel) so stray stdout from the code under test
--   (e.g. a console.log leak) cannot corrupt the stream — parse_worker_output
--   ignores all non-prefixed lines:
--     <PROTO_PREFIX>READY\n
--     <PROTO_PREFIX><record-line-1>\n ...
--     <PROTO_PREFIX>DONE <pass> <fail> <error> <skip>\n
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
--   --jobs=1 and --jobs=N produce the same SET of results AND fixes Delta 1.
--   The Phase-3 shard slice in runner.discovery stays in place but is unused by
--   dispatch (available for a future test262 per-shard optimization).
--
-- SERIALIZATION: a custom byte-wise quote() (NOT string.format("%q") — Lua 5.5's
--   %q emits ACTUAL newlines inside literals for readability, which would
--   shatter the line-delimited protocol). Generic recursive serialize() handles
--   strings/numbers/booleans/nil/tables; SEQUENCE tables (keys 1..n) are emitted
--   positionally so ipairs works after deserialize via load("return "..line)().
--
-- TEMP-FILE FAN-OUT + STREAMING: each worker writes its record stream to its
--   OWN tmpfile via shell redirection; the parent launches up to `jobs` workers
--   concurrently via io.popen, reaps round-robin via close(), and reads each
--   tmpfile AFTER its worker exits (file is complete; no partial reads, no
--   pipe-buffer deadlock — that deadlock only afflicts concurrent live PIPE
--   reads, which we never do). The reaped worker's records are emitted to the
--   handler IMMEDIATELY (streaming): output appears continuously as files/tests
--   finish, not buffered until the end. Granularity is per work item — per FILE
--   for the ljs suite, per TEST for test262. Output order is completion order
--   (non-deterministic across runs); this is valid because the one-line-per-test
--   format (#1130) is self-contained per test and the correctness contract is
--   SET-equality across job counts, not byte-order.
--
-- LAYERING: pure Lua stdlib only (io, os, string, table, math). NO imports of
--   runner.* or ljs.*. The output handler and runner-script path are passed IN
--   via opts (the parent — bin/runner — wires the layers and calls M.run).

local M = {}

-- Sentinel prefix marking every protocol line on the worker→parent stdout
-- channel: a single SOH (0x01) byte. Control bytes never appear inside a
-- serialized record (quote() escapes them) and are essentially absent from test
-- code output, so stray stdout from the code under test (e.g. a console.log
-- that bypasses the test helper's io.stdout capture — observed in real specs)
-- cannot corrupt the protocol: parse_worker_output simply ignores non-prefixed
-- lines. The worker writes PROTO_PREFIX.."READY"/record/DONE; the parent strips
-- it on read.
M.PROTO_PREFIX = "\x01"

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
--- Protocol lines are those prefixed with PROTO_PREFIX; ALL other (stray) lines
--- — e.g. console.log output leaked by the code under test — are ignored. Among
--- protocol lines the shape is:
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
  local prefix = M.PROTO_PREFIX
  local plen = #prefix

  -- Collect protocol lines (prefix stripped); ignore stray non-prefixed lines.
  local protos = {}
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    if line:sub(1, plen) == prefix then
      protos[#protos + 1] = line:sub(plen + 1)
    end
  end
  if #protos == 0 or protos[1] ~= "READY" then
    return nil
  end

  -- Collect record lines until DONE.
  local records = {}
  local i = 2
  while i <= #protos do
    local pl = protos[i]
    if pl == "DONE" or pl:sub(1, 5) == "DONE " then
      break
    end
    local rec = M.deserialize_line(pl)
    if rec == nil then
      return nil  -- corrupt record line
    end
    records[#records + 1] = rec
    i = i + 1
  end
  if i > #protos then
    return nil  -- ran off the end with no DONE
  end

  local done_line = protos[i]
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
--- line=0 so the output handler's %d format is happy. The worker's stderr (if
--- any) is folded into `trace` for diagnosis.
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

-- ===========================================================================
-- Parent loop
-- ===========================================================================

--- Read a whole file into a string; returns "" if unreadable.
local function read_file(path)
  local f = io.open(path, "r")
  if not f then
    return ""
  end
  local s = f:read("*a")
  f:close()
  return s or ""
end

--- Run work items through a pool of `jobs` worker subprocesses. Each worker's
--- records are emitted to the handler the moment that worker completes
--- (STREAMING, in completion order) — NOT buffered to the end. Output order is
--- therefore non-deterministic across runs; this is valid because the
--- one-line-per-test format is self-contained per test. The correctness contract
--- is SET-equality across job counts (same fixture, --jobs=1 vs --jobs=N produce
--- the same SET of result lines modulo per-test ms + the summary's wall-clock
--- seconds). On worker crash/timeout/nonzero-exit, ONE error record is
--- synthesized for the item and the run continues.
--
-- opts:
--   jobs           = number (default 1; minimum 1)
--   handler        = output handler (suite_start/test_result/summary); nil = no I/O
--   runner_script  = path to bin/runner (required to spawn workers)
--   timeout        = per-worker seconds (default 300)
--   extra_args     = array of extra argv strings echoed to workers (optional)
-- @param work_items (table) array of work items
-- @param opts (table)
-- @return summary {pass,fail,error,skip}
function M.run(work_items, opts)
  opts = opts or {}
  local jobs = opts.jobs or 1
  if jobs < 1 then jobs = 1 end
  local handler = opts.handler
  local runner_script = opts.runner_script
  local timeout_s = opts.timeout or 300
  local n = #work_items

  -- Write the items-file (one serialized item per physical line).
  local items_file = os.tmpname()
  local f = assert(io.open(items_file, "w"))
  for i = 1, n do
    f:write(M.serialize(work_items[i]) .. "\n")
  end
  f:close()

  if handler then handler.suite_start(n) end

  -- Summary tallied as each worker's records stream out (see reap()).
  local summary = { pass = 0, fail = 0, error = 0, skip = 0 }

  -- Slot pool: each slot owns a stdout tmpfile + stderr tmpfile (reused across
  -- items dispatched to that slot). At most `jobs` workers run concurrently.
  local slots = {}
  for s = 1, jobs do
    slots[s] = {
      out = os.tmpname(),
      err = os.tmpname(),
      handle = nil,
      item_index = nil,
    }
  end

  local function launch(s, i)
    local cmd = M.build_worker_cmd(
      runner_script, items_file, i, slots[s].out, slots[s].err, timeout_s, opts.extra_args)
    slots[s].item_index = i
    slots[s].handle = io.popen(cmd, "r")
  end

  -- Reap one slot: wait for its worker to exit, read + parse the tmpfile, then
  -- EMIT each record to the handler IMMEDIATELY (streaming) and tally. The
  -- one-line-per-test format is self-contained per test, so completion order is
  -- valid output. On crash/timeout/nonzero-exit, synthesize one error record.
  local function reap(s)
    local ok = slots[s].handle:close()
    local parsed = M.parse_worker_output(read_file(slots[s].out))
    local i = slots[s].item_index
    local records
    if ok == true and parsed ~= nil then
      records = parsed.records
    else
      records = { M.synthesize_error(work_items[i], read_file(slots[s].err)) }
    end
    for _, r in ipairs(records) do
      if handler then
        handler.test_result(r)
      end
      local st = r.status
      if st == "pass" then summary.pass = summary.pass + 1
      elseif st == "fail" then summary.fail = summary.fail + 1
      elseif st == "error" then summary.error = summary.error + 1
      elseif st == "skip" then summary.skip = summary.skip + 1 end
    end
    slots[s].handle = nil
    slots[s].item_index = nil
  end

  -- Initial fill: launch up to `jobs` workers in index order.
  local next_item = 1
  for s = 1, jobs do
    if next_item <= n then
      launch(s, next_item)
      next_item = next_item + 1
    end
  end

  -- Round-robin reap + refill until no slot is busy. io.popen launches are
  -- concurrent (workers run in the background); close() blocks on THAT worker
  -- only. Each reaped worker's records stream out immediately — no buffering,
  -- so output appears continuously as files/tests finish rather than all at
  -- the end. While one slot's close() blocks (e.g. a hang), other slots' workers
  -- keep executing OS-scheduled and are reaped quickly once we reach them.
  while true do
    local any_busy = false
    for s = 1, jobs do
      if slots[s].handle ~= nil then
        any_busy = true
        reap(s)
        if next_item <= n then
          launch(s, next_item)
          next_item = next_item + 1
        end
      end
    end
    if not any_busy then break end
  end

  if handler then handler.summary(summary) end

  -- Cleanup tmpfiles.
  os.remove(items_file)
  for s = 1, jobs do
    os.remove(slots[s].out)
    os.remove(slots[s].err)
  end

  return summary
end

return M
