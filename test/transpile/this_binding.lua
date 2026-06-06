local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, expr_code, run_js = H.transpile_ok, H.expr_code, H.run_js

-- ============================================================================
-- Unit tests — this binding
-- ============================================================================

test("this in method body emits _ljs_arrow_this", function()
  local code = expr_code("this")
  assert_eq(code, "local _ = _ljs_arrow_this")
end)

test("method call routes through _ljs_call_member", function()
  local code = expr_code("obj.m(a)")
  assert_eq(code, '_ljs_call_member(obj, "m", a)')
end)

test("direct call routes through _ljs_call", function()
  local code = expr_code("f(a)")
  assert_eq(code, "_ljs_call(f, a)")
end)

test("computed member call routes through _ljs_call_member", function()
  local code = expr_code("obj[k](a)")
  assert_eq(code, "_ljs_call_member(obj, _ljs_index(k), a)")
end)

test("method shorthand gets _ljs_this param", function()
  local code = transpile_ok("let o = { m(x) { return x; } };")
  assert(code:find("function%(_ljs_this, x%)"), "expected _ljs_this in method params")
end)

test("function expression in object gets _ljs_this param", function()
  local code = transpile_ok("let o = { fn: function(x) { return x; } };")
  assert(code:find("function%(_ljs_this, x%)"), "expected _ljs_this in function params")
end)

test("arrow function gets _ljs_this param", function()
  local code = transpile_ok("let f = (x) => { return x; };")
  assert(code:find("_ljs_this, x"), "expected _ljs_this in arrow function params")
end)

test("function declaration gets _ljs_this param", function()
  local code = transpile_ok("function f(x) { return x; }")
  assert(code:find("function%(_ljs_this, x%)"), "expected _ljs_this in function declaration")
end)

test("_ljs_call helper emitted when call exists", function()
  local code = transpile_ok("f();")
  assert(code:find("local function _ljs_call"), "expected _ljs_call helper")
end)

test("_ljs_call_member helper emitted when member call exists", function()
  local code = transpile_ok("obj.m();")
  assert(code:find("local function _ljs_call_member"), "expected _ljs_call_member helper")
end)

test("_ljs_object helper emitted when object literal exists", function()
  local code = transpile_ok("let o = {a: 1};")
  assert(code:find("local function _ljs_object"), "expected _ljs_object helper")
end)

-- ============================================================================
-- Integration tests — this binding behavior
-- ============================================================================

test("method call binds this to object", function()
  local output = run_js([[
    let obj = {
      name: "hello",
      greet() { return this.name; }
    };
    console.log(obj.greet());
  ]])
  assert_eq(output:gsub("%s+", ""), "hello")
end)

test("this in method with params", function()
  local output = run_js([[
    let obj = {
      x: 10,
      add(y) { return this.x + y; }
    };
    console.log(obj.add(5));
  ]])
  assert_eq(output:gsub("%s+", ""), "15")
end)

test("direct call this is global object (sloppy mode)", function()
  local output = run_js([[
    function getThis() { return this; }
    let t = getThis();
    console.log(t === undefined);
  ]])
  assert_eq(output:gsub("%s+", ""), "false")
end)

test("arrow function captures lexical this", function()
  local output = run_js([[
    let obj = {
      name: "captured",
      getArrow() {
        let arrow = () => this.name;
        return arrow();
      }
    };
    console.log(obj.getArrow());
  ]])
  assert_eq(output:gsub("%s+", ""), "captured")
end)

test("chained method calls bind this correctly", function()
  local output = run_js([[
    let obj = {
      x: 5,
      double() { return this.x * 2; }
    };
    console.log(obj.double());
  ]])
  assert_eq(output:gsub("%s+", ""), "10")
end)

test("dynamic method addition works", function()
  local output = run_js([[
    let obj = { x: 42 };
    obj.getX = function() { return this.x; };
    console.log(obj.getX());
  ]])
  assert_eq(output:gsub("%s+", ""), "42")
end)

test("typeof this in method returns object", function()
  local output = run_js([[
    let obj = {
      check() { return typeof this; }
    };
    console.log(obj.check());
  ]])
  assert_eq(output:gsub("%s+", ""), "object")
end)

test("typeof this at global scope returns object", function()
  local output = run_js([[
    console.log(typeof this);
  ]])
  assert_eq(output:gsub("%s+", ""), "object")
end)

test("this in nested object method binds to inner object", function()
  local output = run_js([[
    let obj = {
      inner: {
        val: 99,
        get() { return this.val; }
      }
    };
    console.log(obj.inner.get());
  ]])
  assert_eq(output:gsub("%s+", ""), "99")
end)

-- ============================================================================
-- Optimization: skip _ljs_arrow_this when this is unused
-- ============================================================================

test("function without this does not emit _ljs_arrow_this", function()
  local code = transpile_ok("function f(x) { return x; }")
  assert(not code:find("_ljs_arrow_this = _ljs_bind_this"), "expected no _ljs_arrow_this binding")
end)

test("function with this emits _ljs_arrow_this", function()
  local code = transpile_ok("function f(x) { this.x = x; }")
  assert(code:find("_ljs_arrow_this = _ljs_bind_this"), "expected _ljs_arrow_this binding")
end)

test("arrow function without this does not emit _ljs_arrow_this", function()
  local code = transpile_ok("let f = (x) => x;")
  assert(not code:find("local _ljs_arrow_this = _ljs_arrow_this"), "expected no _ljs_arrow_this")
end)

test("arrow function with this emits _ljs_arrow_this", function()
  local code = transpile_ok("let f = () => this.x;")
  assert(code:find("local _ljs_arrow_this = _ljs_arrow_this"), "expected _ljs_arrow_this")
end)

test("nested arrow inherits this: outer has binding, inner has closure", function()
  local code = transpile_ok("function f() { return () => this.x; }")
  assert(code:find("_ljs_arrow_this = _ljs_bind_this"), "outer should bind this")
  assert(code:find("local _ljs_arrow_this = _ljs_arrow_this"), "inner should capture")
end)

test("nested regular function does not propagate this to outer", function()
  local code = transpile_ok("function f() { function g() { this.y = 1; } return g; }")
  local _, n_bind = code:gsub("_ljs_arrow_this = _ljs_bind_this", "")
  assert_eq(n_bind, 1)
end)

test("super in constructor still emits _ljs_arrow_this", function()
  local code = transpile_ok("class Foo extends Bar { constructor() { super() } }")
  assert(code:find("_ljs_arrow_this = _ljs_this"), "constructor with super needs this")
end)

test("function with this in default param emits _ljs_arrow_this", function()
  local code = transpile_ok("function f(x) { return x; }")
  assert(not code:find("_ljs_arrow_this = _ljs_bind_this"), "expected no binding without this")
  local code2 = transpile_ok("function f(x = this.y) { return x; }")
  assert(code2:find("_ljs_arrow_this = _ljs_bind_this"), "expected binding with this in default")
end)

test("arrow with this in default param emits _ljs_arrow_this", function()
  local code = transpile_ok("let f = (x = this.y) => x;")
  assert(
    code:find("local _ljs_arrow_this = _ljs_arrow_this"),
    "expected binding with this in default"
  )
end)

test("destructuring default with this emits _ljs_arrow_this", function()
  local code = transpile_ok("function f({ x = this.y }) { return x; }")
  assert(
    code:find("_ljs_arrow_this = _ljs_bind_this"),
    "expected binding with this in destructuring default"
  )
end)
