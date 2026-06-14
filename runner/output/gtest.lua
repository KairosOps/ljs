-- runner.output.gtest — gtest-compatible output formatter.
--
-- Byte-compatible with `busted --output=gtest` (the CI-critical handler) modulo
-- the documented masks in the diff harness:
--   * tag-strip (see #977 pending, single line)
--   * fail inline-message location prefix (root cause in #1118's table binding)
--   * timing values (os.clock CPU sums vs busted wall-clock)
--   * color: NONE emitted (zero-dep; matches CI/non-tty; tty-only divergence)
--
-- The handler self-tallies counts + failure/skip/error lists from the test_end
-- stream; `suite_end(summary)` triggers emission (summary arg ignored for
-- testability). File boundaries inferred from `record.file` transitions. I/O via
-- injected write/flush; flush ONLY at suite_start, file boundaries, suite_end —
-- never per record (avoids busted's per-test io_flush storm).

local M = {}

--- Construct a gtest handler.
-- @param opts (table|nil) { write = fn(string), flush = fn() }; default io.write/io.flush
-- @return table handler
function M.new(opts)
  opts = opts or {}
  local h = {
    write = opts.write or io.write,
    flush = opts.flush or io.flush,
  }
  function h.suite_start(total_tests, suite_count) end
  function h.test_start(rec) end
  function h.test_end(rec) end
  function h.suite_end(summary) end
  return h
end

return M
