local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

it("arrow function .caller throws TypeError", function()
  local ok, err = pcall(eval_js, "(() => 1).caller")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("arrow function .arguments throws TypeError", function()
  local ok, err = pcall(eval_js, "(() => 1).arguments")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("arrow function setting .caller throws TypeError", function()
  local ok, err = pcall(exec_js, "(() => 1).caller = null")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("arrow function setting .arguments throws TypeError", function()
  local ok, err = pcall(exec_js, "(() => 1).arguments = null")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("regular function .caller does not throw", function()
  assert.are.equal("undefined", exec_js("function f() {} return typeof f.caller;"))
end)

it("regular function .arguments does not throw", function()
  assert.are.equal("undefined", exec_js("function f() {} return typeof f.arguments;"))
end)
