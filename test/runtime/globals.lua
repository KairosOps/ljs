local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- NaN global constant
-- ============================================================================

it("NaN is defined", function()
  local val = eval_js("NaN")
  assert(val ~= val, "expected NaN (self-inequality)")
end)

it("NaN !== NaN is true", function()
  assert_eq(eval_js("NaN !== NaN"), true)
end)

it("NaN === NaN is false", function()
  assert_eq(eval_js("NaN === NaN"), false)
end)

it("typeof NaN is 'number'", function()
  assert_eq(eval_js("typeof NaN"), "number")
end)

it("NaN + 1 is NaN", function()
  local r = eval_js("NaN + 1")
  assert(r ~= r, "NaN + 1 should be NaN")
end)

it("NaN * 0 is NaN", function()
  local r = eval_js("NaN * 0")
  assert(r ~= r, "NaN * 0 should be NaN")
end)

it("NaN comparisons all false", function()
  assert_eq(eval_js("NaN > 0"), false)
  assert_eq(eval_js("NaN < 0"), false)
  assert_eq(eval_js("NaN >= 0"), false)
  assert_eq(eval_js("NaN <= 0"), false)
end)

-- ============================================================================
-- Infinity global constant
-- ============================================================================

it("Infinity is defined", function()
  local val = eval_js("Infinity")
  assert_eq(val, math.huge)
end)

it("typeof Infinity is 'number'", function()
  assert_eq(eval_js("typeof Infinity"), "number")
end)

it("Infinity + 1 is Infinity", function()
  assert_eq(eval_js("Infinity + 1"), math.huge)
end)

it("Infinity * 2 is Infinity", function()
  assert_eq(eval_js("Infinity * 2"), math.huge)
end)

it("Infinity + Infinity is Infinity", function()
  assert_eq(eval_js("Infinity + Infinity"), math.huge)
end)

it("Infinity === Infinity is true", function()
  assert_eq(eval_js("Infinity === Infinity"), true)
end)

it("Infinity > large number", function()
  assert_eq(eval_js("Infinity > 999999999999"), true)
end)

it("-Infinity < large negative", function()
  assert_eq(eval_js("-Infinity < -999999999999"), true)
end)

it("1 / Infinity is 0", function()
  assert_eq(eval_js("1 / Infinity"), 0)
end)

-- ============================================================================
-- -Infinity
-- ============================================================================

it("-Infinity is negative infinity", function()
  assert_eq(eval_js("-Infinity"), -math.huge)
end)

it("typeof -Infinity is 'number'", function()
  assert_eq(eval_js("typeof -Infinity"), "number")
end)

it("-Infinity === -Infinity is true", function()
  assert_eq(eval_js("-Infinity === -Infinity"), true)
end)

it("Infinity === -Infinity is false", function()
  assert_eq(eval_js("Infinity === -Infinity"), false)
end)

it("-Infinity < large negative", function()
  assert_eq(eval_js("-Infinity < -999999999999"), true)
end)

it("Infinity - Infinity is NaN", function()
  local r = eval_js("Infinity - Infinity")
  assert(r ~= r, "Infinity - Infinity should be NaN")
end)

it("-Infinity + Infinity is NaN", function()
  local r = eval_js("-Infinity + Infinity")
  assert(r ~= r, "-Infinity + Infinity should be NaN")
end)

it("0 * Infinity is NaN", function()
  local r = eval_js("0 * Infinity")
  assert(r ~= r, "0 * Infinity should be NaN")
end)

-- ============================================================================
-- isNaN global function
-- ============================================================================

it("typeof isNaN is 'function'", function()
  assert_eq(eval_js("typeof isNaN"), "function")
end)

it("isNaN(NaN) is true", function()
  assert_eq(eval_js("isNaN(NaN)"), true)
end)

it("isNaN(0/0) is true", function()
  assert_eq(eval_js("isNaN(0/0)"), true)
end)

it("isNaN(42) is false", function()
  assert_eq(eval_js("isNaN(42)"), false)
end)

it("isNaN(0) is false", function()
  assert_eq(eval_js("isNaN(0)"), false)
end)

