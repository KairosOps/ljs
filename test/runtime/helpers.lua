-- Direct tests for preamble helpers _ljs_to_number and _ljs_to_boolean.
-- Tests spec compliance for:
--   _ljs_to_number  → ECMA-262 §7.1.4 ToNumber
--   _ljs_to_boolean → ECMA-262 §7.1.2 ToBoolean
--
-- Helpers are tested through their natural JS consumers:
--   _ljs_to_number  via Number(x), isNaN(x), isFinite(x)
--   _ljs_to_boolean via Boolean(x)
--
-- All assertions reflect correct JS behavior per the spec.
-- Tests are NOT shaped around the current implementation — if something fails,
-- it's a bug in the helper, not a bug in the test.

local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

local function is_nan(x)
  return type(x) == "number" and x ~= x
end

local function assert_nan(js_expr, msg)
  local val = eval_js(js_expr)
  assert(is_nan(val), msg or (js_expr .. " should be NaN, got " .. tostring(val)))
end

-- ============================================================================
-- _ljs_to_number — ToNumber (§7.1.4)
-- ============================================================================

-- Step 1: Number → Number (identity)
it("ToNumber: number identity — 42, 0, -1, 3.14, 1e10", function()
  assert.are.equal(42, eval_js("Number(42)"))
  assert.are.equal(0, eval_js("Number(0)"))
  assert.are.equal(-1, eval_js("Number(-1)"))
  assert.are.equal(3.14, eval_js("Number(3.14)"))
  assert.are.equal(1e10, eval_js("Number(1e10)"))
end)

-- Step 1: NaN → NaN (identity, per spec)
it("ToNumber: NaN returns NaN", function()
  assert_nan("Number(NaN)")
end)

-- Step 1: Infinity → Infinity (identity)
it("ToNumber: Infinity returns Infinity", function()
  assert.are.equal(math.huge, eval_js("Number(Infinity)"))
  assert.are.equal(-math.huge, eval_js("Number(-Infinity)"))
end)

-- Step 1: -0 → -0 (identity)
it("ToNumber: -0 returns -0", function()
  local val = eval_js("Number(-0)")
  assert.are.equal(0, val)
  assert(1 / val == -math.huge, "-0 should give -Infinity on division, got " .. tostring(1 / val))
end)

-- Step 3: undefined → NaN
it("ToNumber: undefined returns NaN", function()
  assert_nan("Number(undefined)")
end)

-- Step 4: null → +0
it("ToNumber: null returns +0", function()
  assert.are.equal(0, eval_js("Number(null)"))
end)

-- Step 4: false → +0
it("ToNumber: false returns +0", function()
  assert.are.equal(0, eval_js("Number(false)"))
end)

-- Step 5: true → 1
it("ToNumber: true returns 1", function()
  assert.are.equal(1, eval_js("Number(true)"))
end)

-- Step 6 / §7.1.4.1: StringToNumber — empty and whitespace-only strings → +0
it("ToNumber: empty string returns +0", function()
  assert.are.equal(0, eval_js('Number("")'))
end)

it("ToNumber: single space returns +0", function()
  assert.are.equal(0, eval_js("Number(' ')"))
end)

it("ToNumber: tab+newline returns +0 (whitespace-only)", function()
  assert.are.equal(0, eval_js('Number("\\t\\n")'))
end)

it("ToNumber: multiple spaces returns +0", function()
  assert.are.equal(0, eval_js("Number('   ')"))
end)

-- §7.1.4.1: basic decimal numeric strings
it("ToNumber: '42' returns 42", function()
  assert.are.equal(42, eval_js("Number('42')"))
end)

it("ToNumber: '0' returns 0", function()
  assert.are.equal(0, eval_js("Number('0')"))
end)

it("ToNumber: '3.14' returns 3.14", function()
  assert.are.equal(3.14, eval_js("Number('3.14')"))
end)

it("ToNumber: '.5' returns 0.5", function()
  assert.are.equal(0.5, eval_js("Number('.5')"))
end)

it("ToNumber: '0.0' returns 0", function()
  assert.are.equal(0, eval_js("Number('0.0')"))
end)

