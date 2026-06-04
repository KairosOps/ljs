local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, emit_ok, run_js = H.transpile_ok, H.emit_ok, H.run_js

test("console.log emits _ljs_console_log", function()
  local code = emit_ok('console.log("hello")')
  assert_eq(code, '_ljs_console_log("hello")\n')
end)
