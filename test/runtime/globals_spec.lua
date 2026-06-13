local R = require("test.helpers.runtime")
local eval_js, exec_js, assert_js = R.eval_js, R.exec_js, R.assert_js

-- ============================================================================
-- NaN global constant
-- ============================================================================

it("NaN is defined", function()
  local val = eval_js("NaN")
  assert(val ~= val, "expected NaN (self-inequality)")
end)

it("NaN !== NaN is true", function()
  assert.are.equal(true, eval_js("NaN !== NaN"))
end)

it("NaN === NaN is false", function()
  assert.are.equal(false, eval_js("NaN === NaN"))
end)

it("typeof NaN is 'number'", function()
  assert.are.equal("number", eval_js("typeof NaN"))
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
  assert.are.equal(false, eval_js("NaN > 0"))
  assert.are.equal(false, eval_js("NaN < 0"))
  assert.are.equal(false, eval_js("NaN >= 0"))
  assert.are.equal(false, eval_js("NaN <= 0"))
end)

-- ============================================================================
-- Infinity global constant
-- ============================================================================

it("Infinity is defined", function()
  local val = eval_js("Infinity")
  assert.are.equal(math.huge, val)
end)

it("typeof Infinity is 'number'", function()
  assert.are.equal("number", eval_js("typeof Infinity"))
end)

it("Infinity + 1 is Infinity", function()
  assert.are.equal(math.huge, eval_js("Infinity + 1"))
end)

it("Infinity * 2 is Infinity", function()
  assert.are.equal(math.huge, eval_js("Infinity * 2"))
end)

it("Infinity + Infinity is Infinity", function()
  assert.are.equal(math.huge, eval_js("Infinity + Infinity"))
end)

it("Infinity === Infinity is true", function()
  assert.are.equal(true, eval_js("Infinity === Infinity"))
end)

it("Infinity > large number", function()
  assert.are.equal(true, eval_js("Infinity > 999999999999"))
end)

it("-Infinity < large negative", function()
  assert.are.equal(true, eval_js("-Infinity < -999999999999"))
end)

it("1 / Infinity is 0", function()
  assert.are.equal(0, eval_js("1 / Infinity"))
end)

-- ============================================================================
-- -Infinity
-- ============================================================================

it("-Infinity is negative infinity", function()
  assert.are.equal(-math.huge, eval_js("-Infinity"))
end)

it("typeof -Infinity is 'number'", function()
  assert.are.equal("number", eval_js("typeof -Infinity"))
end)

it("-Infinity === -Infinity is true", function()
  assert.are.equal(true, eval_js("-Infinity === -Infinity"))
end)

it("Infinity === -Infinity is false", function()
  assert.are.equal(false, eval_js("Infinity === -Infinity"))
end)

it("-Infinity < large negative", function()
  assert.are.equal(true, eval_js("-Infinity < -999999999999"))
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
  assert.are.equal("function", eval_js("typeof isNaN"))
end)

it("isNaN(NaN) is true", function()
  assert.are.equal(true, eval_js("isNaN(NaN)"))
end)

it("isNaN(0/0) is true", function()
  assert.are.equal(true, eval_js("isNaN(0/0)"))
end)

it("isNaN(42) is false", function()
  assert.are.equal(false, eval_js("isNaN(42)"))
end)

it("isNaN(0) is false", function()
  assert.are.equal(false, eval_js("isNaN(0)"))
end)

it("isNaN(Infinity) is false", function()
  assert.are.equal(false, eval_js("isNaN(Infinity)"))
end)

it("isNaN(-Infinity) is false", function()
  assert.are.equal(false, eval_js("isNaN(-Infinity)"))
end)

it("isNaN('hello') is true (coerces to NaN)", function()
  assert.are.equal(true, eval_js("isNaN('hello')"))
end)

it("isNaN('42') is false (coerces to 42)", function()
  assert.are.equal(false, eval_js("isNaN('42')"))
end)

it("isNaN('') is false (coerces to 0)", function()
  assert.are.equal(false, eval_js("isNaN('')"))
end)

it("isNaN(null) is false (coerces to 0)", function()
  assert.are.equal(false, eval_js("isNaN(null)"))
end)

it("isNaN(true) is false (coerces to 1)", function()
  assert.are.equal(false, eval_js("isNaN(true)"))
end)