-- §7.1.4.1: signed strings (+/- prefix)
it("ToNumber: '+42' returns 42", function()
  assert.are.equal(42, eval_js("Number('+42')"))
end)

it("ToNumber: '-42' returns -42", function()
  assert.are.equal(-42, eval_js("Number('-42')"))
end)

it("ToNumber: '+0' returns +0", function()
  assert.are.equal(0, eval_js("Number('+0')"))
end)

it("ToNumber: '-0' returns -0", function()
  local val = eval_js("Number('-0')")
  assert.are.equal(0, val)
  assert(1 / val == -math.huge, "'-0' should give -Infinity on division")
end)

-- §7.1.4.1: exponents
it("ToNumber: '1e3' returns 1000", function()
  assert.are.equal(1000, eval_js("Number('1e3')"))
end)

it("ToNumber: '1E3' returns 1000 (uppercase E)", function()
  assert.are.equal(1000, eval_js("Number('1E3')"))
end)

it("ToNumber: '1.5e-2' returns 0.015", function()
  assert.are.equal(0.015, eval_js("Number('1.5e-2')"))
end)

it("ToNumber: '2E+4' returns 20000", function()
  assert.are.equal(20000, eval_js("Number('2E+4')"))
end)

it("ToNumber: '.1e1' returns 1", function()
  assert.are.equal(1, eval_js("Number('.1e1')"))
end)

-- §7.1.4.1: leading zeros (valid per spec — not treated as octal in StringNumericLiteral)
it("ToNumber: '007' returns 7 (leading zeros are decimal)", function()
  assert.are.equal(7, eval_js("Number('007')"))
end)

it("ToNumber: '00.5' returns 0.5 (leading zeros decimal)", function()
  assert.are.equal(0.5, eval_js("Number('00.5')"))
end)

-- §7.1.4.1: Infinity strings
it("ToNumber: 'Infinity' returns +Infinity", function()
  assert.are.equal(math.huge, eval_js("Number('Infinity')"))
end)

it("ToNumber: '+Infinity' returns +Infinity", function()
  assert.are.equal(math.huge, eval_js("Number('+Infinity')"))
end)

it("ToNumber: '-Infinity' returns -Infinity", function()
  assert.are.equal(-math.huge, eval_js("Number('-Infinity')"))
end)

-- §7.1.4.1: NonDecimalIntegerLiteral — hex, octal, binary
it("ToNumber: '0x1F' returns 31 (hex)", function()
  assert.are.equal(31, eval_js("Number('0x1F')"))
end)

it("ToNumber: '0xFF' returns 255 (hex)", function()
  assert.are.equal(255, eval_js("Number('0xFF')"))
end)

it("ToNumber: '0XAB' returns 171 (uppercase hex)", function()
  assert.are.equal(171, eval_js("Number('0XAB')"))
end)

it("ToNumber: '0o17' returns 15 (octal)", function()
  assert.are.equal(15, eval_js("Number('0o17')"))
end)

it("ToNumber: '0O77' returns 63 (uppercase octal)", function()
  assert.are.equal(63, eval_js("Number('0O77')"))
end)

it("ToNumber: '0b1010' returns 10 (binary)", function()
  assert.are.equal(10, eval_js("Number('0b1010')"))
end)

it("ToNumber: '0B110' returns 6 (uppercase binary)", function()
  assert.are.equal(6, eval_js("Number('0B110')"))
end)

it("ToNumber: '0o0' returns 0 (octal zero)", function()
  assert.are.equal(0, eval_js("Number('0o0')"))
end)

it("ToNumber: '0b0' returns 0 (binary zero)", function()
  assert.are.equal(0, eval_js("Number('0b0')"))
end)

it("ToNumber: '0o01' returns 1 (leading zero octal)", function()
  assert.are.equal(1, eval_js("Number('0o01')"))
end)

it("ToNumber: '0b0010' returns 2 (leading zeros binary)", function()
  assert.are.equal(2, eval_js("Number('0b0010')"))
end)

