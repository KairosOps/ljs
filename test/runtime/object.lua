local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq, assert_js = R.test, R.assert_eq, R.assert_js
local eval_js, exec_js, transpile_js = R.eval_js, R.exec_js, R.transpile_js

-- ============================================================================
-- Object.keys
-- ============================================================================

it("Object.keys on plain object", function()
  local arr = exec_js("return Object.keys({a: 1, b: 2});")
  assert_eq(arr.length, 2)
  local found_a, found_b = false, false
  for i = 1, arr.length do
    if arr[i] == "a" then
      found_a = true
    end
    if arr[i] == "b" then
      found_b = true
    end
  end
  assert(found_a, "expected key 'a'")
  assert(found_b, "expected key 'b'")
end)

it("Object.keys returns a JS Array", function()
  assert_eq(exec_js("return Array.isArray(Object.keys({a: 1}));"), true)
end)

it("Object.keys result has Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var k = Object.keys({a: 1, b: 2, c: 3});
    return typeof k.map === "function" && typeof k.join === "function";
  ]]),
    true
  )
end)

it("Object.keys on empty object", function()
  local arr = exec_js("return Object.keys({});")
  assert_eq(arr.length, 0)
end)

it("Object.keys throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.keys(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.keys throws TypeError on undefined", function()
  local ok, err = pcall(exec_js, "return Object.keys(undefined);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.keys on array returns 0-based string indices", function()
  local arr = exec_js("return Object.keys([10, 20, 30]);")
  assert_eq(arr.length, 3)
  assert_eq(arr[1], "0")
  assert_eq(arr[2], "1")
  assert_eq(arr[3], "2")
end)

it("Object.keys on array-like object returns string keys", function()
  local arr = exec_js([[
    var o = {};
    o[0] = "a";
    o.length = 1;
    return Object.keys(o);
  ]])
  assert_eq(arr.length, 2)
  assert_eq(arr[1], "0")
  assert_eq(arr[2], "length")
end)

-- ============================================================================
-- Object.values
-- ============================================================================

it("Object.values on plain object", function()
  local arr = exec_js("return Object.values({a: 1, b: 2});")
  assert_eq(arr.length, 2)
  local found_1, found_2 = false, false
  for i = 1, arr.length do
    if arr[i] == 1 then
      found_1 = true
    end
    if arr[i] == 2 then
      found_2 = true
    end
  end
  assert(found_1, "expected value 1")
  assert(found_2, "expected value 2")
end)

it("Object.values on empty object", function()
  local arr = exec_js("return Object.values({});")
  assert_eq(arr.length, 0)
end)

it("Object.values returns a JS Array", function()
  assert_eq(exec_js("return Array.isArray(Object.values({a: 1}));"), true)
end)

it("Object.values result has Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var v = Object.values({a: 1, b: 2});
    return typeof v.map === "function" && typeof v.join === "function";
  ]]),
    true
  )
end)

it("Object.values throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.values(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.values on array returns elements", function()
  local arr = exec_js("return Object.values([10, 20, 30]);")
  assert_eq(arr.length, 3)
  assert_eq(arr[1], 10)
  assert_eq(arr[2], 20)
  assert_eq(arr[3], 30)
end)

-- ============================================================================
-- Object.entries
-- ============================================================================

it("Object.entries on plain object", function()
  local arr = exec_js("return Object.entries({a: 1, b: 2});")
  assert_eq(arr.length, 2)
  local found_a, found_b = false, false
  for i = 1, arr.length do
    local entry = arr[i]
    assert_eq(entry.length, 2)
    if entry[1] == "a" then
      assert_eq(entry[2], 1)
      found_a = true
    end
    if entry[1] == "b" then
      assert_eq(entry[2], 2)
      found_b = true
    end
  end
  assert(found_a, "expected entry with key 'a'")
  assert(found_b, "expected entry with key 'b'")
end)

it("Object.entries on empty object", function()
  local arr = exec_js("return Object.entries({});")
  assert_eq(arr.length, 0)
end)

it("Object.entries returns a JS Array", function()
  assert_eq(exec_js("return Array.isArray(Object.entries({a: 1}));"), true)
end)

it("Object.entries result has Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var e = Object.entries({a: 1, b: 2});
    return typeof e.map === "function" && typeof e.join === "function";
  ]]),
    true
  )
end)

it("Object.entries sub-arrays are JS Arrays", function()
  assert_eq(
    exec_js([[
    var e = Object.entries({a: 1});
    return Array.isArray(e[0]);
  ]]),
    true
  )
end)

it("Object.entries sub-arrays have Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var e = Object.entries({a: 1});
    return typeof e[0].map === "function";
  ]]),
    true
  )
end)