it("isNaN(false) is false (coerces to 0)", function()
  assert.are.equal(false, eval_js("isNaN(false)"))
end)

it("isNaN(undefined) is true (coerces to NaN)", function()
  assert.are.equal(true, eval_js("isNaN(undefined)"))
end)

it("isNaN('Infinity') is false (StringToNumber → +∞)", function()
  assert.are.equal(false, eval_js("isNaN('Infinity')"))
end)

it("isNaN('+Infinity') is false (StringToNumber → +∞)", function()
  assert.are.equal(false, eval_js("isNaN('+Infinity')"))
end)

it("isNaN('-Infinity') is false (StringToNumber → -∞)", function()
  assert.are.equal(false, eval_js("isNaN('-Infinity')"))
end)

it("isNaN('NaN') is true (StringToNumber → NaN)", function()
  assert.are.equal(true, eval_js("isNaN('NaN')"))
end)

-- ============================================================================
-- isFinite global function
-- ============================================================================

it("typeof isFinite is 'function'", function()
  assert.are.equal("function", eval_js("typeof isFinite"))
end)

it("isFinite(42) is true", function()
  assert.are.equal(true, eval_js("isFinite(42)"))
end)

it("isFinite(0) is true", function()
  assert.are.equal(true, eval_js("isFinite(0)"))
end)

it("isFinite(Infinity) is false", function()
  assert.are.equal(false, eval_js("isFinite(Infinity)"))
end)

it("isFinite(-Infinity) is false", function()
  assert.are.equal(false, eval_js("isFinite(-Infinity)"))
end)

it("isFinite(NaN) is false", function()
  assert.are.equal(false, eval_js("isFinite(NaN)"))
end)

it("isFinite('42') is true (coerces to 42)", function()
  assert.are.equal(true, eval_js("isFinite('42')"))
end)

it("isFinite('hello') is false (coerces to NaN)", function()
  assert.are.equal(false, eval_js("isFinite('hello')"))
end)

it("isFinite('') is true (coerces to 0)", function()
  assert.are.equal(true, eval_js("isFinite('')"))
end)

it("isFinite(null) is true (coerces to 0)", function()
  assert.are.equal(true, eval_js("isFinite(null)"))
end)

it("isFinite(true) is true (coerces to 1)", function()
  assert.are.equal(true, eval_js("isFinite(true)"))
end)

it("isFinite(false) is true (coerces to 0)", function()
  assert.are.equal(true, eval_js("isFinite(false)"))
end)

it("isFinite(undefined) is false (coerces to NaN)", function()
  assert.are.equal(false, eval_js("isFinite(undefined)"))
end)

it("isFinite('Infinity') is false (StringToNumber → +∞)", function()
  assert.are.equal(false, eval_js("isFinite('Infinity')"))
end)

it("isFinite('+Infinity') is false (StringToNumber → +∞)", function()
  assert.are.equal(false, eval_js("isFinite('+Infinity')"))
end)

it("isFinite('-Infinity') is false (StringToNumber → -∞)", function()
  assert.are.equal(false, eval_js("isFinite('-Infinity')"))
end)

it("isFinite('NaN') is false (StringToNumber → NaN)", function()
  assert.are.equal(false, eval_js("isFinite('NaN')"))
end)

-- ============================================================================
-- Shadowing (var/let in functions should shadow the globals)
-- ============================================================================

it("var NaN = 42 in function shadows global NaN", function()
  assert.are.equal(42, eval_js([[(function() { var NaN = 42; return NaN; })()]]))
end)

it("global NaN is unchanged after function-local shadow", function()
  exec_js([[(function() { var NaN = 42; return NaN; })()]])
  local val = eval_js("NaN")
  assert(val ~= val, "global NaN should still be NaN after shadow")
end)

it("var Infinity = 42 in function shadows global Infinity", function()
  assert.are.equal(42, eval_js([[(function() { var Infinity = 42; return Infinity; })()]]))
end)

it("global Infinity is unchanged after function-local shadow", function()
  exec_js([[(function() { var Infinity = 42; return Infinity; })()]])
  assert.are.equal(math.huge, eval_js("Infinity"))
end)

-- ============================================================================
-- NaN/Infinity as property names (should resolve to string keys)
-- ============================================================================