it("ToNumber: '0o' returns NaN (empty octal)", function()
  assert_nan("Number('0o')")
end)

it("ToNumber: '0b' returns NaN (empty binary)", function()
  assert_nan("Number('0b')")
end)

it("ToNumber: '0o89' returns NaN (invalid octal digit)", function()
  assert_nan("Number('0o89')")
end)

it("ToNumber: '0b12' returns NaN (invalid binary digit)", function()
  assert_nan("Number('0b12')")
end)

it("ToNumber: '0x' returns NaN (empty hex)", function()
  assert_nan("Number('0x')")
end)

it("ToNumber: '+0x1F' returns NaN (signed hex not allowed)", function()
  assert_nan("Number('+0x1F')")
end)

it("ToNumber: '-0o17' returns NaN (signed octal not allowed)", function()
  assert_nan("Number('-0o17')")
end)

it("ToNumber: '+0b1010' returns NaN (signed binary not allowed)", function()
  assert_nan("Number('+0b1010')")
end)

it("ToNumber: '0o1_7' returns NaN (separators not in StringToNumber)", function()
  assert_nan("Number('0o1_7')")
end)

it("ToNumber: '0b1_0' returns NaN (separators not in StringToNumber)", function()
  assert_nan("Number('0b1_0')")
end)

it("ToNumber: '0x1_F' returns NaN (separators not in StringToNumber)", function()
  assert_nan("Number('0x1_F')")
end)

-- §7.1.4.1: whitespace-padded numeric strings (spec: trim before parse)
it("ToNumber: '  42  ' returns 42 (whitespace-padded)", function()
  assert.are.equal(42, eval_js("Number('  42  ')"))
end)

it("ToNumber: '  3.14  ' returns 3.14 (whitespace-padded float)", function()
  assert.are.equal(3.14, eval_js("Number('  3.14  ')"))
end)

it("ToNumber: '  Infinity  ' returns Infinity (whitespace-padded)", function()
  assert.are.equal(math.huge, eval_js("Number('  Infinity  ')"))
end)

it("ToNumber: '  -Infinity  ' returns -Infinity (whitespace-padded)", function()
  assert.are.equal(-math.huge, eval_js("Number('  -Infinity  ')"))
end)

it("ToNumber: '  +Infinity  ' returns +Infinity (whitespace-padded)", function()
  assert.are.equal(math.huge, eval_js("Number('  +Infinity  ')"))
end)

it("ToNumber: '\\nInfinity\\t' returns +Infinity (mixed whitespace)", function()
  assert.are.equal(math.huge, eval_js('Number("\\nInfinity\\t")'))
end)

it("ToNumber: '\\n-Infinity\\r\\n' returns -Infinity (mixed whitespace)", function()
  assert.are.equal(-math.huge, eval_js('Number("\\n-Infinity\\r\\n")'))
end)

it("ToNumber: '\\n42\\t' returns 42 (line terminator whitespace)", function()
  assert.are.equal(42, eval_js('Number("\\n42\\t")'))
end)

it("ToNumber: '  0x1F  ' returns 31 (whitespace-padded hex)", function()
  assert.are.equal(31, eval_js("Number('  0x1F  ')"))
end)

it("ToNumber: '  0o17  ' returns 15 (whitespace-padded octal)", function()
  assert.are.equal(15, eval_js("Number('  0o17  ')"))
end)

it("ToNumber: '  0b1010  ' returns 10 (whitespace-padded binary)", function()
  assert.are.equal(10, eval_js("Number('  0b1010  ')"))
end)

it("ToNumber: '  +0  ' returns +0 (whitespace-padded signed zero)", function()
  assert.are.equal(0, eval_js("Number('  +0  ')"))
end)

it("ToNumber: '  -0  ' returns -0 (whitespace-padded signed neg zero)", function()
  local val = eval_js("Number('  -0  ')")
  assert.are.equal(0, val)
  assert(1 / val == -math.huge, "'  -0  ' should give -Infinity on division")
end)

it("ToNumber: ' \\t\\n\\r\\f\\v ' returns +0 (mixed whitespace-only)", function()
  assert.are.equal(0, eval_js('Number(" \\t\\n\\r\\f\\v ")'))
end)