it("isNaN(Infinity) is false", function()
  assert_eq(eval_js("isNaN(Infinity)"), false)
end)

it("isNaN(-Infinity) is false", function()
  assert_eq(eval_js("isNaN(-Infinity)"), false)
end)

it("isNaN('hello') is true (coerces to NaN)", function()
  assert_eq(eval_js("isNaN('hello')"), true)
end)

it("isNaN('42') is false (coerces to 42)", function()
  assert_eq(eval_js("isNaN('42')"), false)
end)

it("isNaN('') is false (coerces to 0)", function()
  assert_eq(eval_js("isNaN('')"), false)
end)

it("isNaN(null) is false (coerces to 0)", function()
  assert_eq(eval_js("isNaN(null)"), false)
end)

it("isNaN(true) is false (coerces to 1)", function()
  assert_eq(eval_js("isNaN(true)"), false)
end)

it("isNaN(false) is false (coerces to 0)", function()
  assert_eq(eval_js("isNaN(false)"), false)
end)

it("isNaN(undefined) is true (coerces to NaN)", function()
  assert_eq(eval_js("isNaN(undefined)"), true)
end)

it("isNaN('Infinity') is false (StringToNumber → +∞)", function()
  assert_eq(eval_js("isNaN('Infinity')"), false)
end)

it("isNaN('+Infinity') is false (StringToNumber → +∞)", function()
  assert_eq(eval_js("isNaN('+Infinity')"), false)
end)

it("isNaN('-Infinity') is false (StringToNumber → -∞)", function()
  assert_eq(eval_js("isNaN('-Infinity')"), false)
end)

it("isNaN('NaN') is true (StringToNumber → NaN)", function()
  assert_eq(eval_js("isNaN('NaN')"), true)
end)

-- ============================================================================
-- isFinite global function
-- ============================================================================

it("typeof isFinite is 'function'", function()
  assert_eq(eval_js("typeof isFinite"), "function")
end)

it("isFinite(42) is true", function()
  assert_eq(eval_js("isFinite(42)"), true)
end)

it("isFinite(0) is true", function()
  assert_eq(eval_js("isFinite(0)"), true)
end)

it("isFinite(Infinity) is false", function()
  assert_eq(eval_js("isFinite(Infinity)"), false)
end)

it("isFinite(-Infinity) is false", function()
  assert_eq(eval_js("isFinite(-Infinity)"), false)
end)

it("isFinite(NaN) is false", function()
  assert_eq(eval_js("isFinite(NaN)"), false)
end)

it("isFinite('42') is true (coerces to 42)", function()
  assert_eq(eval_js("isFinite('42')"), true)
end)

it("isFinite('hello') is false (coerces to NaN)", function()
  assert_eq(eval_js("isFinite('hello')"), false)
end)

it("isFinite('') is true (coerces to 0)", function()
  assert_eq(eval_js("isFinite('')"), true)
end)

it("isFinite(null) is true (coerces to 0)", function()
  assert_eq(eval_js("isFinite(null)"), true)
end)

it("isFinite(true) is true (coerces to 1)", function()
  assert_eq(eval_js("isFinite(true)"), true)
end)

it("isFinite(false) is true (coerces to 0)", function()
  assert_eq(eval_js("isFinite(false)"), true)
end)

it("isFinite(undefined) is false (coerces to NaN)", function()
  assert_eq(eval_js("isFinite(undefined)"), false)
end)

it("isFinite('Infinity') is false (StringToNumber → +∞)", function()
  assert_eq(eval_js("isFinite('Infinity')"), false)
end)

it("isFinite('+Infinity') is false (StringToNumber → +∞)", function()
  assert_eq(eval_js("isFinite('+Infinity')"), false)
end)

it("isFinite('-Infinity') is false (StringToNumber → -∞)", function()
  assert_eq(eval_js("isFinite('-Infinity')"), false)
end)

it("isFinite('NaN') is false (StringToNumber → NaN)", function()
  assert_eq(eval_js("isFinite('NaN')"), false)
end)

-- ============================================================================
-- Shadowing (var/let in functions should shadow the globals)
-- ============================================================================

