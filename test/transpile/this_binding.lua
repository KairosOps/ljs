local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, expr_code, run_js = H.transpile_ok, H.expr_code, H.run_js

-- ============================================================================
-- Unit tests — this binding
-- ============================================================================

it("this in method body emits _ljs_arrow_this", function()
  local code = expr_code("this")
  assert.are.equal("local _ = _ljs_arrow_this", code)
end)

it("method call routes through _ljs_call_member", function()
  local code = expr_code("obj.m(a)")
  assert.are.equal('_ljs_call_member(obj, "m", a)', code)
end)

it("direct call routes through _ljs_call", function()
  local code = expr_code("f(a)")
  assert.are.equal("_ljs_call(f, a)", code)
end)

it("computed member call routes through _ljs_call_member", function()
  local code = expr_code("obj[k](a)")
  assert.are.equal("_ljs_call_member(obj, _ljs_index(k), a)", code)
end)

it("method shorthand gets _ljs_this param", function()
  local code = transpile_ok("let o = { m(x) { return x; } };")
  assert(code:find("function%(_ljs_this, x%)"), "expected _ljs_this in method params")
end)

it("function expression in object gets _ljs_this param", function()
  local code = transpile_ok("let o = { fn: function(x) { return x; } };")
  assert(code:find("function%(_ljs_this, x%)"), "expected _ljs_this in function params")
end)

it("arrow function gets _ljs_this param", function()
  local code = transpile_ok("let f = (x) => { return x; };")
  assert(code:find("_ljs_this, x"), "expected _ljs_this in arrow function params")
end)

it("function declaration gets _ljs_this param", function()
  local code = transpile_ok("function f(x) { return x; }")
  assert(code:find("function%(_ljs_this, x%)"), "expected _ljs_this in function declaration")
end)

it("_ljs_call helper emitted when call exists", function()
  local code = transpile_ok("f();")
  assert(code:find("local function _ljs_call"), "expected _ljs_call helper")
end)

it("_ljs_call_member helper emitted when member call exists", function()
  local code = transpile_ok("obj.m();")
  assert(code:find("local function _ljs_call_member"), "expected _ljs_call_member helper")
end)

it("_ljs_object helper emitted when object literal exists", function()
  local code = transpile_ok("let o = {a: 1};")
  assert(code:find("local function _ljs_object"), "expected _ljs_object helper")
end)

-- ============================================================================
-- Integration tests — this binding behavior
-- ============================================================================

it("method call binds this to object", function()
  local output = run_js([[
    let obj = {
      name: "hello",
      greet() { return this.name; }
    };
    console.log(obj.greet());
  ]])
  assert.are.equal("hello", output:gsub("%s+", ""))
end)

it("this in method with params", function()
  local output = run_js([[
    let obj = {
      x: 10,
      add(y) { return this.x + y; }
    };
    console.log(obj.add(5));
  ]])
  assert.are.equal("15", output:gsub("%s+", ""))
end)

it("direct call this is global object (sloppy mode)", function()
  local output = run_js([[
    function getThis() { return this; }
    let t = getThis();
    console.log(t === undefined);
  ]])
  assert.are.equal("false", output:gsub("%s+", ""))
end)

it("arrow function captures lexical this", function()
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
  assert.are.equal("captured", output:gsub("%s+", ""))
end)

it("chained method calls bind this correctly", function()
  local output = run_js([[
    let obj = {
      x: 5,
      double() { return this.x * 2; }
    };
    console.log(obj.double());
  ]])
  assert.are.equal("10", output:gsub("%s+", ""))
end)

it("dynamic method addition works", function()
  local output = run_js([[
    let obj = { x: 42 };
    obj.getX = function() { return this.x; };
    console.log(obj.getX());
  ]])
  assert.are.equal("42", output:gsub("%s+", ""))
end)

it("typeof this in method returns object", function()
  local output = run_js([[
    let obj = {
      check() { return typeof this; }
    };
    console.log(obj.check());
  ]])
  assert.are.equal("object", output:gsub("%s+", ""))
end)

it("typeof this at global scope returns object", function()
  local output = run_js([[
    console.log(typeof this);
  ]])
  assert.are.equal("object", output:gsub("%s+", ""))
end)

it("this in nested object method binds to inner object", function()
  local output = run_js([[
    let obj = {
      inner: {
        val: 99,
        get() { return this.val; }
      }
    };
    console.log(obj.inner.get());
  ]])
  assert.are.equal("99", output:gsub("%s+", ""))
end)

-- ============================================================================
-- Optimization: skip _ljs_arrow_this when this is unused
-- ============================================================================

it("function without this does not emit _ljs_arrow_this", function()
  local code = transpile_ok("function f(x) { return x; }")
  assert(not code:find("_ljs_arrow_this = _ljs_bind_this"), "expected no _ljs_arrow_this binding")
end)

it("function with this emits _ljs_arrow_this", function()
  local code = transpile_ok("function f(x) { this.x = x; }")
  assert(code:find("_ljs_arrow_this = _ljs_bind_this"), "expected _ljs_arrow_this binding")
end)

it("arrow function without this does not emit _ljs_arrow_this", function()
  local code = transpile_ok("let f = (x) => x;")
  assert(not code:find("local _ljs_arrow_this = _ljs_arrow_this"), "expected no _ljs_arrow_this")
end)

it("arrow function with this emits _ljs_arrow_this", function()
  local code = transpile_ok("let f = () => this.x;")
  assert(code:find("local _ljs_arrow_this = _ljs_arrow_this"), "expected _ljs_arrow_this")
end)

it("nested arrow inherits this: outer has binding, inner has closure", function()
  local code = transpile_ok("function f() { return () => this.x; }")
  assert(code:find("_ljs_arrow_this = _ljs_bind_this"), "outer should bind this")
  assert(code:find("local _ljs_arrow_this = _ljs_arrow_this"), "inner should capture")
end)

it("nested regular function does not propagate this to outer", function()
  local code = transpile_ok("function f() { function g() { this.y = 1; } return g; }")
  local _, n_bind = code:gsub("_ljs_arrow_this = _ljs_bind_this", "")
  assert.are.equal(1, n_bind)
end)

it("super in constructor still emits _ljs_arrow_this", function()
  local code = transpile_ok("class Foo extends Bar { constructor() { super() } }")
  assert(code:find("_ljs_arrow_this = _ljs_this"), "constructor with super needs this")
end)

it("function with this in default param emits _ljs_arrow_this", function()
  local code = transpile_ok("function f(x) { return x; }")
  assert(not code:find("_ljs_arrow_this = _ljs_bind_this"), "expected no binding without this")
  local code2 = transpile_ok("function f(x = this.y) { return x; }")
  assert(code2:find("_ljs_arrow_this = _ljs_bind_this"), "expected binding with this in default")
end)

it("arrow with this in default param emits _ljs_arrow_this", function()
  local code = transpile_ok("let f = (x = this.y) => x;")
  assert(
    code:find("local _ljs_arrow_this = _ljs_arrow_this"),
    "expected binding with this in default"
  )
end)

it("destructuring default with this emits _ljs_arrow_this", function()
  local code = transpile_ok("function f({ x = this.y }) { return x; }")
  assert(
    code:find("_ljs_arrow_this = _ljs_bind_this"),
    "expected binding with this in destructuring default"
  )
end)
