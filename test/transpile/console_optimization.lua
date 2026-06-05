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

test("shadowed console.log NOT optimized", function()
  local code = emit_ok("let console = {}; console.log(x);")
  assert(code:find("_ljs_call_member"), "shadowed console should use _ljs_call_member")
  assert(not code:find("_ljs_console_log"), "shadowed console should not use _ljs_console_log")
end)

test("console.log.apply still generic", function()
  local code = emit_ok("console.log.apply(null, args)")
  assert(code:find("_ljs_call_member"), "apply should use _ljs_call_member")
  assert(not code:find("_ljs_console_log"), "apply should not use _ljs_console_log")
end)

test("console.log with spread args emits _ljs_console_log", function()
  local code = emit_ok("console.log(...arr)")
  assert(code:find("_ljs_console_log"), "spread console.log should use _ljs_console_log")
  assert(not code:find("_ljs_call_member"), "spread console.log should not use _ljs_call_member")
end)

test("console.error with spread args emits _ljs_console_error", function()
  local code = emit_ok("console.error(...arr)")
  assert(code:find("_ljs_console_error"), "spread console.error should use _ljs_console_error")
end)

test("run_js: console.log prints to stdout", function()
  local output = run_js('console.log("hello")')
  assert_eq(output, "hello\n")
end)

test("run_js: console.error prints to stderr", function()
  local output = run_js('console.error("err")')
  assert_eq(output, "err\n")
end)

test("run_js: console.log with multiple args", function()
  local output = run_js("console.log(1, 2, 3)")
  assert_eq(output, "1 2 3\n")
end)

test("run_js: console.log with object arg", function()
  local output = run_js("console.log({a: 1})")
  assert_eq(output, "{ a: 1 }\n")
end)
