local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local exec_js = R.exec_js

it("Object.prototype.toString on plain object", function()
  assert.are.equal("[object Object]", exec_js("return ({}).toString();"))
end)

it("Object.prototype.toString on object with properties", function()
  assert.are.equal("[object Object]", exec_js("return ({a: 1}).toString();"))
end)

it("Object.prototype.toString via call on array", function()
  assert.are.equal("[object Array]", exec_js("return Object.prototype.toString.call([1]);"))
end)

it("Object.prototype.toString via call on empty array", function()
  assert.are.equal("[object Array]", exec_js("return Object.prototype.toString.call([]);"))
end)

it("Object.prototype.toString via call on function", function()
  assert.are.equal("[object Function]", exec_js("return Object.prototype.toString.call(function() {});"))
end)

it("Object.prototype.toString via call on arrow function", function()
  assert.are.equal("[object Function]", exec_js("return Object.prototype.toString.call(() => {});"))
end)

it("Object.prototype.toString via call on error", function()
  assert.are.equal("[object Error]", exec_js("return Object.prototype.toString.call(new Error());"))
end)

it("Object.prototype.toString via call on TypeError", function()
  assert.are.equal("[object Error]", exec_js("return Object.prototype.toString.call(new TypeError());"))
end)

it("Object.prototype.toString via call on number", function()
  assert.are.equal("[object Number]", exec_js("return Object.prototype.toString.call(42);"))
end)

it("Object.prototype.toString via call on string", function()
  assert.are.equal("[object String]", exec_js("return Object.prototype.toString.call('hi');"))
end)

it("Object.prototype.toString via call on boolean", function()
  assert.are.equal("[object Boolean]", exec_js("return Object.prototype.toString.call(true);"))
end)

it("Object.prototype.toString via call on null", function()
  assert.are.equal("[object Null]", exec_js("return Object.prototype.toString.call(null);"))
end)

it("Object.prototype.toString via call on undefined", function()
  assert.are.equal("[object Undefined]", exec_js("return Object.prototype.toString.call(undefined);"))
end)

it("Array.prototype.toString fallback to Object.prototype.toString when join is null", function()
  assert.are.equal("[object Array]", exec_js("let arr = [1, 2, 3]; arr.join = null; return arr.toString();"))
end)

it("Array.prototype.toString fallback when join is a number", function()
  assert.are.equal("[object Array]", exec_js("let arr = [1, 2, 3]; arr.join = 42; return arr.toString();"))
end)

it("Array.prototype.toString fallback when join is a string", function()
  assert.are.equal("[object Array]", exec_js("let arr = [1, 2, 3]; arr.join = 'hello'; return arr.toString();"))
end)

it("Object() constructor boxes string primitive", function()
  assert.are.equal("object", exec_js("return typeof Object('hello');"))
end)

it("Object() constructor boxes number primitive", function()
  assert.are.equal("object", exec_js("return typeof Object(42);"))
end)

it("Object() constructor boxes boolean primitive", function()
  assert.are.equal("object", exec_js("return typeof Object(true);"))
end)

it("Object() with no args returns plain object", function()
  assert.are.equal("object", exec_js("return typeof Object();"))
end)

it("Object.prototype.toString.call(Object('hello')) returns [object String]", function()
  assert.are.equal("[object String]", exec_js("return Object.prototype.toString.call(Object('hello'));"))
end)

it("Object.prototype.toString.call(Object(42)) returns [object Number]", function()
  assert.are.equal("[object Number]", exec_js("return Object.prototype.toString.call(Object(42));"))
end)

it("Object.prototype.toString.call(Object(true)) returns [object Boolean]", function()
  assert.are.equal("[object Boolean]", exec_js("return Object.prototype.toString.call(Object(true));"))
end)