it("NaN as property name", function()
  assert.are.equal("got it", exec_js([[var obj = {}; obj.NaN = 'got it'; return obj.NaN;]]))
end)

it("Infinity as property name", function()
  assert.are.equal("val", exec_js([[var obj = {}; obj.Infinity = 'val'; return obj.Infinity;]]))
end)

-- ============================================================================
-- NaN/Infinity in expressions and return values
-- ============================================================================

it("NaN in array literal", function()
  local arr = eval_js("[NaN, 1, Infinity]")
  assert(arr[1] ~= arr[1], "arr[1] should be NaN")
  assert.are.equal(1, arr[2])
  assert.are.equal(math.huge, arr[3])
end)

it("NaN as function return value", function()
  local val = eval_js([[(function() { return NaN; })()]])
  assert(val ~= val, "returned value should be NaN")
end)

it("Infinity as function return value", function()
  assert.are.equal(math.huge, eval_js([[(function() { return Infinity; })()]]))
end)

it("computed -Infinity via arithmetic", function()
  assert.are.equal(-math.huge, eval_js("-1 / 0"))
end)

it("computed Infinity via arithmetic", function()
  assert.are.equal(math.huge, eval_js("1 / 0"))
end)

-- ============================================================================
-- isNaN/isFinite edge cases with undefined
-- ============================================================================

it("isNaN() with no args is true (undefined → NaN)", function()
  assert.are.equal(true, eval_js("isNaN()"))
end)

it("isFinite() with no args is false (undefined → NaN)", function()
  assert.are.equal(false, eval_js("isFinite()"))
end)

-- ============================================================================
-- parseInt global function
-- ============================================================================

it("typeof parseInt is 'function'", function()
  assert.are.equal("function", eval_js("typeof parseInt"))
end)

it("parseInt('42') is 42", function()
  assert.are.equal(42, eval_js("parseInt('42')"))
end)

it("parseInt('-7') is -7", function()
  assert.are.equal(-7, eval_js("parseInt('-7')"))
end)

it("parseInt('  42') is 42 (leading whitespace)", function()
  assert.are.equal(42, eval_js("parseInt('  42')"))
end)

it("parseInt('FF', 16) is 255", function()
  assert.are.equal(255, eval_js("parseInt('FF', 16)"))
end)

it("parseInt('10', 2) is 2", function()
  assert.are.equal(2, eval_js("parseInt('10', 2)"))
end)

it("parseInt('10', 8) is 8", function()
  assert.are.equal(8, eval_js("parseInt('10', 8)"))
end)

it("parseInt('0xFF') is 255 (auto-hex)", function()
  assert.are.equal(255, eval_js("parseInt('0xFF')"))
end)

it("parseInt('0X1a') is 26 (case-insensitive hex)", function()
  assert.are.equal(26, eval_js("parseInt('0X1a')"))
end)

it("parseInt('0x10', 10) is 0 (prefix not stripped for radix 10)", function()
  assert.are.equal(0, eval_js("parseInt('0x10', 10)"))
end)

it("parseInt('123abc') is 123 (trailing junk)", function()
  assert.are.equal(123, eval_js("parseInt('123abc')"))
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
  assert.are.equal(0, eval_js("parseInt('0', 0)"))
end)

it("parseInt('10', 16.5) is 16 (non-integer radix uses ToInt32)", function()
  assert.are.equal(16, eval_js("parseInt('10', 16.5)"))
end)

it("parseInt('10', Infinity) is 10 (Infinity radix treated as no radix)", function()
  assert.are.equal(10, eval_js("parseInt('10', Infinity)"))
end)

it("parseInt('10', NaN) is 10 (NaN radix treated as no radix)", function()
  assert.are.equal(10, eval_js("parseInt('10', NaN)"))
end)

it("parseInt('10', -0.5) is 10 (#1088 truncate toward zero)", function()
  assert.are.equal(10, eval_js("parseInt('10', -0.5)"))
end)

it("parseInt('10', 0.5) is 10 (#1088)", function()
  assert.are.equal(10, eval_js("parseInt('10', 0.5)"))
end)

it("parseInt('10', -0.9) is 10 (#1088)", function()
  assert.are.equal(10, eval_js("parseInt('10', -0.9)"))
end)

-- ============================================================================
-- parseFloat global function
-- ============================================================================

it("typeof parseFloat is 'function'", function()
  assert.are.equal("function", eval_js("typeof parseFloat"))
end)

