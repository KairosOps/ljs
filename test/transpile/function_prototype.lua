local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local run_js = H.run_js

-- ============================================================================
-- Unit tests — Function.prototype
-- ============================================================================

it("_ljs_function_prototype declared before helpers", function()
  local code = H.transpile_ok("let x = 1;")
  local fn_proto_pos = code:find("local _ljs_function_prototype", 1, true)
  local fn_pos = code:find("local function _ljs_fn", 1, true)
  assert(fn_proto_pos, "expected _ljs_function_prototype declaration")
  assert(fn_pos, "expected _ljs_fn definition")
  assert(fn_proto_pos < fn_pos, "_ljs_function_prototype must come before _ljs_fn")
end)

it("Function.prototype.call emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("_ljs_function_prototype.call", 1, true), "expected call method")
end)

it("Function.prototype.apply emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("_ljs_function_prototype.apply", 1, true), "expected apply method")
end)

it("Function.prototype is _ljs_function_prototype", function()
  local code = H.transpile_ok("let x = 1;")
  assert(
    code:find("Function.prototype = _ljs_function_prototype", 1, true),
    "expected Function.prototype assignment"
  )
end)

-- ============================================================================
-- Integration tests — Function.prototype.call/apply
-- ============================================================================

it("Function.prototype.call invokes with custom this", function()
  local out = run_js([[
    function greet() { return "Hello, " + this.name; }
    let obj = { name: "World" };
    console.log(greet.call(obj));
  ]])
  assert.are.equal("Hello, World\n", out)
end)

it("Function.prototype.call passes arguments", function()
  local out = run_js([[
    function add(a, b) { return a + b; }
    console.log(add.call(null, 3, 4));
  ]])
  assert.are.equal("7\n", out)
end)

it("Function.prototype.apply invokes with args array", function()
  local out = run_js([[
    function sum(a, b, c) { return a + b + c; }
    let args = [1, 2, 3];
    console.log(sum.apply(null, args));
  ]])
  assert.are.equal("6\n", out)
end)

it("Function.prototype.apply with no args", function()
  local out = run_js([[
    function greet() { return "hi"; }
    console.log(greet.apply(null));
  ]])
  assert.are.equal("hi\n", out)
end)

it("method shorthand has call method via _ljs_fn", function()
  local out = run_js([[
    let obj = {
      name: "test",
      greet() { return "Hello " + this.name; }
    };
    let fn = obj.greet;
    let other = { name: "other" };
    console.log(fn.call(other));
  ]])
  assert.are.equal("Hello other\n", out)
end)

it("arrow function has call method via _ljs_fn", function()
  local out = run_js([[
    let greet = (x) => "Hello " + x;
    console.log(greet.call(null, "World"));
  ]])
  assert.are.equal("Hello World\n", out)
end)

it("constructor function has call method", function()
  local out = run_js([[
    function Foo(x) { this.x = x; }
    let obj = {};
    Foo.call(obj, 42);
    console.log(obj.x);
  ]])
  assert.are.equal("42\n", out)
end)

it("console.log.call works", function()
  local out = run_js([[
    console.log.call(null, "hello from call");
  ]])
  assert.are.equal("hello from call\n", out)
end)

it("console.log.apply works", function()
  local out = run_js([[
    console.log.apply(null, ["hello", "from", "apply"]);
  ]])
  assert.are.equal("hello from apply\n", out)
end)

it("function inherits Object.prototype.hasOwnProperty", function()
  local out = run_js([[
    function foo() {}
    console.log(foo.hasOwnProperty("prototype"));
  ]])
  assert.are.equal("true\n", out)
end)

it("recursive function declaration works", function()
  local out = run_js([[
    function fact(n) {
      if (n <= 1) return 1;
      return n * fact(n - 1);
    }
    console.log(fact(5));
  ]])
  assert.are.equal("120\n", out)
end)

-- ============================================================================
-- Integration tests — Function.prototype.toString
-- ============================================================================

it("Function.prototype.toString returns native code representation", function()
  local out = run_js([[
    function foo() {}
    console.log(foo.toString());
  ]])
  assert.are.equal("function () { [native code] }\n", out)
end)

it("Function.prototype.toString on anonymous function", function()
  local out = run_js([[
    let f = function() {};
    console.log(f.toString());
  ]])
  assert.are.equal("function () { [native code] }\n", out)
end)

it("Function.prototype.toString on arrow function", function()
  local out = run_js([[
    let f = () => 1;
    console.log(f.toString());
  ]])
  assert.are.equal("function () { [native code] }\n", out)
end)

it("Function.prototype.toString on runtime function", function()
  local out = run_js([[
    console.log(console.log.toString());
  ]])
  assert.are.equal("function () { [native code] }\n", out)
end)

it("Function.prototype.toString on method shorthand", function()
  local out = run_js([[
    let obj = { greet() { return "hi"; } };
    console.log(obj.greet.toString());
  ]])
  assert.are.equal("function () { [native code] }\n", out)
end)

it("Function.prototype.toString.call delegates correctly", function()
  local out = run_js([[
    function foo() {}
    console.log(Function.prototype.toString.call(foo));
  ]])
  assert.are.equal("function () { [native code] }\n", out)
end)

it("function inherits Object.prototype.hasOwnProperty (still works with toString)", function()
  local out = run_js([[
    function foo() {}
    console.log(foo.hasOwnProperty("prototype"));
    console.log(foo.toString());
  ]])
  assert.are.equal("true\nfunction () { [native code] }\n", out)
end)