it("Object.entries throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.entries(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.entries on array returns [index, value] pairs", function()
  local arr = exec_js('return Object.entries(["x", "y"]);')
  assert_eq(arr.length, 2)
  assert_eq(arr[1][1], "0")
  assert_eq(arr[1][2], "x")
  assert_eq(arr[2][1], "1")
  assert_eq(arr[2][2], "y")
end)

-- ============================================================================
-- Object.assign
-- ============================================================================

it("Object.assign copies properties from source to target", function()
  local result = exec_js([[
    var target = {a: 1};
    Object.assign(target, {b: 2, c: 3});
    return target;
  ]])
  assert_eq(result.a, 1)
  assert_eq(result.b, 2)
  assert_eq(result.c, 3)
end)

it("Object.assign returns target", function()
  local result = exec_js([[
    var target = {x: 1};
    var returned = Object.assign(target, {y: 2});
    return returned === target;
  ]])
  assert_eq(result, true)
end)

it("Object.assign with single arg returns target", function()
  local result = exec_js([[
    var obj = {a: 1};
    return Object.assign(obj) === obj;
  ]])
  assert_eq(result, true)
end)

it("Object.assign skips null and undefined sources", function()
  local result = exec_js([[
    var target = {a: 1};
    Object.assign(target, null, undefined, {b: 2});
    return target;
  ]])
  assert_eq(result.a, 1)
  assert_eq(result.b, 2)
end)

it("Object.assign overwrites existing properties", function()
  local result = exec_js([[
    var target = {a: 1, b: 2};
    Object.assign(target, {a: 10});
    return target;
  ]])
  assert_eq(result.a, 10)
  assert_eq(result.b, 2)
end)

it("Object.assign throws TypeError on null target", function()
  local ok, err = pcall(exec_js, "return Object.assign(null, {a: 1});")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.assign with multiple sources", function()
  local result = exec_js([[
    var target = {};
    Object.assign(target, {a: 1}, {b: 2}, {c: 3});
    return target;
  ]])
  assert_eq(result.a, 1)
  assert_eq(result.b, 2)
  assert_eq(result.c, 3)
end)

it("Object.assign with array source", function()
  local result = exec_js([[
    var target = {};
    Object.assign(target, [1, 2, 3]);
    return target;
  ]])
  assert_eq(result["0"], 1)
  assert_eq(result["1"], 2)
  assert_eq(result["2"], 3)
end)

-- ============================================================================
-- Object.is
-- ============================================================================

it("Object.is with same numbers", function()
  assert_eq(exec_js("return Object.is(42, 42);"), true)
end)

it("Object.is with different numbers", function()
  assert_eq(exec_js("return Object.is(1, 2);"), false)
end)

it("Object.is NaN equals NaN", function()
  assert_eq(exec_js("return Object.is(NaN, NaN);"), true)
end)

it("Object.is distinguishes +0 and -0", function()
  assert_eq(exec_js("return Object.is(0, -0);"), false)
end)

it("Object.is +0 equals +0", function()
  assert_eq(exec_js("return Object.is(+0, +0);"), true)
end)

it("Object.is -0 equals -0", function()
  assert_eq(exec_js("return Object.is(-0, -0);"), true)
end)

it("Object.is with same strings", function()
  assert_eq(exec_js("return Object.is('hello', 'hello');"), true)
end)

it("Object.is with different strings", function()
  assert_eq(exec_js("return Object.is('a', 'b');"), false)
end)

it("Object.is with same booleans", function()
  assert_eq(exec_js("return Object.is(true, true);"), true)
end)

it("Object.is null equals null", function()
  assert_eq(exec_js("return Object.is(null, null);"), true)
end)

it("Object.is null not equal to undefined", function()
  assert_eq(exec_js("return Object.is(null, undefined);"), false)
end)

it("Object.is with objects checks identity", function()
  assert_eq(
    exec_js([[
    var obj = {};
    return Object.is(obj, obj);
  ]]),
    true
  )
end)

it("Object.is with different objects returns false", function()
  assert_eq(exec_js("return Object.is({}, {});"), false)
end)

-- ============================================================================
-- Object.getOwnPropertyNames
-- ============================================================================

it("Object.getOwnPropertyNames on plain object", function()
  local arr = exec_js("return Object.getOwnPropertyNames({a: 1, b: 2});")
  assert_eq(arr.length, 2)
  local found_a, found_b = false, false
  for i = 1, arr.length do
    if arr[i] == "a" then
      found_a = true
    end
    if arr[i] == "b" then
      found_b = true
    end
  end
  assert(found_a, "expected key 'a'")
  assert(found_b, "expected key 'b'")
end)

it("Object.getOwnPropertyNames on empty object", function()
  local arr = exec_js("return Object.getOwnPropertyNames({});")
  assert_eq(arr.length, 0)
end)

it("Object.getOwnPropertyNames returns a JS Array", function()
  assert_eq(exec_js("return Array.isArray(Object.getOwnPropertyNames({a: 1}));"), true)
end)

