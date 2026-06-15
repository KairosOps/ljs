-- runner.output — output-handler interface + registry.
--
-- A handler is a table with four callbacks the orchestrator (#1122) invokes in
-- deterministic record order:
--
--   handler.suite_start(total_tests, suite_count)  -- emit header
--   handler.test_start(record)                      -- emit "[ RUN      ] ..." line
--   handler.test_end(record)                        -- emit inline msg + result line; tally
--   handler.suite_end(summary)                      -- emit summary block
--
-- The handler performs ALL I/O via injected `write`/`flush` (constructor opts);
-- the executor/orchestrator do none. `record` is the frozen result record (now
-- with `line`, per the #1119 schema amendment). `summary` is provided by the
-- orchestrator for its own exit-code use; the gtest handler is SELF-TALLYING
-- and ignores it (so it is fully testable with `suite_end(nil)` and a fake
-- record stream).
--
-- Only `gtest` ships (#1117 Decision 8); it is the default. A file `output.lua`
-- and dir `output/` cannot coexist on Lua's path, so the DIRECTORY form
-- (`output/init.lua` + `output/gtest.lua`) is used — #1119 listed both forms;
-- this resolves it.
--
-- Usage:
--   local output = require("runner.output")
--   local handler = output.get("gtest", { write = io.write, flush = io.flush })

local M = {}

local HANDLERS = {
  gtest = "runner.output.gtest",
  plain = "runner.output.plain",
}

--- Construct a handler by name. `name` defaults to "gtest"; `opts` is passed
--- through to the handler constructor (write/flush injection for testability).
-- @param name (string|nil) handler key; defaults to "gtest"
-- @param opts (table|nil) handler constructor options
-- @return table handler with suite_start/test_start/test_end/suite_end (gtest)
--   or suite_start/test_result/summary (plain)
function M.get(name, opts)
  if name == nil then
    name = "gtest"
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
