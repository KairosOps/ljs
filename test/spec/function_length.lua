local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local run_js = H.run_js
local eval_js = R.eval_js
local exec_js = R.exec_js

test("function expression: zero params has .length 0", function()
  assert_eq(eval_js([[(function() {}).length]]), 0)
end)

test("function expression: one param has .length 1", function()
  assert_eq(eval_js([[(function(a) {}).length]]), 1)
end)

test("function expression: three params has .length 3", function()
  assert_eq(eval_js([[(function(a, b, c) {}).length]]), 3)
end)

test("Function.prototype.length is 0", function()
  assert_eq(eval_js([[Function.prototype.length]]), 0)
end)

test("function declaration has .length", function()
  local out = run_js([[
    function foo(x, y) {}
    console.log(foo.length);
  ]])
  assert_eq(out, "2\n")
end)

test("default parameters: only params before first default count", function()
  assert_eq(eval_js([[(function(a, b = 1) {}).length]]), 1)
end)

test("rest parameter does not count toward .length", function()
  assert_eq(eval_js([[(function(...args) {}).length]]), 0)
end)

test("arrow function: zero params has .length 0", function()
  assert_eq(eval_js([[(() => {}).length]]), 0)
end)

test("arrow function: two params has .length 2", function()
  assert_eq(eval_js([[( (a, b) => {} ).length]]), 2)
end)

test("bind: bound function .length is max(target.length - boundArgs, 0)", function()
  assert_eq(eval_js([[(function(a, b, c) {}).bind(null, 1).length]]), 2)
end)

test("Function.prototype.length is non-writable", function()
  exec_js([[Function.prototype.length = 99;]])
  assert_eq(eval_js([[Function.prototype.length]]), 0)
end)

test("function .length is non-writable", function()
  assert_eq(
    eval_js([[(function() { var f = function(a, b) {}; f.length = 99; return f.length; })()]]),
    2
  )
end)
