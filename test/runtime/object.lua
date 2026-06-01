local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq, assert_js = R.test, R.assert_eq, R.assert_js
local eval_js, exec_js, transpile_js = R.eval_js, R.exec_js, R.transpile_js

-- ============================================================================
-- Object.keys
-- ============================================================================

test("Object.keys on plain object", function()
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

test("Object.keys returns a JS Array", function()
  assert_eq(exec_js("return Array.isArray(Object.keys({a: 1}));"), true)
end)

test("Object.keys result has Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var k = Object.keys({a: 1, b: 2, c: 3});
    return typeof k.map === "function" && typeof k.join === "function";
  ]]),
    true
  )
end)

test("Object.keys on empty object", function()
  local arr = exec_js("return Object.keys({});")
  assert_eq(arr.length, 0)
end)

test("Object.keys throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.keys(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.keys throws TypeError on undefined", function()
  local ok, err = pcall(exec_js, "return Object.keys(undefined);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.keys on array returns 0-based string indices", function()
  local arr = exec_js("return Object.keys([10, 20, 30]);")
  assert_eq(arr.length, 3)
  assert_eq(arr[1], "0")
  assert_eq(arr[2], "1")
  assert_eq(arr[3], "2")
end)

test("Object.keys on array-like object returns string keys", function()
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

test("Object.values on plain object", function()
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

test("Object.values on empty object", function()
  local arr = exec_js("return Object.values({});")
  assert_eq(arr.length, 0)
end)

test("Object.values returns a JS Array", function()
  assert_eq(exec_js("return Array.isArray(Object.values({a: 1}));"), true)
end)

test("Object.values result has Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var v = Object.values({a: 1, b: 2});
    return typeof v.map === "function" && typeof v.join === "function";
  ]]),
    true
  )
end)

test("Object.values throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.values(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.values on array returns elements", function()
  local arr = exec_js("return Object.values([10, 20, 30]);")
  assert_eq(arr.length, 3)
  assert_eq(arr[1], 10)
  assert_eq(arr[2], 20)
  assert_eq(arr[3], 30)
end)

-- ============================================================================
-- Object.entries
-- ============================================================================

test("Object.entries on plain object", function()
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

test("Object.entries on empty object", function()
  local arr = exec_js("return Object.entries({});")
  assert_eq(arr.length, 0)
end)

test("Object.entries returns a JS Array", function()
  assert_eq(exec_js("return Array.isArray(Object.entries({a: 1}));"), true)
end)

test("Object.entries result has Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var e = Object.entries({a: 1, b: 2});
    return typeof e.map === "function" && typeof e.join === "function";
  ]]),
    true
  )
end)

test("Object.entries sub-arrays are JS Arrays", function()
  assert_eq(
    exec_js([[
    var e = Object.entries({a: 1});
    return Array.isArray(e[0]);
  ]]),
    true
  )
end)

test("Object.entries sub-arrays have Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var e = Object.entries({a: 1});
    return typeof e[0].map === "function";
  ]]),
    true
  )
end)

