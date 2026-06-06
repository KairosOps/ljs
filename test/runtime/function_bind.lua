local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

it("bind: basic this binding", function()
  assert.are.equal(1, exec_js([[var obj = {x: 1}; function f() { return this.x; }; return f.bind(obj)();]]))
end)

it("bind: bound args prepended", function()
  assert.are.equal(3, eval_js([[(function(a, b) { return a + b; }).bind(null, 1)(2)]]))
end)

it("bind: multiple bound args", function()
  assert.are.equal(6, eval_js([[(function(a, b, c) { return a + b + c; }).bind(null, 1, 2)(3)]]))
end)

it("bind: new ignores bound thisArg", function()
  assert.are.equal(42, exec_js([[function F() { this.x = 42; }; var B = F.bind({x: 99}); return (new B()).x;]]))
end)

it("bind: bound function name", function()
  assert.are.equal("bound foo", eval_js([[(function foo() {}).bind(null).name]]))
end)

it("bind: bound function length", function()
  assert.are.equal(2, eval_js([[(function(a, b, c) {}).bind(null, 1).length]]))
end)

it("bind: on non-function throws TypeError", function()
  local ok, err = pcall(eval_js, "[].bind(null)")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("bind: new with bound args prepended to construct args", function()
  assert.are.equal(30, exec_js(
    [[function G(a, b) { this.sum = a + b; }; var BG = G.bind(null, 10); return (new BG(20)).sum;]]
  ))
end)

it("bind: bound function has no prototype", function()
  assert.are.equal(true, exec_js([[return (function() {}).bind(null).prototype === undefined;]]))
end)