it("var NaN = 42 in function shadows global NaN", function()
  assert_eq(eval_js([[(function() { var NaN = 42; return NaN; })()]]), 42)
end)

it("global NaN is unchanged after function-local shadow", function()
  exec_js([[(function() { var NaN = 42; return NaN; })()]])
  local val = eval_js("NaN")
  assert(val ~= val, "global NaN should still be NaN after shadow")
end)

it("var Infinity = 42 in function shadows global Infinity", function()
  assert_eq(eval_js([[(function() { var Infinity = 42; return Infinity; })()]]), 42)
end)

it("global Infinity is unchanged after function-local shadow", function()
  exec_js([[(function() { var Infinity = 42; return Infinity; })()]])
  assert_eq(eval_js("Infinity"), math.huge)
end)

-- ============================================================================
-- NaN/Infinity as property names (should resolve to string keys)
-- ============================================================================

it("NaN as property name", function()
  assert_eq(exec_js([[var obj = {}; obj.NaN = 'got it'; return obj.NaN;]]), "got it")
end)

it("Infinity as property name", function()
  assert_eq(exec_js([[var obj = {}; obj.Infinity = 'val'; return obj.Infinity;]]), "val")
end)

-- ============================================================================
-- NaN/Infinity in expressions and return values
-- ============================================================================

it("NaN in array literal", function()
  local arr = eval_js("[NaN, 1, Infinity]")
  assert(arr[1] ~= arr[1], "arr[1] should be NaN")
  assert_eq(arr[2], 1)
  assert_eq(arr[3], math.huge)
end)

it("NaN as function return value", function()
  local val = eval_js([[(function() { return NaN; })()]])
  assert(val ~= val, "returned value should be NaN")
end)

it("Infinity as function return value", function()
  assert_eq(eval_js([[(function() { return Infinity; })()]]), math.huge)
end)

it("computed -Infinity via arithmetic", function()
  assert_eq(eval_js("-1 / 0"), -math.huge)
end)

it("computed Infinity via arithmetic", function()
  assert_eq(eval_js("1 / 0"), math.huge)
end)

-- ============================================================================
-- isNaN/isFinite edge cases with undefined
-- ============================================================================

it("isNaN() with no args is true (undefined → NaN)", function()
  assert_eq(eval_js("isNaN()"), true)
end)

it("isFinite() with no args is false (undefined → NaN)", function()
  assert_eq(eval_js("isFinite()"), false)
end)

-- ============================================================================
-- parseInt global function
-- ============================================================================

it("typeof parseInt is 'function'", function()
  assert_eq(eval_js("typeof parseInt"), "function")
end)

it("parseInt('42') is 42", function()
  assert_eq(eval_js("parseInt('42')"), 42)
end)

it("parseInt('-7') is -7", function()
  assert_eq(eval_js("parseInt('-7')"), -7)
end)

it("parseInt('  42') is 42 (leading whitespace)", function()
  assert_eq(eval_js("parseInt('  42')"), 42)
end)

it("parseInt('FF', 16) is 255", function()
  assert_eq(eval_js("parseInt('FF', 16)"), 255)
end)

it("parseInt('10', 2) is 2", function()
  assert_eq(eval_js("parseInt('10', 2)"), 2)
end)

it("parseInt('10', 8) is 8", function()
  assert_eq(eval_js("parseInt('10', 8)"), 8)
end)

it("parseInt('0xFF') is 255 (auto-hex)", function()
  assert_eq(eval_js("parseInt('0xFF')"), 255)
end)

it("parseInt('0X1a') is 26 (case-insensitive hex)", function()
  assert_eq(eval_js("parseInt('0X1a')"), 26)
end)

it("parseInt('0x10', 10) is 0 (prefix not stripped for radix 10)", function()
  assert_eq(eval_js("parseInt('0x10', 10)"), 0)
end)

it("parseInt('123abc') is 123 (trailing junk)", function()
  assert_eq(eval_js("parseInt('123abc')"), 123)
end)

it("parseInt('') is NaN", function()
  local r = eval_js("parseInt('')")
  assert(r ~= r, "parseInt('') should be NaN")
end)