test("Object.entries throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.entries(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.entries on array returns [index, value] pairs", function()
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

test("Object.assign copies properties from source to target", function()
  local result = exec_js([[
    var target = {a: 1};
    Object.assign(target, {b: 2, c: 3});
    return target;
  ]])
  assert_eq(result.a, 1)
  assert_eq(result.b, 2)
  assert_eq(result.c, 3)
end)

test("Object.assign returns target", function()
  local result = exec_js([[
    var target = {x: 1};
    var returned = Object.assign(target, {y: 2});
    return returned === target;
  ]])
  assert_eq(result, true)
end)

test("Object.assign with single arg returns target", function()
  local result = exec_js([[
    var obj = {a: 1};
    return Object.assign(obj) === obj;
  ]])
  assert_eq(result, true)
end)

test("Object.assign skips null and undefined sources", function()
  local result = exec_js([[
    var target = {a: 1};
    Object.assign(target, null, undefined, {b: 2});
    return target;
  ]])
  assert_eq(result.a, 1)
  assert_eq(result.b, 2)
end)

test("Object.assign overwrites existing properties", function()
  local result = exec_js([[
    var target = {a: 1, b: 2};
    Object.assign(target, {a: 10});
    return target;
  ]])
  assert_eq(result.a, 10)
  assert_eq(result.b, 2)
end)

test("Object.assign throws TypeError on null target", function()
  local ok, err = pcall(exec_js, "return Object.assign(null, {a: 1});")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.assign with multiple sources", function()
  local result = exec_js([[
    var target = {};
    Object.assign(target, {a: 1}, {b: 2}, {c: 3});
    return target;
  ]])
  assert_eq(result.a, 1)
  assert_eq(result.b, 2)
  assert_eq(result.c, 3)
end)

test("Object.assign with array source", function()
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

test("Object.is with same numbers", function()
  assert_eq(exec_js("return Object.is(42, 42);"), true)
end)

test("Object.is with different numbers", function()
  assert_eq(exec_js("return Object.is(1, 2);"), false)
end)

test("Object.is NaN equals NaN", function()
  assert_eq(exec_js("return Object.is(NaN, NaN);"), true)
end)

test("Object.is distinguishes +0 and -0", function()
  assert_eq(exec_js("return Object.is(0, -0);"), false)
end)

test("Object.is +0 equals +0", function()
  assert_eq(exec_js("return Object.is(+0, +0);"), true)
end)

test("Object.is -0 equals -0", function()
  assert_eq(exec_js("return Object.is(-0, -0);"), true)
end)

test("Object.is with same strings", function()
  assert_eq(exec_js("return Object.is('hello', 'hello');"), true)
end)

test("Object.is with different strings", function()
  assert_eq(exec_js("return Object.is('a', 'b');"), false)
end)

test("Object.is with same booleans", function()
  assert_eq(exec_js("return Object.is(true, true);"), true)
end)

test("Object.is null equals null", function()
  assert_eq(exec_js("return Object.is(null, null);"), true)
end)

test("Object.is null not equal to undefined", function()
  assert_eq(exec_js("return Object.is(null, undefined);"), false)
end)

test("Object.is with objects checks identity", function()
  assert_eq(
    exec_js([[
    var obj = {};
    return Object.is(obj, obj);
  ]]),
    true
  )
end)

test("Object.is with different objects returns false", function()
  assert_eq(exec_js("return Object.is({}, {});"), false)
end)

-- ============================================================================
-- Object.getOwnPropertyNames
-- ============================================================================

test("Object.getOwnPropertyNames on plain object", function()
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

test("Object.getOwnPropertyNames on empty object", function()
  local arr = exec_js("return Object.getOwnPropertyNames({});")
  assert_eq(arr.length, 0)
end)

test("Object.getOwnPropertyNames returns a JS Array", function()
  assert_eq(exec_js("return Array.isArray(Object.getOwnPropertyNames({a: 1}));"), true)
end)

test("Object.getOwnPropertyNames result has Array.prototype methods", function()
  assert_eq(
    exec_js([[
    var n = Object.getOwnPropertyNames({a: 1, b: 2});
    return typeof n.map === "function" && typeof n.join === "function";
  ]]),
    true
  )
end)

test("Object.getOwnPropertyNames throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.getOwnPropertyNames(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

-- ============================================================================
-- Object.freeze
-- ============================================================================

test("Object.freeze returns the object", function()
  local result = exec_js([[
    var obj = {a: 1};
    return Object.freeze(obj) === obj;
  ]])
  assert_eq(result, true)
end)

test("Object.freeze prevents adding new properties", function()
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

test("Object.freeze on non-object returns the value", function()
  assert_eq(exec_js("return Object.freeze(42);"), 42)
end)

test("Object.freeze on string returns the string", function()
  assert_eq(exec_js("return Object.freeze('hello');"), "hello")
end)

-- ============================================================================
-- Object.seal
-- ============================================================================

test("Object.seal returns the object", function()
  local result = exec_js([[
    var obj = {a: 1};
    return Object.seal(obj) === obj;
  ]])
  assert_eq(result, true)
end)

test("Object.seal prevents adding new properties", function()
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

test("Object.seal allows modifying existing properties", function()
  local result = exec_js([[
    var obj = Object.seal({a: 1});
    obj.a = 99;
    return obj.a;
  ]])
  assert_eq(result, 99)
end)

test("Object.seal on non-object returns the value", function()
  assert_eq(exec_js("return Object.seal(42);"), 42)
end)

-- ============================================================================
-- Object.isFrozen
-- ============================================================================

test("Object.isFrozen returns false for plain object", function()
  assert_eq(exec_js("return Object.isFrozen({});"), false)
end)

test("Object.isFrozen returns true for frozen object", function()
  assert_eq(exec_js("return Object.isFrozen(Object.freeze({}));"), true)
end)

test("Object.isFrozen returns true for non-object", function()
  assert_eq(exec_js("return Object.isFrozen(42);"), true)
end)

test("Object.isFrozen returns false for sealed object", function()
  assert_eq(exec_js("return Object.isFrozen(Object.seal({}));"), false)
end)

-- ============================================================================
-- Object.isSealed
-- ============================================================================

test("Object.isSealed returns false for plain object", function()
  assert_eq(exec_js("return Object.isSealed({});"), false)
end)

test("Object.isSealed returns true for sealed object", function()
  assert_eq(exec_js("return Object.isSealed(Object.seal({}));"), true)
end)

test("Object.isSealed returns true for frozen object", function()
  assert_eq(exec_js("return Object.isSealed(Object.freeze({}));"), true)
end)

test("Object.isSealed returns true for non-object", function()
  assert_eq(exec_js("return Object.isSealed('hello');"), true)
end)

-- ============================================================================
-- Object.getPrototypeOf
-- ============================================================================

test("Object.getPrototypeOf({}) === Object.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf({}) === Object.prototype;"), true)
end)

test("Object.getPrototypeOf(Object.create(null)) returns null", function()
  assert_eq(exec_js("return Object.getPrototypeOf(Object.create(null)) === null;"), true)
end)

test("Object.getPrototypeOf(Object.prototype) returns null", function()
  assert_eq(exec_js("return Object.getPrototypeOf(Object.prototype) === null;"), true)
end)

test("Object.getPrototypeOf throws TypeError on null", function()
  local ok, err = pcall(exec_js, "return Object.getPrototypeOf(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.getPrototypeOf throws TypeError on undefined", function()
  local ok, err = pcall(exec_js, "return Object.getPrototypeOf(undefined);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.getPrototypeOf on function returns Function.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf(function(){}) === Function.prototype;"), true)
end)

test("Object.getPrototypeOf on number returns Number.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf(42) === Number.prototype;"), true)
end)

test("Object.getPrototypeOf on string returns String.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf('hello') === String.prototype;"), true)
end)

