local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

test("apply: null args calls with no arguments", function()
  assert_eq(eval_js([[(function() { return arguments.length; }).apply(null, null)]]), 0)
end)

test("apply: undefined args calls with no arguments", function()
  assert_eq(eval_js([[(function() { return arguments.length; }).apply(null, undefined)]]), 0)
end)

test("apply: null args — param is undefined", function()
  assert_eq(exec_js([[return (function(a) { return a; }).apply(null, null) === undefined;]]), true)
end)

test("apply: null args with Math.max returns -Infinity", function()
  local result = eval_js([[Math.max.apply(null, null)]])
  assert_eq(result, -math.huge)
end)

test("apply: normal array args still works", function()
  assert_eq(eval_js([[(function(a, b) { return a + b; }).apply(null, [1, 2])]]), 3)
end)

test("apply: omitted args calls with no arguments", function()
  assert_eq(eval_js([[(function() { return arguments.length; }).apply(null)]]), 0)
end)

test("call: null thisArg replaced with global object (OrdinaryCallBindThis)", function()
  assert_eq(exec_js([[return (function() { return this === null; }).call(null)]]), false)
end)

test("call: undefined thisArg replaced with global object", function()
  assert_eq(exec_js([[return (function() { return this === undefined; }).call(undefined)]]), false)
end)

test("apply: null thisArg replaced with global object", function()
  assert_eq(exec_js([[return (function() { return this === null; }).apply(null)]]), false)
end)

test("apply: undefined thisArg replaced with global object", function()
  assert_eq(exec_js([[return (function() { return this === undefined; }).apply(undefined)]]), false)
end)

test("call: number thisArg boxed to Number object", function()
  assert_eq(exec_js([[return typeof (function() { return this; }).call(42)]]), "object")
end)

test("call: string thisArg boxed to String object", function()
  assert_eq(exec_js([[return typeof (function() { return this; }).call("hello")]]), "object")
end)

test("call: boolean thisArg boxed to Boolean object", function()
  assert_eq(exec_js([[return typeof (function() { return this; }).call(true)]]), "object")
end)

test("call: same global object identity across calls", function()
  assert_eq(
    exec_js(
      [[return (function() { return this; }).call(null) === (function() { return this; }).call(null)]]
    ),
    true
  )
end)