it("Object.getOwnPropertyNames result has Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var n = Object.getOwnPropertyNames({a: 1, b: 2});
    return typeof n.map === "function" && typeof n.join === "function";
  ]]),
    true
  )
end)

it("Object.getOwnPropertyNames throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.getOwnPropertyNames(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

-- ============================================================================
-- Object.freeze
-- ============================================================================

it("Object.freeze returns the object", function()
  local result = exec_js([[
    var obj = {a: 1};
    return Object.freeze(obj) === obj;
  ]])
  assert_eq(result, true)
end)

it("Object.freeze prevents adding new properties", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = Object.freeze({a: 1});
    obj.b = 2;
  ]]
  )
  assert(not ok, "expected TypeError on frozen object")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.freeze prevents modifying existing properties", function()
  local result = exec_js([[
    var obj = Object.freeze({a: 1});
    obj.a = 99;
    return obj.a;
  ]])
  assert_eq(result, 1)
end)

it("Object.freeze prevents deleting properties", function()
  local result = exec_js([[
    var obj = Object.freeze({a: 1});
    delete obj.a;
    return obj.a;
  ]])
  assert_eq(result, 1)
end)

it("Object.freeze makes properties non-writable", function()
  local result = exec_js([[
    var obj = {a: 1};
    Object.freeze(obj);
    var d = Object.getOwnPropertyDescriptor(obj, 'a');
    return d.writable;
  ]])
  assert_eq(result, false)
end)

it("Object.freeze makes properties non-configurable", function()
  local result = exec_js([[
    var obj = {a: 1};
    Object.freeze(obj);
    var d = Object.getOwnPropertyDescriptor(obj, 'a');
    return d.configurable;
  ]])
  assert_eq(result, false)
end)

it("Object.freeze on non-object returns the value", function()
  assert_eq(exec_js("return Object.freeze(42);"), 42)
end)

it("Object.freeze on string returns the string", function()
  assert_eq(exec_js("return Object.freeze('hello');"), "hello")
end)

it("Object.freeze on undefined returns undefined", function()
  assert_eq(exec_js("return Object.freeze(undefined) === undefined;"), true)
end)

-- ============================================================================
-- Object.seal
-- ============================================================================

it("Object.seal returns the object", function()
  local result = exec_js([[
    var obj = {a: 1};
    return Object.seal(obj) === obj;
  ]])
  assert_eq(result, true)
end)

it("Object.seal prevents adding new properties", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = Object.seal({a: 1});
    obj.b = 2;
  ]]
  )
  assert(not ok, "expected TypeError on sealed object")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.seal allows modifying existing properties", function()
  local result = exec_js([[
    var obj = Object.seal({a: 1});
    obj.a = 99;
    return obj.a;
  ]])
  assert_eq(result, 99)
end)

it("Object.seal makes properties non-configurable", function()
  local result = exec_js([[
    var obj = {a: 1};
    Object.seal(obj);
    var d = Object.getOwnPropertyDescriptor(obj, 'a');
    return d.configurable;
  ]])
  assert_eq(result, false)
end)

it("Object.seal keeps writable properties writable", function()
  local result = exec_js([[
    var obj = {a: 1};
    Object.seal(obj);
    var d = Object.getOwnPropertyDescriptor(obj, 'a');
    return d.writable;
  ]])
  assert_eq(result, true)
end)

it("Object.seal prevents deleting properties", function()
  local result = exec_js([[
    var obj = Object.seal({a: 1});
    delete obj.a;
    return obj.a;
  ]])
  assert_eq(result, 1)
end)

it("Object.seal on non-object returns the value", function()
  assert_eq(exec_js("return Object.seal(42);"), 42)
end)

-- ============================================================================
-- Object.preventExtensions
-- ============================================================================

it("Object.preventExtensions returns the object", function()
  local result = exec_js([[
    var obj = {a: 1};
    return Object.preventExtensions(obj) === obj;
  ]])
  assert_eq(result, true)
end)

it("Object.preventExtensions prevents adding new properties", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = Object.preventExtensions({a: 1});
    obj.b = 2;
  ]]
  )
  assert(not ok, "expected TypeError on non-extensible object")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.preventExtensions allows modifying existing properties", function()
  local result = exec_js([[
    var obj = Object.preventExtensions({a: 1});
    obj.a = 99;
    return obj.a;
  ]])
  assert_eq(result, 99)
end)

it("Object.preventExtensions allows deleting properties", function()
  local result = exec_js([[
    var obj = Object.preventExtensions({a: 1});
    delete obj.a;
    return obj.a === undefined;
  ]])
  assert_eq(result, true)
end)

it("Object.preventExtensions on non-object returns the value", function()
  assert_eq(exec_js("return Object.preventExtensions(42);"), 42)
end)

it("Object.preventExtensions on string returns the string", function()
  assert_eq(exec_js("return Object.preventExtensions('hello');"), "hello")
end)

