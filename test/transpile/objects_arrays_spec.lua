local H = require("test.helpers.transpile")
local transpile_ok, emit_ok, expr_code, run_js = H.transpile_ok, H.emit_ok, H.expr_code, H.run_js

describe("Unit tests — objects and arrays", function()
  it("empty object", function()
    local code = expr_code("({});")
    assert.are.equal("_ljs_object({})", code)
  end)

  it("object with identifier keys", function()
    local code = expr_code("({a: 1, b: 2});")
    assert.are.equal('_ljs_object_ordered({"a", "b"}, {a = 1, b = 2})', code)
  end)

  it("object with string keys", function()
    local code = expr_code('({"key": 1});')
    assert.are.equal('_ljs_object_ordered({"key"}, {["key"] = 1})', code)
  end)

  it("empty array", function()
    local code = expr_code("[]")
    assert.are.equal("_ljs_arr_lit()", code)
  end)

  it("array with elements", function()
    local code = expr_code("[1, 2, 3]")
    assert.are.equal("_ljs_arr_lit(1, 2, 3)", code)
  end)

  it("dot access", function()
    local code = expr_code("obj.prop")
    assert.are.equal("local _ = _ljs_to_object(obj).prop", code)
  end)

  it("computed string key no offset", function()
    local code = expr_code('obj["key"]')
    assert.are.equal('local _ = _ljs_to_object(obj)["key"]', code)
  end)

  it("computed expression key uses _ljs_index", function()
    local code = expr_code("arr[i]")
    assert(code:find("_ljs_index(i)", 1, true) ~= nil, "expected _ljs_index call")
    assert(code:find("_ljs_to_object(_ljs_d", 1, true) ~= nil, "expected deferred ToObject")
  end)
end)

describe("Runtime fix: string variable keys must not get +1 (#292)", function()
  it("string variable as computed key works (#292)", function()
    local output = run_js([[
    let k = "a";
    let o = {a: 1};
    console.log(o[k]);
  ]])
    assert.are.equal("1", output:match("%S+"))
  end)

  it("numeric string variable as computed key works (#292)", function()
    local output = run_js([[
    let k = "0";
    let arr = [42, 99];
    console.log(arr[k]);
  ]])
    assert.are.equal("42", output:match("%S+"))
  end)

  it("number variable as array index works (#292)", function()
    local output = run_js([[
    let i = 0;
    let arr = [10, 20];
    console.log(arr[i]);
  ]])
    assert.are.equal("10", output:match("%S+"))
  end)
end)

describe("Unit tests — console.log", function()
  it("console.log emits _ljs_console_log", function()
    local code = emit_ok("console.log(x);")
    assert.are.equal("_ljs_console_log(x)\n", code)
  end)

  it("console.log with multiple args emits _ljs_console_log", function()
    local code = emit_ok('console.log("a", "b");')
    assert.are.equal('_ljs_console_log("a", "b")\n', code)
  end)
end)

describe("Method shorthand transpile", function()
  it("method shorthand transpiles to function value", function()
    local code = transpile_ok("let o = { foo() { return 1; } };")
    assert(code:find("foo = _ljs_fn(function", 1, true), "expected foo = _ljs_fn(function")
    assert(code:find(', "foo",'), "expected name arg 'foo' in _ljs_fn call (#346)")
    assert(code:find("return 1"), "expected return 1")
  end)

  it("method shorthand .name is correct at runtime (#346)", function()
    local output = run_js([[
    let o = { greet() { return "hi"; } };
    console.log(o.greet.name);
  ]])
    assert.are.equal("greet", output:match("%S+"))
  end)

  it("method shorthand with params transpiles correctly", function()
    local code = transpile_ok("let o = { add(a, b) { return a + b; } };")
    assert(
      code:find("add = _ljs_fn(function(_ljs_this, a, b)", 1, true),
      "expected add = _ljs_fn(function(_ljs_this, a, b)"
    )
  end)

  it("shorthand property transpiles to key = key", function()
    local code = expr_code("({x});")
    assert.are.equal('_ljs_object_ordered({"x"}, {x = x})', code)
  end)

  it("multiple shorthand properties", function()
    local code = expr_code("({x, y});")
    assert.are.equal('_ljs_object_ordered({"x", "y"}, {x = x, y = y})', code)
  end)

  it("mixed regular, shorthand, and method", function()
    local code = transpile_ok("let o = { a: 1, b, c() { return 3; } };")
    assert(code:find("a = 1"), "expected a = 1")
    assert(code:find("b = b"), "expected b = b")
    assert(code:find("c = _ljs_fn(function", 1, true), "expected c = _ljs_fn(function")
  end)
end)

