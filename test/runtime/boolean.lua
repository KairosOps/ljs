local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local exec_js = R.exec_js

test("Boolean.prototype.valueOf: returns primitive value for primitive boolean", function()
  assert_eq(exec_js("return true.valueOf();"), true)
  assert_eq(exec_js("return false.valueOf();"), false)
end)

test("Boolean.prototype.valueOf: returns primitive value for Boolean object", function()
  assert_eq(exec_js("return new Boolean(true).valueOf();"), true)
  assert_eq(exec_js("return new Boolean(false).valueOf();"), false)
end)

test("Boolean.prototype.valueOf: TypeError for non-boolean this", function()
  local _, err = pcall(exec_js, "return Boolean.prototype.valueOf.call({});")
  assert_eq(err.name, "TypeError")
  local _, err2 = pcall(exec_js, "return Boolean.prototype.valueOf.call(new Number(1));")
  assert_eq(err2.name, "TypeError")
  local _, err3 = pcall(exec_js, "return Boolean.prototype.valueOf.call('abc');")
  assert_eq(err3.name, "TypeError")
end)

test("Boolean.prototype.toString: returns string for primitive boolean", function()
  assert_eq(exec_js("return true.toString();"), "true")
  assert_eq(exec_js("return false.toString();"), "false")
end)

test("Boolean.prototype.toString: returns string for Boolean object", function()
  assert_eq(exec_js("return new Boolean(true).toString();"), "true")
  assert_eq(exec_js("return new Boolean(false).toString();"), "false")
end)

test("Boolean.prototype.toString: TypeError for non-boolean this", function()
  local _, err = pcall(exec_js, "return Boolean.prototype.toString.call({});")
  assert_eq(err.name, "TypeError")
  local _, err2 = pcall(exec_js, "return Boolean.prototype.toString.call(new Number(1));")
  assert_eq(err2.name, "TypeError")
  local _, err3 = pcall(exec_js, "return Boolean.prototype.toString.call('abc');")
  assert_eq(err3.name, "TypeError")
end)

test("Boolean subclassing", function()
  assert_eq(exec_js([[
    class MyBoolean extends Boolean {}
    const b = new MyBoolean(true);
    return b.valueOf() === true && b instanceof MyBoolean && b instanceof Boolean;
  ]]), true)
end)