-- §7.1.4.1: strings that MUST produce NaN
it("ToNumber: 'hello' returns NaN", function()
  assert_nan("Number('hello')")
end)

it("ToNumber: 'NaN' returns NaN (not a StringNumericLiteral)", function()
  assert_nan("Number('NaN')")
end)

it("ToNumber: '123abc' returns NaN (trailing junk)", function()
  assert_nan("Number('123abc')")
end)

it("ToNumber: 'abc123' returns NaN (leading alpha)", function()
  assert_nan("Number('abc123')")
end)

it("ToNumber: 'undefined' returns NaN", function()
  assert_nan("Number('undefined')")
end)

it("ToNumber: 'null' returns NaN", function()
  assert_nan("Number('null')")
end)

it("ToNumber: 'true' returns NaN", function()
  assert_nan("Number('true')")
end)

it("ToNumber: 'false' returns NaN", function()
  assert_nan("Number('false')")
end)

it("ToNumber: '{}' returns NaN", function()
  assert_nan("Number('{}')")
end)

it("ToNumber: '[object Object]' returns NaN", function()
  assert_nan("Number('[object Object]')")
end)

it("ToNumber: '10 20' returns NaN (embedded space)", function()
  assert_nan("Number('10 20')")
end)

it("ToNumber: '--42' returns NaN (double minus)", function()
  assert_nan("Number('--42')")
end)

it("ToNumber: '++42' returns NaN (double plus)", function()
  assert_nan("Number('++42')")
end)

it("ToNumber: '42f' returns NaN (trailing letter)", function()
  assert_nan("Number('42f')")
end)

it("ToNumber: 'Infinityx' returns NaN (trailing after Infinity)", function()
  assert_nan("Number('Infinityx')")
end)

it("ToNumber: 'infinity' returns NaN (lowercase infinity)", function()
  assert_nan("Number('infinity')")
end)

it("ToNumber: 'INFINITY' returns NaN (all-caps INFINITY)", function()
  assert_nan("Number('INFINITY')")
end)

it("ToNumber: 'Infini' returns NaN (partial Infinity)", function()
  assert_nan("Number('Infini')")
end)

it("ToNumber: '  Infinity x  ' returns NaN (Infinity + trailing)", function()
  assert_nan("Number('  Infinity x  ')")
end)

-- Steps 7–9: Object → ToPrimitive → recurse
it("ToNumber: plain object {} returns NaN", function()
  assert_nan("Number({})")
end)

it("ToNumber: object with valueOf returning 42 returns 42", function()
  assert.are.equal(42, eval_js("Number({valueOf: function() { return 42 }})"))
end)

it("ToNumber: object with toString returning '7' returns 7", function()
  assert.are.equal(7, eval_js("Number({toString: function() { return '7' }})"))
end)

it("ToNumber: object with valueOf returning string '3' returns 3", function()
  assert.are.equal(3, eval_js("Number({valueOf: function() { return '3' }})"))
end)

-- Cross-check via isNaN and isFinite (both call _ljs_to_number internally)
it("ToNumber: isNaN('') returns false (empty string → +0)", function()
  assert.are.equal(false, eval_js("isNaN('')"))
end)

it("ToNumber: isNaN(' ') returns false (whitespace → +0)", function()
  assert.are.equal(false, eval_js("isNaN(' ')"))
end)

it("ToNumber: isNaN('hello') returns true", function()
  assert.are.equal(true, eval_js("isNaN('hello')"))
end)

it("ToNumber: isFinite('42') returns true", function()
  assert.are.equal(true, eval_js("isFinite('42')"))
end)

it("ToNumber: isFinite('Infinity') returns false", function()
  assert.are.equal(false, eval_js("isFinite('Infinity')"))
end)

it("ToNumber: isFinite('hello') returns false", function()
  assert.are.equal(false, eval_js("isFinite('hello')"))
end)

it("ToNumber: isFinite(null) returns true (null → +0)", function()
  assert.are.equal(true, eval_js("isFinite(null)"))
end)

