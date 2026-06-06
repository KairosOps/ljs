-- Direct tests for _ljs_tostring number formatting (ECMA-262 §7.1.17 Number::toString).
-- Tests exercise the helper through its natural JS consumers:
--   _ljs_tostring via string concatenation ("" + expr)
--   String() via String(expr)            — issue #95
--   Number.prototype.toString()          — issue #96
--   console.log output                   — uses _ljs_tostring internally
--
-- All assertions reflect correct JS behavior per the spec.
-- Tests are NOT shaped around the current implementation — if something fails,
-- it is a bug in the helper, not a bug in the test.

local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- _ljs_tostring via string concatenation ("" + expr) — issue #65
-- ============================================================================

-- integer-valued floats from arithmetic
it('tostring: "" + (6/2) → "3" (division yields integer-valued float)', function()
  assert_eq(eval_js('"" + (6/2)'), "3")
end)

it('tostring: "" + (2**3) → "8" (exponentiation yields integer-valued float)', function()
  assert_eq(eval_js('"" + (2**3)'), "8")
end)

it('tostring: "" + (1.5+2.5) → "4" (addition yields integer-valued float)', function()
  assert_eq(eval_js('"" + (1.5+2.5)'), "4")
end)

it('tostring: "" + (10-6) → "4" (subtraction yields integer-valued float)', function()
  assert_eq(eval_js('"" + (10-6)'), "4")
end)

it('tostring: "" + (12/4) → "3" (division yields integer-valued float)', function()
  assert_eq(eval_js('"" + (12/4)'), "3")
end)

-- true floats stay with decimal
it('tostring: "" + 0.5 → "0.5" (true float keeps decimal)', function()
  assert_eq(eval_js('"" + 0.5'), "0.5")
end)

it('tostring: "" + 3.14 → "3.14" (true float keeps decimal)', function()
  assert_eq(eval_js('"" + 3.14'), "3.14")
end)

it('tostring: "" + 1.1 → "1.1" (true float keeps decimal)', function()
  assert_eq(eval_js('"" + 1.1'), "1.1")
end)

-- integer literals (Lua integer type on 5.3+)
it('tostring: "" + 4 → "4" (integer literal)', function()
  assert_eq(eval_js('"" + 4'), "4")
end)

it('tostring: "" + 0 → "0" (zero literal)', function()
  assert_eq(eval_js('"" + 0'), "0")
end)

it('tostring: "" + (-7) → "-7" (negative integer literal)', function()
  assert_eq(eval_js('"" + (-7)'), "-7")
end)

it('tostring: "" + (-6/2) → "-3" (negative integer-valued float from division)', function()
  assert_eq(eval_js('"" + (-6/2)'), "-3")
end)

it(
  'tostring: "" + (-(2**3)) → "-8" (negative integer-valued float from exponentiation)',
  function()
    assert_eq(eval_js('"" + (-(2**3))'), "-8")
  end
)

it('tostring: "" + (1.5-4.5) → "-3" (negative integer-valued float from subtraction)', function()
  assert_eq(eval_js('"" + (1.5-4.5)'), "-3")
end)

-- NaN / Infinity via string concatenation
it('tostring: "" + NaN → "NaN"', function()
  assert_eq(eval_js('"" + NaN'), "NaN")
end)

it('tostring: "" + Infinity → "Infinity"', function()
  assert_eq(eval_js('"" + Infinity'), "Infinity")
end)

it('tostring: "" + (-Infinity) → "-Infinity"', function()
  assert_eq(eval_js('"" + (-Infinity)'), "-Infinity")
end)

-- string + number from both sides
it('tostring: "x" + (6/2) → "x3"', function()
  assert_eq(eval_js('"x" + (6/2)'), "x3")
end)

it('tostring: (6/2) + "x" → "3x"', function()
  assert_eq(eval_js('(6/2) + "x"'), "3x")
end)

-- null / undefined
it('tostring: "" + null → "null"', function()
  assert_eq(eval_js('"" + null'), "null")
end)

it('tostring: "" + undefined → "undefined"', function()
  assert_eq(eval_js('"" + undefined'), "undefined")
end)

-- booleans
it('tostring: "" + true → "true"', function()
  assert_eq(eval_js('"" + true'), "true")
end)

it('tostring: "" + false → "false"', function()
  assert_eq(eval_js('"" + false'), "false")
end)

-- ============================================================================
-- String() global — issue #95
-- ============================================================================