-- ============================================================================
-- Object.isExtensible
-- ============================================================================

it("Object.isExtensible returns true for plain object", function()
  assert_eq(exec_js("return Object.isExtensible({});"), true)
end)

it("Object.isExtensible returns false for frozen object", function()
  assert_eq(exec_js("return Object.isExtensible(Object.freeze({}));"), false)
end)

it("Object.isExtensible returns false for sealed object", function()
  assert_eq(exec_js("return Object.isExtensible(Object.seal({}));"), false)
end)

it("Object.isExtensible returns false for preventExtensions object", function()
  assert_eq(exec_js("return Object.isExtensible(Object.preventExtensions({}));"), false)
end)

it("Object.isExtensible returns false for non-object", function()
  assert_eq(exec_js("return Object.isExtensible(42);"), false)
end)

it("Object.isExtensible returns false for null", function()
  assert_eq(exec_js("return Object.isExtensible(null);"), false)
end)

-- ============================================================================
-- Object.isFrozen
-- ============================================================================

it("Object.isFrozen returns false for plain object", function()
  assert_eq(exec_js("return Object.isFrozen({});"), false)
end)

it("Object.isFrozen returns true for frozen object", function()
  assert_eq(exec_js("return Object.isFrozen(Object.freeze({}));"), true)
end)

it("Object.isFrozen returns true for non-object", function()
  assert_eq(exec_js("return Object.isFrozen(42);"), true)
end)

it("Object.isFrozen returns false for sealed object with writable props", function()
  assert_eq(exec_js("return Object.isFrozen(Object.seal({a: 1}));"), false)
end)

it("Object.isFrozen returns true for empty sealed object", function()
  assert_eq(exec_js("return Object.isFrozen(Object.seal({}));"), true)
end)

it("Object.isFrozen returns false for preventExtensions object", function()
  assert_eq(exec_js("return Object.isFrozen(Object.preventExtensions({a: 1}));"), false)
end)

it("Object.isFrozen returns true for empty preventExtensions object", function()
  assert_eq(exec_js("return Object.isFrozen(Object.preventExtensions({}));"), true)
end)

-- ============================================================================
-- Object.isSealed
-- ============================================================================

it("Object.isSealed returns false for plain object", function()
  assert_eq(exec_js("return Object.isSealed({});"), false)
end)

it("Object.isSealed returns true for sealed object", function()
  assert_eq(exec_js("return Object.isSealed(Object.seal({}));"), true)
end)

it("Object.isSealed returns true for frozen object", function()
  assert_eq(exec_js("return Object.isSealed(Object.freeze({}));"), true)
end)

it("Object.isSealed returns true for non-object", function()
  assert_eq(exec_js("return Object.isSealed('hello');"), true)
end)

it("Object.isSealed returns false for preventExtensions object", function()
  assert_eq(exec_js("return Object.isSealed(Object.preventExtensions({a: 1}));"), false)
end)

it("Object.isSealed returns true for empty preventExtensions object", function()
  assert_eq(exec_js("return Object.isSealed(Object.preventExtensions({}));"), true)
end)

-- ============================================================================
-- Object.getPrototypeOf
-- ============================================================================

it("Object.getPrototypeOf({}) === Object.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf({}) === Object.prototype;"), true)
end)

it("Object.getPrototypeOf(Object.create(null)) returns null", function()
  assert_eq(exec_js("return Object.getPrototypeOf(Object.create(null)) === null;"), true)
end)

it("Object.getPrototypeOf(Object.prototype) returns null", function()
  assert_eq(exec_js("return Object.getPrototypeOf(Object.prototype) === null;"), true)
end)

it("Object.getPrototypeOf throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.getPrototypeOf(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.getPrototypeOf throws TypeError on undefined", function()
  local ok, err = pcall(exec_js, "return Object.getPrototypeOf(undefined);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.getPrototypeOf on function returns Function.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf(function(){}) === Function.prototype;"), true)
end)

it("Object.getPrototypeOf on number returns Number.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf(42) === Number.prototype;"), true)
end)

it("Object.getPrototypeOf on string returns String.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf('hello') === String.prototype;"), true)
end)

it("Object.getPrototypeOf on new String returns String.prototype", function()
  assert_eq(
    exec_js("return Object.getPrototypeOf(new String('hello')) === String.prototype;"),
    true
  )
end)

it("Object.getPrototypeOf on boolean returns Boolean.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf(true) === Boolean.prototype;"), true)
end)

-- ============================================================================
-- Object.setPrototypeOf
-- ============================================================================

it("Object.setPrototypeOf sets prototype and returns obj", function()
  local result = exec_js([[
    var obj = {};
    var proto = { greet: "hello" };
    var returned = Object.setPrototypeOf(obj, proto);
    return returned === obj && Object.getPrototypeOf(obj) === proto;
  ]])
  assert_eq(result, true)
end)

