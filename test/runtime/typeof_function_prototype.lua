local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

it("typeof Function.prototype returns 'function'", function()
  assert_eq(eval_js([[typeof Function.prototype]]), "function")
end)

it("typeof function expression returns 'function'", function()
  assert_eq(eval_js([[typeof (function(){})]]), "function")
end)

it("typeof Object.prototype returns 'object'", function()
  assert_eq(eval_js([[typeof Object.prototype]]), "object")
end)

it("Function.prototype() returns undefined", function()
  assert_eq(exec_js([[return Function.prototype() === undefined;]]), true)
end)
