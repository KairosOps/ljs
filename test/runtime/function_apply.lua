local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

it("apply: null args calls with no arguments", function()
  assert.are.equal(0, eval_js([[(function() { return arguments.length; }).apply(null, null)]]))
end)

it("apply: undefined args calls with no arguments", function()
  assert.are.equal(0, eval_js([[(function() { return arguments.length; }).apply(null, undefined)]]))
end)

it("apply: null args — param is undefined", function()
  assert.are.equal(true, exec_js([[return (function(a) { return a; }).apply(null, null) === undefined;]]))
end)

it("apply: null args with Math.max returns -Infinity", function()
  local result = eval_js([[Math.max.apply(null, null)]])
  assert.are.equal(-math.huge, result)
end)

it("apply: normal array args still works", function()
  assert.are.equal(3, eval_js([[(function(a, b) { return a + b; }).apply(null, [1, 2])]]))
end)

it("apply: omitted args calls with no arguments", function()
  assert.are.equal(0, eval_js([[(function() { return arguments.length; }).apply(null)]]))
end)

it("call: null thisArg replaced with global object (OrdinaryCallBindThis)", function()
  assert.are.equal(false, exec_js([[return (function() { return this === null; }).call(null)]]))
end)

it("call: undefined thisArg replaced with global object", function()
  assert.are.equal(false, exec_js([[return (function() { return this === undefined; }).call(undefined)]]))
end)

it("apply: null thisArg replaced with global object", function()
  assert.are.equal(false, exec_js([[return (function() { return this === null; }).apply(null)]]))
end)

it("apply: undefined thisArg replaced with global object", function()
  assert.are.equal(false, exec_js([[return (function() { return this === undefined; }).apply(undefined)]]))
end)

it("call: number thisArg boxed to Number object", function()
  assert.are.equal("object", exec_js([[return typeof (function() { return this; }).call(42)]]))
end)

it("call: string thisArg boxed to String object", function()
  assert.are.equal("object", exec_js([[return typeof (function() { return this; }).call("hello")]]))
end)

it("call: boolean thisArg boxed to Boolean object", function()
  assert.are.equal("object", exec_js([[return typeof (function() { return this; }).call(true)]]))
end)

it("call: same global object identity across calls", function()
  assert.are.equal(true, exec_js(
    [[return (function() { return this; }).call(null) === (function() { return this; }).call(null)]]
  ))
end)
