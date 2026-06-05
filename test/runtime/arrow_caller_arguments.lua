local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

test("arrow function .caller throws TypeError", function()
  local ok, err = pcall(eval_js, "(() => 1).caller")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

test("arrow function .arguments throws TypeError", function()
  local ok, err = pcall(eval_js, "(() => 1).arguments")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

test("arrow function setting .caller throws TypeError", function()
  local ok, err = pcall(exec_js, "(() => 1).caller = null")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

test("arrow function setting .arguments throws TypeError", function()
  local ok, err = pcall(exec_js, "(() => 1).arguments = null")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

test("regular function .caller does not throw", function()
  assert_eq(exec_js("function f() {} return typeof f.caller;"), "undefined")
end)

test("regular function .arguments does not throw", function()
  assert_eq(exec_js("function f() {} return typeof f.arguments;"), "undefined")
end)
