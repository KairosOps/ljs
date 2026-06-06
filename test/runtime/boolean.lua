local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local exec_js = R.exec_js

it("Boolean.prototype.valueOf: returns primitive value for primitive boolean", function()
  assert.are.equal(true, exec_js("return true.valueOf();"))
  assert.are.equal(false, exec_js("return false.valueOf();"))
end)

it("Boolean.prototype.valueOf: returns primitive value for Boolean object", function()
  assert.are.equal(true, exec_js("return new Boolean(true).valueOf();"))
  assert.are.equal(false, exec_js("return new Boolean(false).valueOf();"))
end)

it("Boolean.prototype.valueOf: TypeError for non-boolean this", function()
  local _, err = pcall(exec_js, "return Boolean.prototype.valueOf.call({});")
  assert.are.equal("TypeError", err.name)
  local _, err2 = pcall(exec_js, "return Boolean.prototype.valueOf.call(new Number(1));")
  assert.are.equal("TypeError", err2.name)
  local _, err3 = pcall(exec_js, "return Boolean.prototype.valueOf.call('abc');")
  assert.are.equal("TypeError", err3.name)
end)

it("Boolean.prototype.toString: returns string for primitive boolean", function()
  assert.are.equal("true", exec_js("return true.toString();"))
  assert.are.equal("false", exec_js("return false.toString();"))
end)

it("Boolean.prototype.toString: returns string for Boolean object", function()
  assert.are.equal("true", exec_js("return new Boolean(true).toString();"))
  assert.are.equal("false", exec_js("return new Boolean(false).toString();"))
end)

it("Boolean.prototype.toString: TypeError for non-boolean this", function()
  local _, err = pcall(exec_js, "return Boolean.prototype.toString.call({});")
  assert.are.equal("TypeError", err.name)
  local _, err2 = pcall(exec_js, "return Boolean.prototype.toString.call(new Number(1));")
  assert.are.equal("TypeError", err2.name)
  local _, err3 = pcall(exec_js, "return Boolean.prototype.toString.call('abc');")
  assert.are.equal("TypeError", err3.name)
end)

it("Boolean subclassing", function()
  assert.are.equal(true, exec_js([[
  class MyBoolean extends Boolean {}
  const b = new MyBoolean(true);
  return b.valueOf() === true && b instanceof MyBoolean && b instanceof Boolean;
    ]]))
end)