it('String(6/2) → "3" (integer-valued float)', function()
  assert_eq(eval_js("String(6/2)"), "3")
end)

it('String(2**3) → "8" (exponentiation yields integer-valued float)', function()
  assert_eq(eval_js("String(2**3)"), "8")
end)

it('String(1.5+2.5) → "4" (addition yields integer-valued float)', function()
  assert_eq(eval_js("String(1.5+2.5)"), "4")
end)

it('String(-6/2) → "-3" (negative integer-valued float from division)', function()
  assert_eq(eval_js("String(-6/2)"), "-3")
end)

it('String(-(2**3)) → "-8" (negative integer-valued float from exponentiation)', function()
  assert_eq(eval_js("String(-(2**3))"), "-8")
end)

it('String(0.5) → "0.5" (true float)', function()
  assert_eq(eval_js("String(0.5)"), "0.5")
end)

it('String(3.14) → "3.14" (true float)', function()
  assert_eq(eval_js("String(3.14)"), "3.14")
end)

it('String(4) → "4" (integer)', function()
  assert_eq(eval_js("String(4)"), "4")
end)

it('String(0) → "0" (zero)', function()
  assert_eq(eval_js("String(0)"), "0")
end)

it('String(NaN) → "NaN"', function()
  assert_eq(eval_js("String(NaN)"), "NaN")
end)

it('String(Infinity) → "Infinity"', function()
  assert_eq(eval_js("String(Infinity)"), "Infinity")
end)

it('String(-Infinity) → "-Infinity"', function()
  assert_eq(eval_js("String(-Infinity)"), "-Infinity")
end)

it('String(null) → "null"', function()
  assert_eq(eval_js("String(null)"), "null")
end)

it('String(undefined) → "undefined"', function()
  assert_eq(eval_js("String(undefined)"), "undefined")
end)

it('String(true) → "true"', function()
  assert_eq(eval_js("String(true)"), "true")
end)

it('String(false) → "false"', function()
  assert_eq(eval_js("String(false)"), "false")
end)

it('String() → "" (no args)', function()
  assert_eq(eval_js("String()"), "")
end)

-- ============================================================================
-- Number.prototype.toString() — issue #96
-- ============================================================================

it('(6/2).toString() → "3" (integer-valued float)', function()
  assert_eq(eval_js("(6/2).toString()"), "3")
end)

it('(2**3).toString() → "8" (exponentiation yields integer-valued float)', function()
  assert_eq(eval_js("(2**3).toString()"), "8")
end)

it('(1.5+2.5).toString() → "4" (addition yields integer-valued float)', function()
  assert_eq(eval_js("(1.5+2.5).toString()"), "4")
end)

it('(-6/2).toString() → "-3" (negative integer-valued float from division)', function()
  assert_eq(eval_js("(-6/2).toString()"), "-3")
end)

it('(-(2**3)).toString() → "-8" (negative integer-valued float from exponentiation)', function()
  assert_eq(eval_js("(-(2**3)).toString()"), "-8")
end)

it('(0.5).toString() → "0.5" (true float)', function()
  assert_eq(eval_js("(0.5).toString()"), "0.5")
end)

it('(3.14).toString() → "3.14" (true float)', function()
  assert_eq(eval_js("(3.14).toString()"), "3.14")
end)

it('(4).toString() → "4" (integer)', function()
  assert_eq(eval_js("(4).toString()"), "4")
end)

it('(NaN).toString() → "NaN"', function()
  assert_eq(eval_js("(NaN).toString()"), "NaN")
end)

it('(Infinity).toString() → "Infinity"', function()
  assert_eq(eval_js("(Infinity).toString()"), "Infinity")
end)

it('(-Infinity).toString() → "-Infinity"', function()
  assert_eq(eval_js("(-Infinity).toString()"), "-Infinity")
end)

-- ============================================================================
-- console.log output uses _ljs_tostring — issue #65
-- ============================================================================

local function capture_stdout(fn)
  local old = io.stdout
  local tmp = io.tmpfile()
  io.stdout = tmp
  fn()
  tmp:seek("set")
  local out = tmp:read("*a")
  tmp:close()
  io.stdout = old
  return out
end

it('console.log(6/2) outputs "3\\n" (integer-valued float)', function()
  local out = capture_stdout(function()
    exec_js("console.log(6/2);")
  end)
  assert_eq(out, "3\n")
end)