it("Object.setPrototypeOf with null proto", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.setPrototypeOf(obj, null);
    return Object.getPrototypeOf(obj) === null;
  ]]),
    true
  )
end)

it("Object.setPrototypeOf TypeError on null obj", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf(null, {});")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.setPrototypeOf TypeError on undefined obj", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf(undefined, {});")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.setPrototypeOf TypeError on non-object proto (number)", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf({}, 42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.setPrototypeOf TypeError on non-object proto (string)", function()
  local ok, err = pcall(exec_js, [[return Object.setPrototypeOf({}, "hello");]])
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.setPrototypeOf TypeError on non-object proto (boolean)", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf({}, true);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.setPrototypeOf TypeError on undefined proto", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf({}, undefined);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.setPrototypeOf TypeError on circular prototype chain", function()
  local ok, err = pcall(
    exec_js,
    [[
    var a = {};
    var b = Object.create(a);
    Object.setPrototypeOf(a, b);
  ]]
  )
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.setPrototypeOf same proto is no-op", function()
  assert_eq(
    exec_js([[
    var obj = {};
    var proto = Object.getPrototypeOf(obj);
    var returned = Object.setPrototypeOf(obj, proto);
    return returned === obj && Object.getPrototypeOf(obj) === proto;
  ]]),
    true
  )
end)

it("Object.setPrototypeOf on non-table returns obj as-is", function()
  assert_eq(exec_js("return Object.setPrototypeOf(42, {});"), 42)
end)

it("Object.setPrototypeOf on string primitive returns string", function()
  assert_eq(exec_js([[return Object.setPrototypeOf("hello", {});]]), "hello")
end)

it("Object.setPrototypeOf TypeError on frozen object", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = Object.freeze({a: 1});
    Object.setPrototypeOf(obj, {});
  ]]
  )
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.setPrototypeOf TypeError on sealed object", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = Object.seal({a: 1});
    Object.setPrototypeOf(obj, {});
  ]]
  )
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

-- ============================================================================
-- Object.prototype.hasOwnProperty
-- ============================================================================

it("[1,2,3].hasOwnProperty(0) returns true", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty(0);"), true)
end)

it("[1,2,3].hasOwnProperty('0') returns true", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty('0');"), true)
end)

it("[1,2,3].hasOwnProperty(2) returns true", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty(2);"), true)
end)

it("[1,2,3].hasOwnProperty(3) returns false (out of bounds)", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty(3);"), false)
end)

it("[1,2,3].hasOwnProperty('length') returns true", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty('length');"), true)
end)

it("({}).hasOwnProperty('toString') returns false (inherited)", function()
  assert_eq(exec_js("return ({}).hasOwnProperty('toString');"), false)
end)

it("({a:1}).hasOwnProperty('a') returns true", function()
  assert_eq(exec_js("return ({a:1}).hasOwnProperty('a');"), true)
end)

it("({a:1}).hasOwnProperty('b') returns false", function()
  assert_eq(exec_js("return ({a:1}).hasOwnProperty('b');"), false)
end)

-- ============================================================================
-- Issue #602: hasOwnProperty for String exotic own properties
-- ============================================================================

it("'hello'.hasOwnProperty('length') returns true (string exotic)", function()
  assert_eq(exec_js([[return "hello".hasOwnProperty("length");]]), true)
end)

it("'hello'.hasOwnProperty('0') returns true (string exotic index)", function()
  assert_eq(exec_js([[return "hello".hasOwnProperty("0");]]), true)
end)

it("'hello'.hasOwnProperty('5') returns false (out of bounds)", function()
  assert_eq(exec_js([[return "hello".hasOwnProperty("5");]]), false)
end)

it("'hello'.hasOwnProperty('-1') returns false", function()
  assert_eq(exec_js([[return "hello".hasOwnProperty("-1");]]), false)
end)

it("'hello'.hasOwnProperty('charAt') returns false (inherited)", function()
  assert_eq(exec_js([[return "hello".hasOwnProperty("charAt");]]), false)
end)

it("(42).hasOwnProperty('toString') returns false (inherited)", function()
  assert_eq(exec_js("return (42).hasOwnProperty('toString');"), false)
end)

it("''.hasOwnProperty('length') returns true", function()
  assert_eq(exec_js([[return "".hasOwnProperty("length");]]), true)
end)

it("''.hasOwnProperty('0') returns false", function()
  assert_eq(exec_js([[return "".hasOwnProperty("0");]]), false)
end)

it("(42).hasOwnProperty('length') returns false", function()
  assert_eq(exec_js("return (42).hasOwnProperty('length');"), false)
end)

-- ============================================================================
-- Object.defineProperty
-- ============================================================================

it("typeof Object.defineProperty is function", function()
  assert_eq(eval_js("typeof Object.defineProperty"), "function")
end)