test("Object.getPrototypeOf on new String returns String.prototype", function()
  assert_eq(
    exec_js("return Object.getPrototypeOf(new String('hello')) === String.prototype;"),
    true
  )
end)

test("Object.getPrototypeOf on boolean returns Boolean.prototype", function()
  assert_eq(exec_js("return Object.getPrototypeOf(true) === Boolean.prototype;"), true)
end)

-- ============================================================================
-- Object.setPrototypeOf
-- ============================================================================

test("Object.setPrototypeOf sets prototype and returns obj", function()
  local result = exec_js([[
    var obj = {};
    var proto = { greet: "hello" };
    var returned = Object.setPrototypeOf(obj, proto);
    return returned === obj && Object.getPrototypeOf(obj) === proto;
  ]])
  assert_eq(result, true)
end)

test("Object.setPrototypeOf with null proto", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.setPrototypeOf(obj, null);
    return Object.getPrototypeOf(obj) === null;
  ]]),
    true
  )
end)

test("Object.setPrototypeOf TypeError on null obj", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf(null, {});")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.setPrototypeOf TypeError on undefined obj", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf(undefined, {});")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.setPrototypeOf TypeError on non-object proto (number)", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf({}, 42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.setPrototypeOf TypeError on non-object proto (string)", function()
  local ok, err = pcall(exec_js, [[return Object.setPrototypeOf({}, "hello");]])
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.setPrototypeOf TypeError on non-object proto (boolean)", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf({}, true);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.setPrototypeOf TypeError on undefined proto", function()
  local ok, err = pcall(exec_js, "return Object.setPrototypeOf({}, undefined);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

test("Object.setPrototypeOf TypeError on circular prototype chain", function()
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

test("Object.setPrototypeOf same proto is no-op", function()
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

test("Object.setPrototypeOf on non-table returns obj as-is", function()
  assert_eq(exec_js("return Object.setPrototypeOf(42, {});"), 42)
end)

test("Object.setPrototypeOf on string primitive returns string", function()
  assert_eq(exec_js([[return Object.setPrototypeOf("hello", {});]]), "hello")
end)

test("Object.setPrototypeOf TypeError on frozen object", function()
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

test("Object.setPrototypeOf TypeError on sealed object", function()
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

test("[1,2,3].hasOwnProperty(0) returns true", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty(0);"), true)
end)

test("[1,2,3].hasOwnProperty('0') returns true", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty('0');"), true)
end)

test("[1,2,3].hasOwnProperty(2) returns true", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty(2);"), true)
end)

test("[1,2,3].hasOwnProperty(3) returns false (out of bounds)", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty(3);"), false)
end)

test("[1,2,3].hasOwnProperty('length') returns true", function()
  assert_eq(exec_js("return [1,2,3].hasOwnProperty('length');"), true)
end)

test("({}).hasOwnProperty('toString') returns false (inherited)", function()
  assert_eq(exec_js("return ({}).hasOwnProperty('toString');"), false)
end)

test("({a:1}).hasOwnProperty('a') returns true", function()
  assert_eq(exec_js("return ({a:1}).hasOwnProperty('a');"), true)
end)

test("({a:1}).hasOwnProperty('b') returns false", function()
  assert_eq(exec_js("return ({a:1}).hasOwnProperty('b');"), false)
end)

-- ============================================================================
-- Object.defineProperty
-- ============================================================================

test("typeof Object.defineProperty is function", function()
  assert_eq(eval_js("typeof Object.defineProperty"), "function")
end)

test("typeof Object.getOwnPropertyDescriptor is function", function()
  assert_eq(eval_js("typeof Object.getOwnPropertyDescriptor"), "function")
end)

test("Object.defineProperty returns the object", function()
  local result = exec_js([[
    var obj = {};
    return Object.defineProperty(obj, 'x', {value: 1}) === obj;
  ]])
  assert_eq(result, true)
end)

test("Object.defineProperty sets value", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42});
    return obj.x;
  ]]),
    42
  )
end)

test("Object.defineProperty writable false prevents assignment", function()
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

test("Object.defineProperty with getter", function()
  assert_eq(
    exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 1; }});
    return obj.x;
  ]]),
    1
  )