it("parseFloat('3.14') is 3.14", function()
  assert.are.equal(3.14, eval_js("parseFloat('3.14')"))
end)

it("parseFloat('-7.5') is -7.5", function()
  assert.are.equal(-7.5, eval_js("parseFloat('-7.5')"))
end)

it("parseFloat('.5') is 0.5", function()
  assert.are.equal(0.5, eval_js("parseFloat('.5')"))
end)

it("parseFloat('3.') is 3", function()
  assert.are.equal(3, eval_js("parseFloat('3.')"))
end)

it("parseFloat('3e2') is 300", function()
  assert.are.equal(300, eval_js("parseFloat('3e2')"))
end)

it("parseFloat('3.14e-1') is 0.314", function()
  assert.are.equal(0.314, eval_js("parseFloat('3.14e-1')"))
end)

it("parseFloat('  3.14abc') is 3.14 (whitespace + junk)", function()
  assert.are.equal(3.14, eval_js("parseFloat('  3.14abc')"))
end)

it("parseFloat('3.14abc') is 3.14 (trailing junk)", function()
  assert.are.equal(3.14, eval_js("parseFloat('3.14abc')"))
end)

it("parseFloat('0xFF') is 0 (stops at x)", function()
  assert.are.equal(0, eval_js("parseFloat('0xFF')"))
end)

it("parseFloat('Infinity') is Infinity", function()
  assert.are.equal(math.huge, eval_js("parseFloat('Infinity')"))
end)

it("parseFloat('-Infinity') is -Infinity", function()
  assert.are.equal(-math.huge, eval_js("parseFloat('-Infinity')"))
end)

it("parseFloat('+Infinity') is Infinity", function()
  assert.are.equal(math.huge, eval_js("parseFloat('+Infinity')"))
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
  assert.are.equal("object", eval_js("typeof globalThis"))
end)

it("globalThis is the same object as sloppy-mode this", function()
  assert.are.equal(true, eval_js("globalThis === (function() { return this; })()"))
end)

it("globalThis is the same object as .call(null) this", function()
  assert.are.equal(true, eval_js("globalThis === (function() { return this; }).call(null)"))
end)

-- ============================================================================
-- escape global function
-- ============================================================================

it("typeof escape is 'function'", function()
  assert.are.equal("function", eval_js("typeof escape"))
end)

it("escape with ASCII alphanumeric passes through", function()
  assert_js("escape('abc123')", "abc123")
end)

it("escape with unescaped special chars passes through", function()
  assert_js("escape('hello_world')", "hello_world")
end)

it("escape with @*+-./ passes through", function()
  assert_js("escape('@*+-./')", "@*+-./")
end)

it("escape with space encodes as %XX", function()
  assert_js("escape(' ')", "%20")
end)

it("escape with tilde encodes as %XX", function()
  assert_js("escape('~')", "%7E")
end)

it("escape with non-ASCII encodes as %uXXXX", function()
  assert_js("escape('\\u0100')", "%u0100")
end)

it("escape with U+00E9 (multi-byte UTF-8, cp < 256) encodes as %XX", function()
  assert_js("escape(String.fromCharCode(0xE9))", "%E9")
end)

it("escape with no args returns 'undefined'", function()
  assert_js("escape()", "undefined")
end)

it("escape with number coerces to string", function()
  assert_js("escape(42)", "42")
end)

-- ============================================================================
-- unescape global function
-- ============================================================================

it("typeof unescape is 'function'", function()
  assert.are.equal("function", eval_js("typeof unescape"))
end)

it("unescape with plain string passes through", function()
  assert_js("unescape('hello')", "hello")
end)

it("unescape decodes %XX", function()
  assert_js("unescape('%20')", " ")
end)

it("unescape decodes %uXXXX", function()
  assert_js("unescape('%u0100')", "\xc4\x80")
end)

it("unescape with invalid hex passes % through", function()
  assert_js("unescape('%GG')", "%GG")
end)

it("unescape with incomplete %u passes through", function()
  assert_js("unescape('%u0')", "%u0")
end)

it("escape/unescape roundtrip", function()
  assert_js("unescape(escape('hello world'))", "hello world")
end)

it("unescape with no args returns 'undefined'", function()
  assert_js("unescape()", "undefined")
end)