it("typeof Object.getOwnPropertyDescriptor is function", function()
  assert_eq(eval_js("typeof Object.getOwnPropertyDescriptor"), "function")
end)

it("Object.defineProperty returns the object", function()
  local result = exec_js([[
    var obj = {};
    return Object.defineProperty(obj, 'x', {value: 1}) === obj;
  ]])
  assert_eq(result, true)
end)

it("Object.defineProperty sets value", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42});
    return obj.x;
  ]]),
    42
  )
end)

it("Object.defineProperty writable false prevents assignment", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42, writable: false});
    obj.x = 100;
    return obj.x;
  ]]),
    42
  )
end)

it("Object.defineProperty with getter", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 1; }});
    return obj.x;
  ]]),
    1
  )
end)

it("Object.defineProperty with setter", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {set: function(v) { this._x = v; }});
    obj.x = 42;
    return obj._x;
  ]]),
    42
  )
end)

it("Object.defineProperty with getter and setter", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {
      get: function() { return this._x; },
      set: function(v) { this._x = v; }
    });
    obj.x = 42;
    return obj.x;
  ]]),
    42
  )
end)

-- ============================================================================
-- Object.getOwnPropertyDescriptor
-- ============================================================================

it("Object.getOwnPropertyDescriptor returns descriptor for data property", function()
  assert_eq(
    exec_js([[
    var obj = {a: 1};
    var d = Object.getOwnPropertyDescriptor(obj, 'a');
    return d.value;
  ]]),
    1
  )
end)

it("Object.getOwnPropertyDescriptor returns undefined for missing property", function()
  assert_eq(
    exec_js([[
    return Object.getOwnPropertyDescriptor({a: 1}, 'b') === undefined;
  ]]),
    true
  )
end)

it("Object.getOwnPropertyDescriptor returns descriptor for accessor property", function()
  local result = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 1; }, configurable: true});
    var d = Object.getOwnPropertyDescriptor(obj, 'x');
    return typeof d.get;
  ]])
  assert_eq(result, "function")
end)

it("Object.getOwnPropertyDescriptor returns writable/enumerable/configurable for data", function()
  local result = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42, writable: false, enumerable: true, configurable: true});
    var d = Object.getOwnPropertyDescriptor(obj, 'x');
    return d.value + ',' + d.writable + ',' + d.enumerable + ',' + d.configurable;
  ]])
  assert_eq(result, "42,false,true,true")
end)

-- ============================================================================
-- Issue 1: Accessor+data validation
-- ============================================================================

it("defineProperty throws TypeError for accessor+data (get+value)", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 1; }, value: 42});
  ]]
  )
  assert(not ok, "expected TypeError for accessor+value")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("defineProperty throws TypeError for accessor+data (set+writable)", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = {};
    Object.defineProperty(obj, 'x', {set: function(v) {}, writable: true});
  ]]
  )
  assert(not ok, "expected TypeError for set+writable")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("defineProperty throws TypeError for accessor+data (get+set+value+writable)", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = {};
    Object.defineProperty(obj, 'x', {
      get: function() { return 1; },
      set: function(v) {},
      value: 42,
      writable: true
    });
  ]]
  )
  assert(not ok, "expected TypeError for accessor+data")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("defineProperty accepts data-only descriptor", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42, writable: true});
    return obj.x;
  ]]),
    42
  )
end)

it("defineProperty accepts accessor-only descriptor", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 99; }});
    return obj.x;
  ]]),
    99
  )
end)

-- ============================================================================
-- Issue 2: Descriptor-managed properties visible to enumeration
-- ============================================================================

it("Object.keys includes accessor descriptor property", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 1; }, enumerable: true});
    Object.defineProperty(obj, 'y', {get: function() { return 2; }, enumerable: true});
    return Object.keys(obj);
  ]])
  assert_eq(arr.length, 2)
  assert_eq(arr[1], "x")
  assert_eq(arr[2], "y")
end)

it("Object.values includes accessor descriptor values", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 42; }, enumerable: true});
    return Object.values(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1], 42)
end)

it("Object.entries includes accessor descriptor key-value pairs", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 10; }, enumerable: true});
    return Object.entries(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1][1], "x")
  assert_eq(arr[1][2], 10)
end)

it("Object.keys includes non-writable data descriptor property", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, writable: false, enumerable: true, configurable: true});
    return Object.keys(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1], "x")
end)

it("Object.keys includes writable data descriptor property", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, writable: true, enumerable: true, configurable: true});
    return Object.keys(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1], "x")
end)

it("Object.keys includes mix of plain and descriptor properties", function()
  local arr = exec_js([[
    var obj = {a: 1};
    Object.defineProperty(obj, 'b', {get: function() { return 2; }, enumerable: true});
    return Object.keys(obj);
  ]])
  assert_eq(arr.length, 2)
  assert_eq(arr[1], "a")
  assert_eq(arr[2], "b")
end)