end)

test("Object.defineProperty with setter", function()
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

test("Object.defineProperty with getter and setter", function()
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

test("Object.getOwnPropertyDescriptor returns descriptor for data property", function()
  assert_eq(
    exec_js([[
    var obj = {a: 1};
    var d = Object.getOwnPropertyDescriptor(obj, 'a');
    return d.value;
  ]]),
    1
  )
end)

test("Object.getOwnPropertyDescriptor returns undefined for missing property", function()
  assert_eq(
    exec_js([[
    return Object.getOwnPropertyDescriptor({a: 1}, 'b') === undefined;
  ]]),
    true
  )
end)

test("Object.getOwnPropertyDescriptor returns descriptor for accessor property", function()
  local result = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {get: function() { return 1; }, configurable: true});
    var d = Object.getOwnPropertyDescriptor(obj, 'x');
    return typeof d.get;
  ]])
  assert_eq(result, "function")
end)

test("Object.getOwnPropertyDescriptor returns writable/enumerable/configurable for data", function()
  local result = exec_js([[
    var obj = {};
    Object.defineProperty(obj, 'x', {value: 42, writable: false, enumerable: true, configurable: true});
    var d = Object.getOwnPropertyDescriptor(obj, 'x');
    return d.value + ',' + d.writable + ',' + d.enumerable + ',' + d.configurable;
  ]])
  assert_eq(result, "42,false,true,true")
end)