describe("Integration — run_js for method shorthand", function()
  it("method shorthand is callable", function()
    local output = run_js("let o = { double(x) { return x * 2; } }; console.log(o.double(5));")
    assert.are.equal("10", output:gsub("%s+", ""))
  end)

  it("method shorthand with no params", function()
    local output = run_js("let o = { answer() { return 42; } }; console.log(o.answer());")
    assert.are.equal("42", output:gsub("%s+", ""))
  end)

  it("shorthand property uses variable value", function()
    local output = run_js("let x = 99; let o = { x }; console.log(o.x);")
    assert.are.equal("99", output:gsub("%s+", ""))
  end)

  it("sparse array with hole emits nil (#191)", function()
    local code = expr_code("[1,,3]")
    assert.are.equal("_ljs_arr_lit(1, nil, 3)", code)
  end)

  it("leading hole in array (#191)", function()
    local code = expr_code("[,1,2]")
    assert.are.equal("_ljs_arr_lit(nil, 1, 2)", code)
  end)

  it("multiple consecutive holes in array (#191)", function()
    local code = expr_code("[1,,,4]")
    assert.are.equal("_ljs_arr_lit(1, nil, nil, 4)", code)
  end)

  it("trailing comma does not add slot (#191)", function()
    local code = expr_code("[1,2,]")
    assert.are.equal("_ljs_arr_lit(1, 2)", code)
  end)

  it("method shorthand mixed with shorthand property", function()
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
    assert.are.equal("worldhelloworld", cleaned)
  end)
end)

describe("$ identifier in object literals", function()
  it("object literal with $ key produces bracket notation", function()
    local code = expr_code("({$x: 1});")
    assert(code:find('%["$x"%]'), "expected bracket key for $x")
  end)

  it("object literal with $ key — runtime value", function()
    local out = run_js("let o = {$x: 42};\nconsole.log(o.$x);")
    assert.are.equal("42\n", out)
  end)

  it("object shorthand with $ produces valid Lua", function()
    local code = expr_code("let $x = 1; ({$x});")
    assert(code:find("_0024_x"), "expected mangled $x")
  end)

  it("object shorthand with $ — runtime value", function()
    local out = run_js("let $x = 42; let o = {$x};\nconsole.log(o.$x);")
    assert.are.equal("42\n", out)
  end)

  it("boolean key 'true' in object literal (#593)", function()
    local out = run_js('let o = {true: 1};\nconsole.log(o["true"]);')
    assert.are.equal("1\n", out)
  end)

  it("boolean key 'false' in object literal (#593)", function()
    local out = run_js('let o = {false: 0};\nconsole.log(o["false"]);')
    assert.are.equal("0\n", out)
  end)

  it("both boolean keys in object literal (#593)", function()
    local out = run_js('let o = {true: 1, false: 0};\nconsole.log(o["true"], o["false"]);')
    assert(out:find("1") and out:find("0"), "expected both 1 and 0 in output, got: " .. out)
  end)

  it("dot access with boolean key (#593)", function()
    local out = run_js("let o = {true: 1};\nconsole.log(o.true);")
    assert.are.equal("1\n", out)
  end)
end)

describe("UNICODE ESCAPE SEQUENCES IN IDENTIFIERS (#596)", function()
  it("escaped reserved word 'in' as property key (#596)", function()
    local out = run_js('let o = { \\u0069n: 42 };\nconsole.log(o["in"]);')
    assert.are.equal("42\n", out)
  end)

  it("dot access with escaped property name (#596)", function()
    local out = run_js("let o = { foo: 99 };\nconsole.log(o.\\u0066oo);")
    assert.are.equal("99\n", out)
  end)

  it("escaped non-keyword as variable name (#596)", function()
    local out = run_js("var \\u0066 = 7;\nconsole.log(f);")
    assert.are.equal("7\n", out)
  end)
end)

describe("Numeric literal property keys (#913)", function()
  it("object with numeric key — transpiles to bracket key", function()
    local code = expr_code('({1: "one", 0: "zero"});')
    assert.are.equal('_ljs_object_ordered({"1", "0"}, {[2] = "one", [1] = "zero"})', code)
  end)

  it("destructuring with numeric key — transpiles and extracts by string key", function()
    local code = transpile_ok('let {0: v} = ["a", "b"];')
    assert(code:find('local _ljs_d', 1, true), "expected temp var")
  end)

  it("destructuring with numeric key and default — transpiles", function()
    local code = transpile_ok('let {0: v = "default"} = {};')
    assert(code:find('local _ljs_d', 1, true), "expected temp var")
  end)

  it("numeric key property access — runtime", function()
    local output = run_js('var o = {1: "one"}; console.log(o[1]);')
    assert.are.equal("one", output:match("%S+"))
  end)

  it("destructuring with numeric key — runtime", function()
    local output = run_js('var {0: v} = ["a", "b"]; console.log(v);')
    assert.are.equal("a", output:match("%S+"))
  end)

  it("numeric key method shorthand — runtime", function()
    local output = run_js('var o = {1() { return "x"; }}; console.log(o[1]());')
    assert.are.equal("x", output:match("%S+"))
  end)

  it("string literal computed access on numeric-keyed object", function()
    local output = run_js('var o = {1: "one"}; console.log(o["1"]);')
    assert.are.equal("one", output:match("%S+"))
  end)

  it("string literal numeric key in operator", function()
    local output = run_js('console.log("1" in {1: "one"});')
    assert.are.equal("true", output:match("%S+"))
  end)

  it("for..in on object with numeric key", function()
    local output = run_js('var keys = []; for (var k in {1: "one"}) { keys.push(k); } console.log(keys.join(","));')
    assert.are.equal("1", output:match("%S+"))
  end)

  it("Object.keys with numeric keys", function()
    local output = run_js('console.log(Object.keys({0: "zero", 1: "one"}).join(","));')
    assert.are.equal("0,1", output:match("%S+"))
  end)

  it("string literal numeric key overwrite", function()
    local output = run_js('var o = {1: "one"}; o["1"] = "new"; console.log(o[1]);')
    assert.are.equal("new", output:match("%S+"))
  end)
end)
