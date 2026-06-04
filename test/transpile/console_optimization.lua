local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, emit_ok, run_js = H.transpile_ok, H.emit_ok, H.run_js

test("console.log emits _ljs_console_log", function()
  local code = emit_ok('console.log("hello")')
  assert_eq(code, '_ljs_console_log("hello")\n')
end)

test("console.error emits _ljs_console_error", function()
  local code = emit_ok('console.error("bad")')
  assert_eq(code, '_ljs_console_error("bad")\n')
end)

test("console.warn emits _ljs_console_warn", function()
  local code = emit_ok('console.warn("caution")')
  assert_eq(code, '_ljs_console_warn("caution")\n')
end)

test("console.info emits _ljs_console_info", function()
  local code = emit_ok('console.info("note")')
  assert_eq(code, '_ljs_console_info("note")\n')
end)

test("computed member console['log'] NOT optimized", function()
  local code = emit_ok('console["log"]("x")')
  assert(code:find("_ljs_call_member"), "computed access should use _ljs_call_member")
  assert(not code:find("_ljs_console_log"), "computed access should not use _ljs_console_log")
end)