it("parseInt('abc') is NaN", function()
  local r = eval_js("parseInt('abc')")
  assert(r ~= r, "parseInt('abc') should be NaN")
end)

it("parseInt('2', 1) is NaN (radix too low)", function()
  local r = eval_js("parseInt('2', 1)")
  assert(r ~= r, "parseInt('2', 1) should be NaN")
end)

it("parseInt('2', 37) is NaN (radix too high)", function()
  local r = eval_js("parseInt('2', 37)")
  assert(r ~= r, "parseInt('2', 37) should be NaN")
end)

it("parseInt('0x') is NaN (prefix with no digits)", function()
  local r = eval_js("parseInt('0x')")
  assert(r ~= r, "parseInt('0x') should be NaN")
end)

it("parseInt('0', 0) is 0", function()
  assert_eq(eval_js("parseInt('0', 0)"), 0)
end)

it("parseInt('10', 16.5) is 16 (non-integer radix uses ToInt32)", function()
  assert_eq(eval_js("parseInt('10', 16.5)"), 16)
end)

it("parseInt('10', Infinity) is 10 (Infinity radix treated as no radix)", function()
  assert_eq(eval_js("parseInt('10', Infinity)"), 10)
end)

it("parseInt('10', NaN) is 10 (NaN radix treated as no radix)", function()
  assert_eq(eval_js("parseInt('10', NaN)"), 10)
end)

-- ============================================================================
-- parseFloat global function
-- ============================================================================

it("typeof parseFloat is 'function'", function()
  assert_eq(eval_js("typeof parseFloat"), "function")
end)

it("parseFloat('3.14') is 3.14", function()
  assert_eq(eval_js("parseFloat('3.14')"), 3.14)
end)

it("parseFloat('-7.5') is -7.5", function()
  assert_eq(eval_js("parseFloat('-7.5')"), -7.5)
end)

it("parseFloat('.5') is 0.5", function()
  assert_eq(eval_js("parseFloat('.5')"), 0.5)
end)

it("parseFloat('3.') is 3", function()
  assert_eq(eval_js("parseFloat('3.')"), 3)
end)

it("parseFloat('3e2') is 300", function()
  assert_eq(eval_js("parseFloat('3e2')"), 300)
end)

it("parseFloat('3.14e-1') is 0.314", function()
  assert_eq(eval_js("parseFloat('3.14e-1')"), 0.314)
end)

it("parseFloat('  3.14abc') is 3.14 (whitespace + junk)", function()
  assert_eq(eval_js("parseFloat('  3.14abc')"), 3.14)
end)

it("parseFloat('3.14abc') is 3.14 (trailing junk)", function()
  assert_eq(eval_js("parseFloat('3.14abc')"), 3.14)
end)

it("parseFloat('0xFF') is 0 (stops at x)", function()
  assert_eq(eval_js("parseFloat('0xFF')"), 0)
end)

it("parseFloat('Infinity') is Infinity", function()
  assert_eq(eval_js("parseFloat('Infinity')"), math.huge)
end)

it("parseFloat('-Infinity') is -Infinity", function()
  assert_eq(eval_js("parseFloat('-Infinity')"), -math.huge)
end)

it("parseFloat('+Infinity') is Infinity", function()
  assert_eq(eval_js("parseFloat('+Infinity')"), math.huge)
end)

it("parseFloat('') is NaN", function()
  local r = eval_js("parseFloat('')")
  assert(r ~= r, "parseFloat('') should be NaN")
end)

it("parseFloat('abc') is NaN", function()
  local r = eval_js("parseFloat('abc')")
  assert(r ~= r, "parseFloat('abc') should be NaN")
end)

-- ============================================================================
-- globalThis
-- ============================================================================

it("typeof globalThis is 'object'", function()
  assert_eq(eval_js("typeof globalThis"), "object")
end)

it("globalThis is the same object as sloppy-mode this", function()
  assert_eq(eval_js("globalThis === (function() { return this; })()"), true)
end)

it("globalThis is the same object as .call(null) this", function()
  assert_eq(eval_js("globalThis === (function() { return this; }).call(null)"), true)
end)