it("ToNumber: isFinite(undefined) returns false (undefined → NaN)", function()
  assert.are.equal(false, eval_js("isFinite(undefined)"))
end)

it("ToNumber: isFinite('') returns true (empty string → +0)", function()
  assert.are.equal(true, eval_js("isFinite('')"))
end)

-- ============================================================================
-- _ljs_to_boolean — ToBoolean (§7.1.2)
-- ============================================================================

-- Step 2: falsy values
it("ToBoolean: undefined returns false", function()
  assert.are.equal(false, eval_js("Boolean(undefined)"))
end)

it("ToBoolean: null returns false", function()
  assert.are.equal(false, eval_js("Boolean(null)"))
end)

it("ToBoolean: +0 returns false", function()
  assert.are.equal(false, eval_js("Boolean(0)"))
end)

it("ToBoolean: -0 returns false", function()
  assert.are.equal(false, eval_js("Boolean(-0)"))
end)

it("ToBoolean: NaN returns false", function()
  assert.are.equal(false, eval_js("Boolean(NaN)"))
end)

it("ToBoolean: empty string returns false", function()
  assert.are.equal(false, eval_js('Boolean("")'))
end)

-- Step 1: boolean identity
it("ToBoolean: true returns true", function()
  assert.are.equal(true, eval_js("Boolean(true)"))
end)

it("ToBoolean: false returns false (identity)", function()
  assert.are.equal(false, eval_js("Boolean(false)"))
end)

-- Step 4: truthy numbers
it("ToBoolean: 1 returns true", function()
  assert.are.equal(true, eval_js("Boolean(1)"))
end)

it("ToBoolean: -1 returns true", function()
  assert.are.equal(true, eval_js("Boolean(-1)"))
end)

it("ToBoolean: 42 returns true", function()
  assert.are.equal(true, eval_js("Boolean(42)"))
end)

it("ToBoolean: 0.5 returns true", function()
  assert.are.equal(true, eval_js("Boolean(0.5)"))
end)

it("ToBoolean: Infinity returns true", function()
  assert.are.equal(true, eval_js("Boolean(Infinity)"))
end)

it("ToBoolean: -Infinity returns true", function()
  assert.are.equal(true, eval_js("Boolean(-Infinity)"))
end)

it("ToBoolean: 1e-308 returns true (very small nonzero)", function()
  assert.are.equal(true, eval_js("Boolean(1e-308)"))
end)

-- Step 4: truthy strings (anything non-empty)
it("ToBoolean: 'hello' returns true", function()
  assert.are.equal(true, eval_js("Boolean('hello')"))
end)

it("ToBoolean: '0' returns true (non-empty string!)", function()
  assert.are.equal(true, eval_js("Boolean('0')"))
end)

it("ToBoolean: 'false' returns true (non-empty string!)", function()
  assert.are.equal(true, eval_js("Boolean('false')"))
end)

it("ToBoolean: ' ' returns true (whitespace string)", function()
  assert.are.equal(true, eval_js("Boolean(' ')"))
end)

it("ToBoolean: '\\n' returns true (newline string)", function()
  assert.are.equal(true, eval_js('Boolean("\\n")'))
end)

it("ToBoolean: 'NaN' returns true (non-empty string!)", function()
  assert.are.equal(true, eval_js("Boolean('NaN')"))
end)

it("ToBoolean: 'null' returns true (non-empty string!)", function()
  assert.are.equal(true, eval_js("Boolean('null')"))
end)

it("ToBoolean: 'undefined' returns true (non-empty string!)", function()
  assert.are.equal(true, eval_js("Boolean('undefined')"))
end)

-- Step 4: truthy objects
it("ToBoolean: {} returns true (empty object)", function()
  assert.are.equal(true, eval_js("Boolean({})"))
end)

it("ToBoolean: [] returns true (empty array)", function()
  assert.are.equal(true, eval_js("Boolean([])"))
end)

it("ToBoolean: function(){} returns true", function()
  assert.are.equal(true, eval_js("Boolean(function(){})"))
end)
