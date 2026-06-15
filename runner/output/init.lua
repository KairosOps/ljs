-- runner.output — output-handler interface + registry.
--
-- A handler is a table with three callbacks the orchestrator (#1122) invokes
-- in stable submission order (incidental; NOT a correctness guarantee — see
-- orchestrator.lua):
--
--   handler.suite_start(total_tests)   -- record the wall-clock t0 (no header)
--   handler.test_result(record)        -- emit one self-contained line per test; tally
--   handler.summary(summary_arg)       -- emit the summary line; flush
--
-- The handler performs ALL I/O via injected `write`/`flush` (constructor opts);
-- the executor/orchestrator do none. `record` is the frozen result record
-- (including `line`, per the #1119 schema amendment). `summary_arg` is provided
-- by the orchestrator for its own exit-code use; the plain handler is
-- SELF-TALLYING and ignores it (so it is fully testable with `summary(nil)` and
-- a fake record stream).
--
-- Only `plain` ships (#1130); it is the default. The `--output=NAME` flag stays
-- for forward-compatible pluggability (a future JSON/TAP handler can register
-- without interface changes — the 3-callback shape is handler-agnostic). A file
-- `output.lua` and dir `output/` cannot coexist on Lua's path, so the DIRECTORY
-- form (`output/init.lua` + `output/plain.lua`) is used.
--
-- Usage:
--   local output = require("runner.output")
--   local handler = output.get("plain", { write = io.write, flush = io.flush })

local M = {}

local HANDLERS = {
  plain = "runner.output.plain",
}

--- Construct a handler by name. `name` defaults to "plain"; `opts` is passed
--- through to the handler constructor (write/flush injection for testability).
-- @param name (string|nil) handler key; defaults to "plain"
-- @param opts (table|nil) handler constructor options
-- @return table handler with suite_start/test_result/summary
function M.get(name, opts)
  if name == nil then
    name = "plain"
  end
  local mod_name = HANDLERS[name]
  if not mod_name then
    local available = {}
    for k in pairs(HANDLERS) do
      available[#available + 1] = k
    end
    table.sort(available)
    error(string.format(
      "runner.output: unknown output handler %q (available: %s)",
      name, table.concat(available, ", ")
    ), 2)
  end
  return require(mod_name).new(opts)
end

return M
