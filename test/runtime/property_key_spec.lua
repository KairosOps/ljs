-- Tests for ToPropertyKey conversion in computed property access per ECMA-262 §7.1.20.
-- Exercise _ljs_index through JS computed property access (o[key]).
--
-- All assertions reflect correct JS behavior per the spec.
-- Tests are NOT shaped around the current implementation.

local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- ToPropertyKey via ToPrimitive(key, "string") then ToString
-- ============================================================================

it("object key with toString returning string is converted", function()
  local result = exec_js([[
    var o = {};
    var key = { toString: function() { return "hello"; } };
    o[key] = 42;
    return o["hello"];
  ]])
  assert.are.equal(42, result)
end)

it("ToPropertyKey uses string hint: toString called before valueOf", function()
  local result = exec_js([[
    var called = "";
    var o = {};
    var key = {
      toString: function() { called = called + "S"; return "x"; },
      valueOf:  function() { called = called + "V"; return "y"; }
    };
    o[key] = 99;
    return { val: o["x"], order: called };
  ]])
  assert.are.equal(99, result.val)
  assert.are.equal("S", result.order, "toString should be called before valueOf (string hint)")
end)

it("ToPropertyKey falls through to valueOf when toString returns object", function()
  local result = exec_js([[
    var o = {};
    var key = {
      toString: function() { return {}; },
      valueOf:  function() { return "fallback"; }
    };
    o[key] = 77;
    return o["fallback"];
  ]])
  assert.are.equal(77, result)
end)

it("ToPropertyKey handles toString returning a number", function()
  local result = exec_js([[
    var o = [];
    var key = { toString: function() { return 2; } };
    o[key] = "three";
    return o[2];
  ]])
  assert.are.equal("three", result)
end)

-- ============================================================================
-- Error propagation
-- ============================================================================

it("ToPropertyKey error propagation: toString that throws", function()
  local ok, err = pcall(exec_js, [[
    var o = {};
    var key = { toString: function() { throw "boom"; } };
    o[key];
  ]])
  assert.is_false(ok)
  assert.is_not_nil(err)
end)
