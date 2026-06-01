local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

test("bind: basic this binding", function()
  assert_eq(
    exec_js([[var obj = {x: 1}; function f() { return this.x; }; return f.bind(obj)();]]),
    1
  )
end)

test("bind: bound args prepended", function()
  assert_eq(eval_js([[(function(a, b) { return a + b; }).bind(null, 1)(2)]]), 3)
end)

test("bind: multiple bound args", function()
  assert_eq(eval_js([[(function(a, b, c) { return a + b + c; }).bind(null, 1, 2)(3)]]), 6)
end)

test("bind: new ignores bound thisArg", function()
  assert_eq(
    exec_js([[function F() { this.x = 42; }; var B = F.bind({x: 99}); return (new B()).x;]]),
    42
  )
end)

test("bind: bound function name", function()
  assert_eq(eval_js([[(function foo() {}).bind(null).name]]), "bound foo")
end)

-- TODO(#511): function .length (arity) not yet implemented
-- test("bind: bound function length", function()
--   assert_eq(eval_js([[(function(a, b, c) {}).bind(null, 1).length]]), 2)
-- end)

test("bind: on non-function throws TypeError", function()
  local ok, err = pcall(eval_js, "[].bind(null)")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

test("bind: new with bound args prepended to construct args", function()
  assert_eq(
    exec_js(
      [[function G(a, b) { this.sum = a + b; }; var BG = G.bind(null, 10); return (new BG(20)).sum;]]
    ),
    30
  )
end)

test("bind: bound function has no prototype", function()
  assert_eq(exec_js([[return (function() {}).bind(null).prototype === undefined;]]), true)
end)
