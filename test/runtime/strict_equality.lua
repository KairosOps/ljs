local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- §7.2.14 IsStrictlyEqual — full spec coverage
-- ============================================================================

-- ============================================================================
-- Same value (identity)
-- ============================================================================

it("number === same number", function()
  assert.are.equal(true, eval_js("1 === 1"))
end)

it("string === same string", function()
  assert.are.equal(true, eval_js('("abc" === "abc")'))
end)

it("boolean === same boolean", function()
  assert.are.equal(true, eval_js("true === true"))
end)

it("object identity", function()
  assert.are.equal(false, eval_js("({}) === ({})"))
end)

it("same object is === itself", function()
  assert.are.equal(true, eval_js("(function(){ var o = {}; return o === o; })()"))
end)

-- ============================================================================
-- Different types → false (no coercion)
-- ============================================================================

it("number === string → false", function()
  assert.are.equal(false, eval_js("1 === '1'"))
end)

it("boolean === number → false", function()
  assert.are.equal(false, eval_js("true === 1"))
end)

it("null === undefined → false", function()
  assert.are.equal(false, eval_js("null === undefined"))
end)

-- ============================================================================
-- nil/_ljs_undefined cross-case (the Phase 2 fix)
-- ============================================================================

it("undefined === undefined (both sentinel)", function()
  assert.are.equal(true, eval_js("undefined === undefined"))
end)

it("undefined === undefined (one nil from missing arg)", function()
  assert.are.equal(true, eval_js("(function(a){ return a === undefined; })()"))
end)

it("null === null", function()
  assert.are.equal(true, eval_js("null === null"))
end)

-- ============================================================================
-- NaN and ±0
-- ============================================================================

it("NaN === NaN → false", function()
  assert.are.equal(false, eval_js("NaN === NaN"))
end)

it("+0 === -0 → true", function()
  assert.are.equal(true, eval_js("+0 === -0"))
end)

-- ============================================================================
-- !== (strict inequality)
-- ============================================================================

it("undefined !== undefined → false", function()
  assert.are.equal(false, eval_js("undefined !== undefined"))
end)

it("undefined !== null → true", function()
  assert.are.equal(true, eval_js("undefined !== null"))
end)

it("NaN !== NaN → true", function()
  assert.are.equal(true, eval_js("NaN !== NaN"))
end)

-- ============================================================================
-- Object.is (SameValue, not SameValueNonNumber/IsStrictlyEqual)
-- ============================================================================

it("Object.is(NaN, NaN) → true", function()
  assert.are.equal(true, eval_js("Object.is(NaN, NaN)"))
end)

it("Object.is(+0, -0) → false", function()
  assert.are.equal(false, eval_js("Object.is(+0, -0)"))
end)

it("Object.is(0, 0) → true", function()
  assert.are.equal(true, eval_js("Object.is(0, 0)"))
end)

it("Object.is(undefined, undefined) → true", function()
  assert.are.equal(true, eval_js("Object.is(undefined, undefined)"))
end)

it("Object.is with nil/sentinel cross-case", function()
  assert.are.equal(true, eval_js("(function(a){ return Object.is(a, undefined); })()"))
end)

it("Object.is(null, undefined) → false", function()
  assert.are.equal(false, eval_js("Object.is(null, undefined)"))
end)

-- ============================================================================
-- _ljs_same_value_zero (used by Array.prototype.includes)
-- ============================================================================

it("[1,,3].includes(undefined) treats holes as undefined", function()
  assert.are.equal(true, eval_js("[1,,3].includes(undefined)"))
end)

it("[undefined].includes(undefined)", function()
  assert.are.equal(true, eval_js("[undefined].includes(undefined)"))
end)
