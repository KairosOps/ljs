local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, run_js = H.transpile_ok, H.run_js

-- ============================================================================
-- Default parameters — transpile
-- ============================================================================

it("function with default parameter transpiles nil check", function()
  local code = transpile_ok("function f(x = 10) { return x; }")
  assert(code:find("_ljs_is_undef(x)", 1, true), "expected _ljs_is_undef check for default param")
end)

it("function with default parameter — default value used", function()
  local out = run_js("function f(x = 42) { return x; }\nconsole.log(f());")
  assert.are.equal("42\n", out)
end)

it("function with default parameter — provided value used", function()
  local out = run_js("function f(x = 42) { return x; }\nconsole.log(f(7));")
  assert.are.equal("7\n", out)
end)

it("function with multiple default parameters", function()
  local out = run_js("function f(a = 1, b = 2) { return a + b; }\nconsole.log(f());")
  assert.are.equal("3\n", out)
end)

it("function with mixed params and defaults", function()
  local out = run_js("function f(a, b = 5) { return a + b; }\nconsole.log(f(10));")
  assert.are.equal("15\n", out)
end)

it("function with default string parameter", function()
  local out = run_js('function f(s = "hi") { return s; }\nconsole.log(f());')
  assert.are.equal("hi\n", out)
end)

-- ============================================================================
-- Rest parameters — transpile
-- ============================================================================

it("function with rest parameter transpiles to array pack", function()
  local code = transpile_ok("function f(...args) { return args; }")
  assert(
    code:find("local args = _ljs_arr_lit(...)", 1, true),
    "expected local args = _ljs_arr_lit(...)"
  )
end)

it("function with rest parameter collects arguments", function()
  local out = run_js("function f(...args) { return args.length; }\nconsole.log(f(1, 2, 3));")
  assert.are.equal("3\n", out)
end)

it("function with rest parameter — access individual elements", function()
  local out = run_js("function f(...args) { return args[0]; }\nconsole.log(f(10, 20));")
  assert.are.equal("10\n", out)
end)

it("function with regular and rest parameters", function()
  local out =
    run_js("function f(a, b, ...rest) { return rest.length; }\nconsole.log(f(1, 2, 3, 4));")
  assert.are.equal("2\n", out)
end)

-- ============================================================================
-- Arrow functions with default/rest
-- ============================================================================

it("arrow function with default parameter", function()
  local out = run_js("let f = (x = 5) => x;\nconsole.log(f());")
  assert.are.equal("5\n", out)
end)

it("arrow function with rest parameter", function()
  local out = run_js("let f = (...args) => args.length;\nconsole.log(f(1, 2, 3));")
  assert.are.equal("3\n", out)
end)

-- ============================================================================
-- Function expressions with default/rest
-- ============================================================================

it("function expression with default parameter", function()
  local out = run_js("let f = function(x = 99) { return x; };\nconsole.log(f());")
  assert.are.equal("99\n", out)
end)

it("function expression with rest parameter", function()
  local out = run_js("let f = function(...args) { return args.length; };\nconsole.log(f(1, 2));")
  assert.are.equal("2\n", out)
end)

-- ============================================================================
-- $ identifier in params
-- ============================================================================

it("function param with $ produces valid Lua", function()
  local code = transpile_ok("function foo($x) { return $x; }")
  assert(code:find("_0024_x", 1, true), "expected mangled $x in output")
end)

it("function param with $ — runtime value", function()
  local out = run_js("function foo($x) { return $x; }\nconsole.log(foo(42));")
  assert.are.equal("42\n", out)
end)

it("default param with $ produces valid Lua", function()
  local code = transpile_ok("function foo($x = 1) { return $x; }")
  assert(code:find("_0024_x", 1, true), "expected mangled $x in output")
  assert(code:find("_ljs_is_undef", 1, true), "expected undef check for default param")
end)

it("default param with $ — default used", function()
  local out = run_js("function foo($x = 42) { return $x; }\nconsole.log(foo());")
  assert.are.equal("42\n", out)
end)

it("default param with $ — provided value used", function()
  local out = run_js("function foo($x = 42) { return $x; }\nconsole.log(foo(7));")
  assert.are.equal("7\n", out)
end)

it("rest param with $ produces valid Lua", function()
  local code = transpile_ok("function foo(...$args) { return $args.length; }")
  assert(code:find("_0024_args", 1, true), "expected mangled $args in output")
end)

it("rest param with $ — runtime value", function()
  local out = run_js("function foo(...$args) { return $args.length; }\nconsole.log(foo(1, 2, 3));")
  assert.are.equal("3\n", out)
end)