it("Object.getOwnPropertyNames includes non-enumerable descriptor property", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'hidden', {value: 1, enumerable: false, configurable: true});
    return Object.getOwnPropertyNames(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1], "hidden")
end)

-- ============================================================================
-- Issue 3: enumerable:false not enforced
-- ============================================================================

it("Object.keys skips non-enumerable data descriptor", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, enumerable: false});
    Object.defineProperty(obj, 'y', {value: 2, enumerable: true, configurable: true});
    return Object.keys(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1], "y")
end)

it("Object.keys skips non-enumerable accessor descriptor", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 1; }, enumerable: false});
    Object.defineProperty(obj, 'y', {value: 2, enumerable: true, configurable: true});
    return Object.keys(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1], "y")
end)

it("Object.values skips non-enumerable descriptor property", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'hidden', {value: 99, enumerable: false, configurable: true});
    Object.defineProperty(obj, 'shown', {value: 42, enumerable: true, configurable: true});
    return Object.values(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1], 42)
end)

it("Object.entries skips non-enumerable descriptor property", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'hidden', {value: 99, enumerable: false, configurable: true});
    Object.defineProperty(obj, 'shown', {value: 42, enumerable: true, configurable: true});
    return Object.entries(obj);
  ]])
  assert_eq(arr.length, 1)
  assert_eq(arr[1][1], "shown")
  assert_eq(arr[1][2], 42)
end)

it("Object.getOwnPropertyNames includes both enumerable and non-enumerable", function()
  local arr = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'a', {value: 1, enumerable: false, configurable: true});
    Object.defineProperty(obj, 'b', {value: 2, enumerable: true, configurable: true});
    return Object.getOwnPropertyNames(obj);
  ]])
  assert_eq(arr.length, 2)
  assert_eq(arr[1], "a")
  assert_eq(arr[2], "b")
end)

-- ============================================================================
-- Issue 4: configurable:false redefinition
-- ============================================================================

it("redefine non-configurable data property with different value throws TypeError", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, writable: false, configurable: false});
    Object.defineProperty(obj, 'x', {value: 2});
  ]]
  )
  assert(not ok, "expected TypeError for non-configurable redefinition")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("redefine non-configurable with configurable:true throws TypeError", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, configurable: false});
    Object.defineProperty(obj, 'x', {configurable: true});
  ]]
  )
  assert(not ok, "expected TypeError for non-configurable redefinition")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("redefine non-configurable with different enumerable throws TypeError", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, enumerable: false, configurable: false});
    Object.defineProperty(obj, 'x', {enumerable: true});
  ]]
  )
  assert(not ok, "expected TypeError for enumerable change")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("redefine non-configurable non-writable as writable throws TypeError", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, writable: false, configurable: false});
    Object.defineProperty(obj, 'x', {writable: true});
  ]]
  )
  assert(not ok, "expected TypeError for writable change")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("redefine non-configurable accessor with different getter throws TypeError", function()
  local ok, err = pcall(
    exec_js,
    [[
    var obj = {};
    Object.defineProperty(obj, 'x', {
      get: function() { return 1; },
      configurable: false
    });
    Object.defineProperty(obj, 'x', {
      get: function() { return 2; }
    });
  ]]
  )
  assert(not ok, "expected TypeError for getter reconfiguration")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("redefine configurable property succeeds", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, configurable: true});
    Object.defineProperty(obj, 'x', {value: 2, configurable: true});
    return obj.x;
  ]]),
    2
  )
end)

it("redefine non-configurable with same value is no-op", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42, writable: false, configurable: false});
    Object.defineProperty(obj, 'x', {value: 42});
    return obj.x;
  ]]),
    42
  )
end)

it("redefine non-configurable accessor preserving getter/setter is ok", function()
  local fn = exec_js([[
    var obj = {};
    var getter = function() { return 1; };
    Object.defineProperty(obj, 'x', {get: getter, configurable: false});
    Object.defineProperty(obj, 'x', {get: getter});
    return obj.x;
  ]])
  assert_eq(fn, 1)
end)

-- ============================================================================
-- Issue 5: delete respects configurable
-- ============================================================================

it("delete configurable descriptor property returns true and removes", function()
  local result = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, configurable: true});
    var r = delete obj.x;
    return r + ',' + (obj.x === undefined);
  ]])
  assert_eq(result, "true,true")
end)

it("delete non-configurable descriptor property returns false", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, configurable: false});
    var r = delete obj.x;
    return r + ',' + obj.x;
  ]]),
    "false,1"
  )
end)

it("delete non-configurable accessor property returns false", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 99; }, configurable: false});
    var r = delete obj.x;
    return r + ',' + obj.x;
  ]]),
    "false,99"
  )
end)

it("delete configurable accessor property returns true", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 99; }, configurable: true});
    var r = delete obj.x;
    return r;
  ]]),
    true
  )
