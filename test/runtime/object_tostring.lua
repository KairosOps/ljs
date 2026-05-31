local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local exec_js = R.exec_js

test("Object.prototype.toString on plain object", function()
  assert_eq(exec_js("return ({}).toString();"), "[object Object]")
end)

test("Object.prototype.toString on object with properties", function()
  assert_eq(exec_js("return ({a: 1}).toString();"), "[object Object]")
end)

test("Object.prototype.toString via call on array", function()
  assert_eq(exec_js("return Object.prototype.toString.call([1]);"), "[object Array]")
end)

test("Object.prototype.toString via call on empty array", function()
  assert_eq(exec_js("return Object.prototype.toString.call([]);"), "[object Array]")
end)

test("Object.prototype.toString via call on function", function()
  assert_eq(exec_js("return Object.prototype.toString.call(function() {});"), "[object Function]")
end)

test("Object.prototype.toString via call on arrow function", function()
  assert_eq(exec_js("return Object.prototype.toString.call(() => {});"), "[object Function]")
end)

test("Object.prototype.toString via call on error", function()
  assert_eq(exec_js("return Object.prototype.toString.call(new Error());"), "[object Error]")
end)

test("Object.prototype.toString via call on TypeError", function()
  assert_eq(exec_js("return Object.prototype.toString.call(new TypeError());"), "[object Error]")
end)

test("Object.prototype.toString via call on number", function()
  assert_eq(exec_js("return Object.prototype.toString.call(42);"), "[object Number]")
end)

test("Object.prototype.toString via call on string", function()
  assert_eq(exec_js("return Object.prototype.toString.call('hi');"), "[object String]")
end)

test("Object.prototype.toString via call on boolean", function()
  assert_eq(exec_js("return Object.prototype.toString.call(true);"), "[object Boolean]")
end)

test("Object.prototype.toString via call on null", function()
  assert_eq(exec_js("return Object.prototype.toString.call(null);"), "[object Null]")
end)

test("Object.prototype.toString via call on undefined", function()
  assert_eq(exec_js("return Object.prototype.toString.call(undefined);"), "[object Undefined]")
end)

test("Array.prototype.toString fallback to Object.prototype.toString when join is null", function()
  assert_eq(
    exec_js("let arr = [1, 2, 3]; arr.join = null; return arr.toString();"),
    "[object Array]"
  )
end)

test("Array.prototype.toString fallback when join is a number", function()
  assert_eq(exec_js("let arr = [1, 2, 3]; arr.join = 42; return arr.toString();"), "[object Array]")
end)

test("Array.prototype.toString fallback when join is a string", function()
  assert_eq(
    exec_js("let arr = [1, 2, 3]; arr.join = 'hello'; return arr.toString();"),
    "[object Array]"
  )
end)

test("Object() constructor boxes string primitive", function()
  assert_eq(exec_js("return typeof Object('hello');"), "object")
end)

test("Object() constructor boxes number primitive", function()
  assert_eq(exec_js("return typeof Object(42);"), "object")
end)

test("Object() constructor boxes boolean primitive", function()
  assert_eq(exec_js("return typeof Object(true);"), "object")
end)

test("Object() with no args returns plain object", function()
  assert_eq(exec_js("return typeof Object();"), "object")
end)

test("Object.prototype.toString.call(Object('hello')) returns [object String]", function()
  assert_eq(exec_js("return Object.prototype.toString.call(Object('hello'));"), "[object String]")
end)

test("Object.prototype.toString.call(Object(42)) returns [object Number]", function()
  assert_eq(exec_js("return Object.prototype.toString.call(Object(42));"), "[object Number]")
end)

test("Object.prototype.toString.call(Object(true)) returns [object Boolean]", function()
  assert_eq(exec_js("return Object.prototype.toString.call(Object(true));"), "[object Boolean]")
end)