it('console.log(2**3) outputs "8\\n" (integer-valued float)', function()
  local out = capture_stdout(function()
    exec_js("console.log(2**3);")
  end)
  assert_eq(out, "8\n")
end)

it('console.log(NaN) outputs "NaN\\n"', function()
  local out = capture_stdout(function()
    exec_js("console.log(NaN);")
  end)
  assert_eq(out, "NaN\n")
end)

it('console.log(Infinity) outputs "Infinity\\n"', function()
  local out = capture_stdout(function()
    exec_js("console.log(Infinity);")
  end)
  assert_eq(out, "Infinity\n")
end)

it('console.log(-Infinity) outputs "-Infinity\\n"', function()
  local out = capture_stdout(function()
    exec_js("console.log(-Infinity);")
  end)
  assert_eq(out, "-Infinity\n")
end)

it('console.log(0.5) outputs "0.5\\n" (true float)', function()
  local out = capture_stdout(function()
    exec_js("console.log(0.5);")
  end)
  assert_eq(out, "0.5\n")
end)

-- ============================================================================
-- Edge cases
-- ============================================================================

it('tostring: "" + (0/1) → "0" (zero from division)', function()
  assert_eq(eval_js('"" + (0/1)'), "0")
end)

it('tostring: "" + (0.0) → "0" (float zero literal)', function()
  assert_eq(eval_js('"" + (0.0)'), "0")
end)

it('tostring: "" + (100/10) → "10" (larger integer-valued float)', function()
  assert_eq(eval_js('"" + (100/10)'), "10")
end)

it('String(-0) → "0" (negative zero formats as "0")', function()
  assert_eq(eval_js("String(-0)"), "0")
end)