end)

it("delete plain property returns true", function()
  assert_eq(
    exec_js([[
    var obj = {x: 1};
    return delete obj.x;
  ]]),
    true
  )
end)

-- ============================================================================
-- Issue 6: hasOwnProperty for descriptor-managed properties
-- ============================================================================

it("hasOwnProperty returns true for data descriptor property", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42});
    return obj.hasOwnProperty('x');
  ]]),
    true
  )
end)

it("hasOwnProperty returns true for accessor descriptor property", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 1; }});
    return obj.hasOwnProperty('x');
  ]]),
    true
  )
end)

it("hasOwnProperty returns true for writable data descriptor", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42, writable: true, configurable: true});
    return obj.hasOwnProperty('x');
  ]]),
    true
  )
end)

it("hasOwnProperty returns false for missing descriptor property", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42});
    return obj.hasOwnProperty('y');
  ]]),
    false
  )
end)

it("hasOwnProperty still works for plain properties", function()
  assert_eq(
    exec_js([[
    var obj = {a: 1};
    return obj.hasOwnProperty('a');
  ]]),
    true
  )
end)

it("hasOwnProperty returns false after delete of configurable descriptor", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42, configurable: true});
    delete obj.x;
    return obj.hasOwnProperty('x');
  ]]),
    false
  )
end)

-- ============================================================================
-- Writable data descriptor updates value
-- ============================================================================

it("writable data descriptor allows assignment", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, writable: true, configurable: true});
    obj.x = 42;
    return obj.x;
  ]]),
    42
  )
end)

it("non-writable data descriptor prevents assignment", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42, writable: false});
    obj.x = 100;
    return obj.x;
  ]]),
    42
  )
end)

it("writable data descriptor getOwnPropertyDescriptor reflects writes", function()
  local result = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 1, writable: true, enumerable: true, configurable: true});
    obj.x = 99;
    var d = Object.getOwnPropertyDescriptor(obj, 'x');
    return d.value;
  ]])
  assert_eq(result, 99)
end)

-- ============================================================================
-- Accessor descriptor with setter
-- ============================================================================

it("accessor descriptor setter updates backing field", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {
      get: function() { return this._x; },
      set: function(v) { this._x = v; },
      configurable: true
    });
    obj.x = 42;
    return obj.x;
  ]]),
    42
  )
end)

-- ============================================================================
-- Accessor descriptor redefinition preserves get/set
-- ============================================================================

it("redefine accessor descriptor adding setter preserves getter", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {
      get: function() { return this._v; },
      configurable: true
    });
    Object.defineProperty(obj, 'x', {
      set: function(v) { this._v = v; },
      configurable: true
    });
    obj.x = 42;
    return obj.x;
  ]]),
    42
  )
end)

-- ============================================================================
-- delete operator on primitives
-- ============================================================================

it("delete string[0] returns true (no own property on wrapper)", function()
  assert_js('delete "abc"[0]', true)
end)

it("delete string[100] returns true (non-existent index)", function()
  assert_js('delete "abc"[100]', true)
end)

it("delete string.length returns false (non-configurable)", function()
  assert_js('delete "abc".length', false)
end)

it("delete number property returns true", function()
  assert_js("delete (42).x", true)
end)

it("delete null.x throws TypeError", function()
  local ok, err = pcall(eval_js, "delete null.x")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("delete undefined.x throws TypeError", function()
  local ok, err = pcall(eval_js, "delete undefined.x")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

-- ============================================================================
-- delete non-configurable built-in properties (#573)
-- ============================================================================

it("delete array.length returns false", function()
  assert_js("delete [1, 2, 3].length", false)
end)

it("delete array.length does not remove length", function()
  local result = exec_js([[
    var a = [1, 2, 3];
    delete a.length;
    return a.length;
  ]])
  assert_eq(result, 3)
end)

it("delete string.length returns false", function()
  assert_js('delete "abc".length', false)
end)

it("delete configurable own property returns true (regression)", function()
  assert_js(
    [[
    (function() { var o = {x: 1}; return delete o.x; })()
  ]],
    true
  )
end)

it("delete non-existent property returns true (regression)", function()
  assert_js(
    [[
    (function() { return delete {}.nonexistent; })()
  ]],
    true
  )
end)

it("Object.defineProperty on non-extensible adding new property throws TypeError", function()
  local ok, err = pcall(
    exec_js,
    [[
    var o = {};
    Object.preventExtensions(o);
    Object.defineProperty(o, "x", {value: 1});
  ]]
  )
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Object.defineProperty on preventExtensions modifying existing property succeeds", function()
  local result = exec_js([[
    var o = {x: 1};
    Object.preventExtensions(o);
    Object.defineProperty(o, "x", {value: 42});
    return o.x;
  ]])
  assert_eq(result, 42)
end)
