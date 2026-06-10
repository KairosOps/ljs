local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- hasOwnProperty
-- ============================================================================

it("function hasOwnProperty('name') returns true", function()
  assert.are.equal(true, exec_js([[function foo() {}; return foo.hasOwnProperty("name");]]))
end)

it("function hasOwnProperty('length') returns true", function()
  assert.are.equal(true, exec_js([[function foo(a, b) {}; return foo.hasOwnProperty("length");]]))
end)

it("anonymous function hasOwnProperty('name') returns true", function()
  assert.are.equal(true, exec_js([[return (function() {}).hasOwnProperty("name");]]))
end)

it("anonymous function hasOwnProperty('length') returns true", function()
  assert.are.equal(true, exec_js([[return (function(a) {}).hasOwnProperty("length");]]))
end)

-- ============================================================================
-- getOwnPropertyDescriptor
-- ============================================================================

it("getOwnPropertyDescriptor(fn, 'name') returns correct descriptor", function()
  local desc = exec_js([[
    function foo() {};
    return Object.getOwnPropertyDescriptor(foo, "name");
  ]])
  assert.are.equal("foo", desc.value)
  assert.are.equal(false, desc.writable)
  assert.are.equal(false, desc.enumerable)
  assert.are.equal(true, desc.configurable)
end)

it("getOwnPropertyDescriptor(fn, 'length') returns correct descriptor", function()
  local desc = exec_js([[
    function foo(a, b) {};
    return Object.getOwnPropertyDescriptor(foo, "length");
  ]])
  assert.are.equal(2, desc.value)
  assert.are.equal(false, desc.writable)
  assert.are.equal(false, desc.enumerable)
  assert.are.equal(true, desc.configurable)
end)

-- ============================================================================
-- getOwnPropertyNames
-- ============================================================================

it("getOwnPropertyNames(fn) includes name and length", function()
  local names = exec_js([[
    function foo() {};
    return Object.getOwnPropertyNames(foo);
  ]])
  local found_name, found_length = false, false
  for i = 1, names.length do
    if names[i] == "name" then
      found_name = true
    end
    if names[i] == "length" then
      found_length = true
    end
  end
  assert(found_name, "expected 'name' in getOwnPropertyNames")
  assert(found_length, "expected 'length' in getOwnPropertyNames")
end)

-- ============================================================================
-- Object.keys (non-enumerable: should NOT include name/length)
-- ============================================================================

it("Object.keys(fn) does not include name or length", function()
  local keys = exec_js([[
    function foo() {};
    return Object.keys(foo);
  ]])
  for i = 1, keys.length do
    assert(keys[i] ~= "name", "Object.keys should not include 'name'")
    assert(keys[i] ~= "length", "Object.keys should not include 'length'")
  end
end)

-- ============================================================================
-- Non-writable: assignment is silently ignored
-- ============================================================================

it("fn.name assignment is ignored (non-writable)", function()
  assert.are.equal(
    "foo",
    eval_js([[
    function foo() {}; foo.name = "bar"; return foo.name;
  ]])
  )
end)

it("fn.length assignment is ignored (non-writable)", function()
  assert.are.equal(
    2,
    eval_js([[
    function foo(a, b) {}; foo.length = 99; return foo.length;
  ]])
  )
end)

-- ============================================================================
-- Arrow functions
-- ============================================================================

it("arrow function hasOwnProperty('name') returns true", function()
  assert.are.equal(true, exec_js([[return (() => {}).hasOwnProperty("name");]]))
end)

it("arrow function hasOwnProperty('length') returns true", function()
  assert.are.equal(true, exec_js([[return ((a, b) => {}).hasOwnProperty("length");]]))
end)

-- ============================================================================
-- Function.prototype
-- ============================================================================

it("Function.prototype.hasOwnProperty('name') returns true", function()
  assert.are.equal(true, eval_js([[Function.prototype.hasOwnProperty("name")]]))
end)

it("Function.prototype.hasOwnProperty('length') returns true", function()
  assert.are.equal(true, eval_js([[Function.prototype.hasOwnProperty("length")]]))
end)

-- ============================================================================
-- Bound functions
-- ============================================================================

it("bound function hasOwnProperty('name') returns true", function()
  assert.are.equal(true, exec_js([[return (function foo() {}).bind(null).hasOwnProperty("name");]]))
end)

it("bound function hasOwnProperty('length') returns true", function()
  assert.are.equal(
    true,
    exec_js([[return (function(a, b, c) {}).bind(null).hasOwnProperty("length");]])
  )
end)