-- ============================================================================
-- Additional characterization tests for deduplication refactor (#99)
-- String() delegation, Number.prototype.toString() zero, string passthrough
-- ============================================================================

it('String("hello") → "hello" (string passthrough)', function()
  assert_eq(eval_js('String("hello")'), "hello")
end)

it('String("") → "" (empty string passthrough)', function()
  assert_eq(eval_js('String("")'), "")
end)

it('String("abc" + "def") → "abcdef" (string concat passthrough)', function()
  assert_eq(eval_js('String("abc" + "def")'), "abcdef")
end)

it('(0).toString() → "0" (zero via Number.prototype.toString)', function()
  assert_eq(eval_js("(0).toString()"), "0")
end)

it('(-0).toString() → "0" (negative zero via Number.prototype.toString)', function()
  assert_eq(eval_js("(-0).toString()"), "0")
end)

it('(1).toString() → "1" (positive integer via Number.prototype.toString)', function()
  assert_eq(eval_js("(1).toString()"), "1")
end)

it('(-1).toString() → "-1" (negative integer via Number.prototype.toString)', function()
  assert_eq(eval_js("(-1).toString()"), "-1")
end)

it('(0.1).toString() → "0.1" (decimal via Number.prototype.toString)', function()
  assert_eq(eval_js("(0.1).toString()"), "0.1")
end)

it('String(1+2) → "3" (integer-valued float from addition)', function()
  assert_eq(eval_js("String(1+2)"), "3")
end)

it('(1+2).toString() → "3" (integer-valued float from addition)', function()
  assert_eq(eval_js("(1+2).toString()"), "3")
end)

-- ============================================================================
-- _ljs_tostring with table operands (arrays/objects) — issue #284
-- ============================================================================

it('String([]) → "" (empty array)', function()
  assert_eq(eval_js("String([])"), "")
end)

it('String([1,2,3]) → "1,2,3" (array with elements)', function()
  assert_eq(eval_js("String([1,2,3])"), "1,2,3")
end)

it('String({}) → "[object Object]" (plain object)', function()
  assert_eq(eval_js("String({})"), "[object Object]")
end)

it('tostring: "" + [] → "" (concat with empty array)', function()
  assert_eq(eval_js('"" + []'), "")
end)

it('tostring: "" + [1,2,3] → "1,2,3" (concat with array)', function()
  assert_eq(eval_js('"" + [1,2,3]'), "1,2,3")
end)

it('tostring: "" + {} → "[object Object]" (concat with object)', function()
  assert_eq(eval_js('"" + {}'), "[object Object]")
end)

-- ============================================================================
-- _ljs_add with table operands — issue #281
-- ============================================================================

it('add: [] + [] → ""', function()
  assert_eq(eval_js("[] + []"), "")
end)

it('add: {} + [] → "[object Object]"', function()
  assert_eq(eval_js("{} + []"), "[object Object]")
end)

it('add: [] + {} → "[object Object]"', function()
  assert_eq(eval_js("[] + {}"), "[object Object]")
end)

it('add: {} + {} → "[object Object][object Object]"', function()
  assert_eq(eval_js("{} + {}"), "[object Object][object Object]")
end)

it('add: [1] + [2] → "12"', function()
  assert_eq(eval_js("[1] + [2]"), "12")
end)

it('add: [1,2] + [3,4] → "1,23,4"', function()
  assert_eq(eval_js("[1,2] + [3,4]"), "1,23,4")
end)

it('add: true + [] → "true"', function()
  assert_eq(eval_js("true + []"), "true")
end)

it('add: [] + true → "true"', function()
  assert_eq(eval_js("[] + true"), "true")
end)

it('add: true + [] → "true"', function()
  assert_eq(eval_js("true + []"), "true")
end)

-- ============================================================================
-- Spec-compliant Number-to-String (ECMA-262 §6.1.6.1.20) — issue #334
-- ============================================================================

it('tostring: String(1e20) → "100000000000000000000" (large int, fixed-point)', function()
  assert_eq(eval_js("String(1e20)"), "100000000000000000000")
end)

it('tostring: String(1e21) → "1e+21" (exponential, n=22 out of range)', function()
  assert_eq(eval_js("String(1e21)"), "1e+21")
end)

it('tostring: String(1e-7) → "1e-7" (exponential, n=-6 out of range)', function()
  assert_eq(eval_js("String(1e-7)"), "1e-7")
end)

it('tostring: String(5e-324) → "5e-324" (min subnormal)', function()
  assert_eq(eval_js("String(5e-324)"), "5e-324")
end)

it('tostring: String(123456789012345678901) → "123456789012345680000"', function()
  assert_eq(eval_js("String(123456789012345678901)"), "123456789012345680000")
end)

it('tostring: String(-1e20) → "-100000000000000000000"', function()
  assert_eq(eval_js("String(-1e20)"), "-100000000000000000000")
end)

it('tostring: String(-1e21) → "-1e+21"', function()
  assert_eq(eval_js("String(-1e21)"), "-1e+21")
end)

it('tostring: String(-1e-7) → "-1e-7"', function()
  assert_eq(eval_js("String(-1e-7)"), "-1e-7")
end)

it('tostring: String(1e-6) → "0.000001" (n=-5, in fixed range)', function()
  assert_eq(eval_js("String(1e-6)"), "0.000001")
end)

it('tostring: String(1e-5) → "0.00001" (n=-4, in fixed range)', function()
  assert_eq(eval_js("String(1e-5)"), "0.00001")
end)

it('tostring: String(0.1+0.2) → "0.30000000000000004"', function()
  assert_eq(eval_js("String(0.1+0.2)"), "0.30000000000000004")
end)

it('tostring: String(1e-323) → "1e-323"', function()
  assert_eq(eval_js("String(1e-323)"), "1e-323")
end)

it('tostring: String(2.5e-324) → "5e-324" (subnormal rounding)', function()
  assert_eq(eval_js("String(2.5e-324)"), "5e-324")
end)

it('tostring: String(1e308) → "1e+308"', function()
  assert_eq(eval_js("String(1e308)"), "1e+308")
end)

it('tostring: String(1.7976931348623157e+308) → "1.7976931348623157e+308" (max value)', function()
  assert_eq(eval_js("String(1.7976931348623157e+308)"), "1.7976931348623157e+308")
end)

it(
  'tostring: String(2.2250738585072014e-308) → "2.2250738585072014e-308" (min normal)',
  function()
    assert_eq(eval_js("String(2.2250738585072014e-308)"), "2.2250738585072014e-308")
  end
)

it('tostring: String(1.2345e-10) → "1.2345e-10"', function()
  assert_eq(eval_js("String(1.2345e-10)"), "1.2345e-10")
end)

it('tostring: "" + 1e20 → "100000000000000000000" (via concatenation)', function()
  assert_eq(eval_js('"" + 1e20'), "100000000000000000000")
end)

it(
  'tostring: (1e20).toString() → "100000000000000000000" (via Number.prototype.toString)',
  function()
    assert_eq(eval_js("(1e20).toString()"), "100000000000000000000")
  end
)

-- ============================================================================
-- Number.prototype.toString(radix) — issue #461
-- ============================================================================

it('tostring: (42).toString(16) → "2a" (hex conversion)', function()
  assert_eq(eval_js("(42).toString(16)"), "2a")
end)

it('tostring: (255).toString(2) → "11111111" (binary)', function()
  assert_eq(eval_js("(255).toString(2)"), "11111111")
end)

it('tostring: (255).toString(8) → "377" (octal)', function()
  assert_eq(eval_js("(255).toString(8)"), "377")
end)

it('tostring: (10).toString(36) → "a" (base36)', function()
  assert_eq(eval_js("(10).toString(36)"), "a")
end)

it('tostring: (35).toString(36) → "z" (base36 max digit)', function()
  assert_eq(eval_js("(35).toString(36)"), "z")
end)

it('tostring: (0).toString(2) → "0" (zero in base 2)', function()
  assert_eq(eval_js("(0).toString(2)"), "0")
end)

it('tostring: (-255).toString(16) → "-ff" (negative hex)', function()
  assert_eq(eval_js("(-255).toString(16)"), "-ff")
end)

it('tostring: (123456789).toString(36) → "21i3v9" (large int base36)', function()
  assert_eq(eval_js("(123456789).toString(36)"), "21i3v9")
end)

it('tostring: (0.5).toString(16) → "0.8" (fractional hex)', function()
  assert_eq(eval_js("(0.5).toString(16)"), "0.8")
end)

it('tostring: (0.1).toString(16) → "0.1999999999999a" (fractional hex)', function()
  assert_eq(eval_js("(0.1).toString(16)"), "0.1999999999999a")
end)

it('tostring: (1/3).toString(16) → "0.55555555555554" (fractional hex)', function()
  assert_eq(eval_js("(1/3).toString(16)"), "0.55555555555554")
end)

it('tostring: (3.14159).toString(16) → "3.243f3e0370cdc" (pi hex)', function()
  assert_eq(eval_js("(3.14159).toString(16)"), "3.243f3e0370cdc")
end)

it('tostring: (100).toString(2) → "1100100" (binary)', function()
  assert_eq(eval_js("(100).toString(2)"), "1100100")
end)

it('tostring: (8).toString(8) → "10" (octal)', function()
  assert_eq(eval_js("(8).toString(8)"), "10")
end)

it('tostring: (42).toString() → "42" (default radix)', function()
  assert_eq(eval_js("(42).toString()"), "42")
end)

it('tostring: (255).toString("16") → "ff" (string radix coerced)', function()
  assert_eq(eval_js('(255).toString("16")'), "ff")
end)

it('tostring: (10).toString(undefined) → "10" (undefined radix)', function()
  assert_eq(eval_js("(10).toString(undefined)"), "10")
end)

it('tostring: (10).toString(2.7) → "1010" (fractional radix truncated)', function()
  assert_eq(eval_js("(10).toString(2.7)"), "1010")
end)

it("tostring: (42).toString(1) throws RangeError", function()
  local _, err = pcall(eval_js, "(42).toString(1)")
  assert_eq(err.name, "RangeError")
end)

it("tostring: (42).toString(37) throws RangeError", function()
  local _, err = pcall(eval_js, "(42).toString(37)")
  assert_eq(err.name, "RangeError")
end)

it("tostring: (42).toString(0) throws RangeError", function()
  local _, err = pcall(eval_js, "(42).toString(0)")
  assert_eq(err.name, "RangeError")
end)

it("tostring: (42).toString(NaN) throws RangeError", function()
  local _, err = pcall(eval_js, "(42).toString(NaN)")
  assert_eq(err.name, "RangeError")
end)

it("tostring: (42).toString(Infinity) throws RangeError", function()
  local _, err = pcall(eval_js, "(42).toString(Infinity)")
  assert_eq(err.name, "RangeError")
end)

it('tostring: (-0).toString(16) → "0" (negative zero)', function()
  assert_eq(eval_js("(-0).toString(16)"), "0")
end)

it('tostring: (NaN).toString(16) → "NaN"', function()
  assert_eq(eval_js("(NaN).toString(16)"), "NaN")
end)

it('tostring: (Infinity).toString(16) → "Infinity"', function()
  assert_eq(eval_js("(Infinity).toString(16)"), "Infinity")
end)

it('tostring: (-Infinity).toString(16) → "-Infinity"', function()
  assert_eq(eval_js("(-Infinity).toString(16)"), "-Infinity")
end)
