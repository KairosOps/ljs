local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, expr_code, run_js = H.transpile_ok, H.expr_code, H.run_js

-- ============================================================================
-- Unit tests — objects and arrays
-- ============================================================================

test("empty object", function()
  local code = expr_code("({});")
  assert_eq(code, "_ljs_object({})")
end)

test("object with identifier keys", function()
  local code = expr_code("({a: 1, b: 2});")
  assert_eq(code, "_ljs_object({a = 1, b = 2})")
end)

test("object with string keys", function()
  local code = expr_code('({"key": 1});')
  assert_eq(code, '_ljs_object({["key"] = 1})')
end)

test("empty array", function()
  local code = expr_code("[]")
  assert_eq(code, "_ljs_arr_lit()")
end)

test("array with elements", function()
  local code = expr_code("[1, 2, 3]")
  assert_eq(code, "_ljs_arr_lit(1, 2, 3)")
end)

test("dot access", function()
  local code = expr_code("obj.prop")
  assert_eq(code, "local _ = _ljs_to_object(obj).prop")
end)

test("computed string key no offset", function()
  local code = expr_code('obj["key"]')
  assert_eq(code, 'local _ = _ljs_to_object(obj)["key"]')
end)

test("computed expression key uses _ljs_index", function()
  local code = expr_code("arr[i]")
  assert_eq(code, "local _ = _ljs_to_object(arr)[_ljs_index(i)]")
end)

-- ============================================================================
-- Runtime fix: string variable keys must not get +1 (#292)
-- ============================================================================

test("string variable as computed key works (#292)", function()
  local output = run_js([[
    let k = "a";
    let o = {a: 1};
    console.log(o[k]);
  ]])
  assert_eq(output:match("%S+"), "1")
end)

test("numeric string variable as computed key works (#292)", function()
  local output = run_js([[
    let k = "0";
    let arr = [42, 99];
    console.log(arr[k]);
  ]])
  assert_eq(output:match("%S+"), "42")
end)

test("number variable as array index works (#292)", function()
  local output = run_js([[
    let i = 0;
    let arr = [10, 20];
    console.log(arr[i]);
  ]])
  assert_eq(output:match("%S+"), "10")
end)

-- ============================================================================
-- Unit tests — console.log
-- ============================================================================

test("console.log routes through _ljs_call_member", function()
  local code = transpile_ok("console.log(x);")
  assert(
    code:find('_ljs_call_member(console, "log", x)', 1, true),
    'expected _ljs_call_member(console, "log", x)'
  )
  assert(
    code:find("local function _ljs_call_member"),
    "expected _ljs_call_member helper definition"
  )
end)

test("console.log with multiple args routes through _ljs_call_member", function()
  local code = transpile_ok('console.log("a", "b");')
  assert(
    code:find('_ljs_call_member(console, "log", "a", "b")', 1, true),
    "expected _ljs_call_member with multiple args"
  )
end)

-- ============================================================================
-- Method shorthand transpile
-- ============================================================================

test("method shorthand transpiles to function value", function()
  local code = transpile_ok("let o = { foo() { return 1; } };")
  assert(code:find("foo = _ljs_fn(function", 1, true), "expected foo = _ljs_fn(function")
  assert(code:find(', "foo",'), "expected name arg 'foo' in _ljs_fn call (#346)")
  assert(code:find("return 1"), "expected return 1")
end)

test("method shorthand .name is correct at runtime (#346)", function()
  local output = run_js([[
    let o = { greet() { return "hi"; } };
    console.log(o.greet.name);
  ]])
  assert_eq(output:match("%S+"), "greet")
end)

test("method shorthand with params transpiles correctly", function()
  local code = transpile_ok("let o = { add(a, b) { return a + b; } };")
  assert(
    code:find("add = _ljs_fn(function(_ljs_this, a, b)", 1, true),
    "expected add = _ljs_fn(function(_ljs_this, a, b)"
  )
end)

test("shorthand property transpiles to key = key", function()
  local code = expr_code("({x});")
  assert_eq(code, "_ljs_object({x = x})")
end)

test("multiple shorthand properties", function()
  local code = expr_code("({x, y});")
  assert_eq(code, "_ljs_object({x = x, y = y})")
end)

test("mixed regular, shorthand, and method", function()
  local code = transpile_ok("let o = { a: 1, b, c() { return 3; } };")
  assert(code:find("a = 1"), "expected a = 1")
  assert(code:find("b = b"), "expected b = b")
  assert(code:find("c = _ljs_fn(function", 1, true), "expected c = _ljs_fn(function")
end)

-- ============================================================================
-- Integration — run_js for method shorthand
-- ============================================================================

test("method shorthand is callable", function()
  local output = run_js("let o = { double(x) { return x * 2; } }; console.log(o.double(5));")
  assert_eq(output:gsub("%s+", ""), "10")
end)

test("method shorthand with no params", function()
  local output = run_js("let o = { answer() { return 42; } }; console.log(o.answer());")
  assert_eq(output:gsub("%s+", ""), "42")
end)

test("shorthand property uses variable value", function()
  local output = run_js("let x = 99; let o = { x }; console.log(o.x);")
  assert_eq(output:gsub("%s+", ""), "99")
end)

test("sparse array with hole emits nil (#191)", function()
  local code = expr_code("[1,,3]")
  assert_eq(code, "_ljs_arr_lit(1, nil, 3)")
end)

test("leading hole in array (#191)", function()
  local code = expr_code("[,1,2]")
  assert_eq(code, "_ljs_arr_lit(nil, 1, 2)")
end)

test("multiple consecutive holes in array (#191)", function()
  local code = expr_code("[1,,,4]")
  assert_eq(code, "_ljs_arr_lit(1, nil, nil, 4)")
end)

test("trailing comma does not add slot (#191)", function()
  local code = expr_code("[1,2,]")
  assert_eq(code, "_ljs_arr_lit(1, 2)")
end)

test("method shorthand mixed with shorthand property", function()
  local output = run_js([[
    let name = "world";
    let o = {
      name,
      greet() { return "hello " + name; }
    };
    console.log(o.name);
    console.log(o.greet());
  ]])
  local cleaned = output:gsub("%s+", "")
  assert_eq(cleaned, "worldhelloworld")
end)

-- ============================================================================
-- $ identifier in object literals
-- ============================================================================

test("object literal with $ key produces bracket notation", function()
  local code = expr_code("({$x: 1});")
  assert(code:find('%["$x"%]'), "expected bracket key for $x")
end)

test("object literal with $ key — runtime value", function()
  local out = run_js('let o = {$x: 42};\nconsole.log(o.$x);')
  assert_eq(out, "42\n")
end)

test("object shorthand with $ produces valid Lua", function()
  local code = expr_code("let $x = 1; ({$x});")
  assert(code:find('_0024_x'), "expected mangled $x")
end)

test("object shorthand with $ — runtime value", function()
  local out = run_js('let $x = 42; let o = {$x};\nconsole.log(o.$x);')
  assert_eq(out, "42\n")
end)

test("boolean key 'true' in object literal (#593)", function()
  local out = run_js('let o = {true: 1};\nconsole.log(o["true"]);')
  assert_eq(out, "1\n")
end)

test("boolean key 'false' in object literal (#593)", function()
  local out = run_js('let o = {false: 0};\nconsole.log(o["false"]);')
  assert_eq(out, "0\n")
end)

test("both boolean keys in object literal (#593)", function()
  local out = run_js('let o = {true: 1, false: 0};\nconsole.log(o["true"], o["false"]);')
  assert(out:find("1") and out:find("0"), "expected both 1 and 0 in output, got: " .. out)
end)

test("dot access with boolean key (#593)", function()
  local out = run_js('let o = {true: 1};\nconsole.log(o.true);')
  assert_eq(out, "1\n")
end)

-- ============================================================================
-- UNICODE ESCAPE SEQUENCES IN IDENTIFIERS (#596)
-- ============================================================================

test("escaped reserved word 'in' as property key (#596)", function()
  local out = run_js('let o = { \\u0069n: 42 };\nconsole.log(o["in"]);')
  assert_eq(out, "42\n")
end)

test("dot access with escaped property name (#596)", function()
  local out = run_js('let o = { foo: 99 };\nconsole.log(o.\\u0066oo);')
  assert_eq(out, "99\n")
end)

test("escaped non-keyword as variable name (#596)", function()
  local out = run_js('var \\u0066 = 7;\nconsole.log(f);')
  assert_eq(out, "7\n")
end)
