local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq, assert_table_eq = R.test, R.assert_eq, T.assert_table_eq
local eval_js, exec_js, transpile_js = R.eval_js, R.exec_js, R.transpile_js

-- ============================================================================
-- typeof and identity
-- ============================================================================

it("typeof Math is 'object'", function()
  assert_eq(eval_js("typeof Math"), "object")
end)

it("Math is not a constructor", function()
  local ok, _ = pcall(exec_js, "Math();")
  assert(not ok, "Math() should throw")
end)

-- ============================================================================
-- Constants
-- ============================================================================

it("Math.PI", function()
  assert_eq(eval_js("Math.PI"), math.pi)
end)

it("Math.E", function()
  assert_eq(eval_js("Math.E"), 2.718281828459045)
end)

it("Math.LN2", function()
  assert_eq(eval_js("Math.LN2"), 0.6931471805599453)
end)

it("Math.LN10", function()
  assert_eq(eval_js("Math.LN10"), 2.302585092994046)
end)

it("Math.SQRT2", function()
  assert_eq(eval_js("Math.SQRT2"), 1.4142135623730951)
end)

it("Math.LOG2E", function()
  assert_eq(eval_js("Math.LOG2E"), 1.4426950408889634)
end)

it("Math.LOG10E", function()
  assert_eq(eval_js("Math.LOG10E"), 0.4342944819032518)
end)

it("Math.SQRT1_2", function()
  assert_eq(eval_js("Math.SQRT1_2"), 0.7071067811865476)
end)

-- ============================================================================
-- Math.abs
-- ============================================================================

it("abs: positive", function()
  assert_eq(eval_js("Math.abs(5)"), 5)
end)

it("abs: negative", function()
  assert_eq(eval_js("Math.abs(-5)"), 5)
end)

it("abs: zero", function()
  assert_eq(eval_js("Math.abs(0)"), 0)
end)

it("abs: NaN", function()
  local r = eval_js("Math.abs(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("abs: Infinity", function()
  assert_eq(eval_js("Math.abs(1/0)"), math.huge)
end)

-- ============================================================================
-- Math.floor
-- ============================================================================

it("floor: positive", function()
  assert_eq(eval_js("Math.floor(3.7)"), 3)
end)

it("floor: negative", function()
  assert_eq(eval_js("Math.floor(-3.7)"), -4)
end)

it("floor: zero", function()
  assert_eq(eval_js("Math.floor(0)"), 0)
end)

it("floor: NaN", function()
  local r = eval_js("Math.floor(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("floor: Infinity", function()
  assert_eq(eval_js("Math.floor(1/0)"), math.huge)
end)

-- ============================================================================
-- Math.ceil
-- ============================================================================

it("ceil: positive", function()
  assert_eq(eval_js("Math.ceil(3.2)"), 4)
end)

it("ceil: negative", function()
  assert_eq(eval_js("Math.ceil(-3.2)"), -3)
end)

it("ceil: zero", function()
  assert_eq(eval_js("Math.ceil(0)"), 0)
end)

it("ceil: NaN", function()
  local r = eval_js("Math.ceil(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("ceil: Infinity", function()
  assert_eq(eval_js("Math.ceil(1/0)"), math.huge)
end)

-- ============================================================================
-- Math.round
-- ============================================================================

it("round: positive .5 up", function()
  assert_eq(eval_js("Math.round(2.5)"), 3)
end)

it("round: positive .4 down", function()
  assert_eq(eval_js("Math.round(2.4)"), 2)
end)

it("round: negative .5 toward +Inf", function()
  assert_eq(eval_js("Math.round(-2.5)"), -2)
end)

it("round: negative .4", function()
  assert_eq(eval_js("Math.round(-2.4)"), -2)
end)

it("round: 0.5", function()
  assert_eq(eval_js("Math.round(0.5)"), 1)
end)

it("round: -0.5 returns -0", function()
  local r = eval_js("1 / Math.round(-0.5)")
  assert_eq(r, -math.huge)
end)

it("round: -0 returns -0", function()
  local r = eval_js("1 / Math.round(-0)")
  assert_eq(r, -math.huge)
end)

it("round: +0 returns +0", function()
  local r = eval_js("1 / Math.round(0)")
  assert_eq(r, math.huge)
end)

it("round: NaN", function()
  local r = eval_js("Math.round(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("round: Infinity", function()
  assert_eq(eval_js("Math.round(1/0)"), math.huge)
end)

-- ============================================================================
-- Math.trunc
-- ============================================================================

it("trunc: positive", function()
  assert_eq(eval_js("Math.trunc(3.7)"), 3)
end)

it("trunc: negative", function()
  assert_eq(eval_js("Math.trunc(-3.7)"), -3)
end)

it("trunc: zero", function()
  assert_eq(eval_js("Math.trunc(0)"), 0)
end)

it("trunc: NaN", function()
  local r = eval_js("Math.trunc(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("trunc: Infinity", function()
  assert_eq(eval_js("Math.trunc(1/0)"), math.huge)
end)

-- ============================================================================
-- Math.sign
-- ============================================================================

it("sign: positive", function()
  assert_eq(eval_js("Math.sign(5)"), 1)
end)

it("sign: negative", function()
  assert_eq(eval_js("Math.sign(-5)"), -1)
end)

it("sign: zero", function()
  local r = eval_js("Math.sign(0)")
  assert_eq(r, 0)
end)

it("sign: NaN", function()
  local r = eval_js("Math.sign(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("sign: Infinity", function()
  assert_eq(eval_js("Math.sign(1/0)"), 1)
end)

-- ============================================================================
-- Math.min
-- ============================================================================

it("min: two numbers", function()
  assert_eq(eval_js("Math.min(3, 7)"), 3)
end)

it("min: negative and positive", function()
  assert_eq(eval_js("Math.min(-5, 5)"), -5)
end)

it("min: three numbers", function()
  assert_eq(eval_js("Math.min(3, 7, 1)"), 1)
end)

it("min: no args → +Infinity", function()
  assert_eq(eval_js("Math.min()"), math.huge)
end)

it("min: NaN returns NaN", function()
  local r = eval_js("Math.min(1, NaN)")
  assert(r ~= r, "expected NaN")
end)

it("min: NaN in middle returns NaN", function()
  local r = eval_js("Math.min(5, NaN, 3)")
  assert(r ~= r, "expected NaN")
end)

it("min: -0 vs +0 returns -0", function()
  local r = eval_js("Object.is(Math.min(-0, 0), -0)")
  assert_eq(r, true)
end)

-- ============================================================================
-- Math.max
-- ============================================================================

it("max: two numbers", function()
  assert_eq(eval_js("Math.max(3, 7)"), 7)
end)

it("max: negative and positive", function()
  assert_eq(eval_js("Math.max(-5, 5)"), 5)
end)

it("max: three numbers", function()
  assert_eq(eval_js("Math.max(3, 7, 1)"), 7)
end)

it("max: no args → -Infinity", function()
  assert_eq(eval_js("Math.max()"), -math.huge)
end)

it("max: NaN returns NaN", function()
  local r = eval_js("Math.max(NaN, 5)")
  assert(r ~= r, "expected NaN")
end)

it("max: NaN in middle returns NaN", function()
  local r = eval_js("Math.max(5, NaN, 3)")
  assert(r ~= r, "expected NaN")
end)

it("max: +0 vs -0 returns +0", function()
  local r = eval_js("Object.is(Math.max(0, -0), 0)")
  assert_eq(r, true)
end)

-- ============================================================================
-- Math.random
-- ============================================================================

it("random returns number in [0, 1)", function()
  local r = eval_js("Math.random()")
  assert(type(r) == "number", "expected number")
  assert(r >= 0, "expected >= 0")
  assert(r < 1, "expected < 1")
end)

-- ============================================================================
-- Math.pow
-- ============================================================================

it("pow: 2^3", function()
  assert_eq(eval_js("Math.pow(2, 3)"), 8)
end)

it("pow: negative exponent", function()
  assert_eq(eval_js("Math.pow(2, -1)"), 0.5)
end)

it("pow: 0^0", function()
  assert_eq(eval_js("Math.pow(0, 0)"), 1)
end)

-- ============================================================================
-- Math.sqrt
-- ============================================================================

it("sqrt: 9", function()
  assert_eq(eval_js("Math.sqrt(9)"), 3)
end)

it("sqrt: 2", function()
  assert_eq(eval_js("Math.sqrt(2)"), math.sqrt(2))
end)

it("sqrt: negative → NaN", function()
  local r = eval_js("Math.sqrt(-1)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.log
-- ============================================================================

it("log: e → 1", function()
  assert_eq(eval_js("Math.log(Math.E)"), 1)
end)

it("log: 1 → 0", function()
  assert_eq(eval_js("Math.log(1)"), 0)
end)

it("log: negative → NaN", function()
  local r = eval_js("Math.log(-1)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.exp
-- ============================================================================

it("exp: 0 → 1", function()
  assert_eq(eval_js("Math.exp(0)"), 1)
end)

it("exp: 1 → ~e", function()
  assert_eq(eval_js("Math.exp(1)"), math.exp(1))
end)

-- ============================================================================
-- Math.sin / Math.cos / Math.tan
-- ============================================================================

it("sin: 0", function()
  assert_eq(eval_js("Math.sin(0)"), 0)
end)

it("cos: 0", function()
  assert_eq(eval_js("Math.cos(0)"), 1)
end)

it("tan: 0", function()
  assert_eq(eval_js("Math.tan(0)"), 0)
end)

it("sin(π/2)", function()
  assert_eq(eval_js("Math.sin(Math.PI / 2)"), 1)
end)

-- ============================================================================
-- Math.asin / Math.acos / Math.atan / Math.atan2
-- ============================================================================

it("asin: 0", function()
  assert_eq(eval_js("Math.asin(0)"), 0)
end)

it("asin: 1 → π/2", function()
  assert_eq(eval_js("Math.asin(1)"), math.pi / 2)
end)

it("acos: 1", function()
  assert_eq(eval_js("Math.acos(1)"), 0)
end)

it("atan: 0", function()
  assert_eq(eval_js("Math.atan(0)"), 0)
end)

it("atan: 1 → π/4", function()
  assert_eq(eval_js("Math.atan(1)"), math.pi / 4)
end)

it("atan2: (1, 1) → π/4", function()
  assert_eq(eval_js("Math.atan2(1, 1)"), math.pi / 4)
end)

it("atan2: (0, -1) → π", function()
  assert_eq(eval_js("Math.atan2(0, -1)"), math.pi)
end)

-- ============================================================================
-- Code generation checks
-- ============================================================================

-- ============================================================================
-- ToNumber coercion (ECMA-262 §21.3.2.1: each Math method calls ToNumber)
-- ============================================================================

it("abs: string arg coerced", function()
  assert_eq(eval_js('Math.abs("-5")'), 5)
end)

it("abs: undefined → NaN", function()
  local r = eval_js("Math.abs(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("abs: null → 0", function()
  assert_eq(eval_js("Math.abs(null)"), 0)
end)

it("abs: true → 1", function()
  assert_eq(eval_js("Math.abs(true)"), 1)
end)

it("abs: no args → NaN", function()
  local r = eval_js("Math.abs()")
  assert(r ~= r, "expected NaN")
end)

it("ceil: string arg coerced", function()
  assert_eq(eval_js('Math.ceil("3.7")'), 4)
end)

it("ceil: undefined → NaN", function()
  local r = eval_js("Math.ceil(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("floor: string arg coerced", function()
  assert_eq(eval_js('Math.floor("3.7")'), 3)
end)

it("floor: undefined → NaN", function()
  local r = eval_js("Math.floor(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("round: string arg coerced", function()
  assert_eq(eval_js('Math.round("3.5")'), 4)
end)

it("round: undefined → NaN", function()
  local r = eval_js("Math.round(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("trunc: string arg coerced", function()
  assert_eq(eval_js('Math.trunc("4.7")'), 4)
end)

it("trunc: undefined → NaN", function()
  local r = eval_js("Math.trunc(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("sign: string arg coerced", function()
  assert_eq(eval_js('Math.sign("-5")'), -1)
end)

it("sign: undefined → NaN", function()
  local r = eval_js("Math.sign(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("pow: string args coerced", function()
  assert_eq(eval_js('Math.pow("2", "3")'), 8)
end)

it("pow: undefined base → NaN", function()
  local r = eval_js("Math.pow(undefined, 2)")
  assert(r ~= r, "expected NaN")
end)

it("sqrt: string arg coerced", function()
  assert_eq(eval_js('Math.sqrt("4")'), 2)
end)

it("sqrt: undefined → NaN", function()
  local r = eval_js("Math.sqrt(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("log: string arg coerced", function()
  assert_eq(eval_js('Math.log("1")'), 0)
end)

it("log: undefined → NaN", function()
  local r = eval_js("Math.log(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("exp: string arg coerced", function()
  assert_eq(eval_js('Math.exp("0")'), 1)
end)

it("exp: undefined → NaN", function()
  local r = eval_js("Math.exp(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("sin: string arg coerced", function()
  assert_eq(eval_js('Math.sin("0")'), 0)
end)

it("cos: string arg coerced", function()
  assert_eq(eval_js('Math.cos("0")'), 1)
end)

it("tan: string arg coerced", function()
  assert_eq(eval_js('Math.tan("0")'), 0)
end)

it("asin: string arg coerced", function()
  assert_eq(eval_js('Math.asin("0")'), 0)
end)

it("acos: string arg coerced", function()
  assert_eq(eval_js('Math.acos("1")'), 0)
end)

it("atan: string arg coerced", function()
  assert_eq(eval_js('Math.atan("0")'), 0)
end)

it("atan2: string args coerced", function()
  assert_eq(eval_js('Math.atan2("1", "1")'), math.pi / 4)
end)

it("min: string args coerced", function()
  assert_eq(eval_js('Math.min("1", 2)'), 1)
end)

it("min: undefined → NaN", function()
  local r = eval_js("Math.min(1, undefined)")
  assert(r ~= r, "expected NaN")
end)

it("max: string args coerced", function()
  assert_eq(eval_js('Math.max("1", 2)'), 2)
end)

it("max: undefined → NaN", function()
  local r = eval_js("Math.max(1, undefined)")
  assert(r ~= r, "expected NaN")
end)

it("Math.abs emits _ljs_call_member", function()
  local code = transpile_js("Math.abs(1);")
  assert(code:find("_ljs_call_member"), "expected _ljs_call_member in output")
end)

it("Math.floor emits _ljs_call_member", function()
  local code = transpile_js("Math.floor(1);")
  assert(code:find("_ljs_call_member"), "expected _ljs_call_member in output")
end)

-- ============================================================================
-- Math.log2
-- ============================================================================

it("log2: 8 → 3", function()
  assert_eq(eval_js("Math.log2(8)"), 3)
end)

it("log2: 1 → +0", function()
  local r = eval_js("Math.log2(1)")
  assert_eq(r, 0)
  assert_eq(1 / r, math.huge)
end)

it("log2: +0 → -Infinity", function()
  assert_eq(eval_js("Math.log2(0)"), -math.huge)
end)

it("log2: -1 → NaN", function()
  local r = eval_js("Math.log2(-1)")
  assert(r ~= r, "expected NaN")
end)

it("log2: Infinity → Infinity", function()
  assert_eq(eval_js("Math.log2(1/0)"), math.huge)
end)

it("log2: NaN → NaN", function()
  local r = eval_js("Math.log2(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("log2: string arg coerced", function()
  assert_eq(eval_js('Math.log2("8")'), 3)
end)

-- ============================================================================
-- Math.log10
-- ============================================================================

it("log10: 100 → 2", function()
  assert_eq(eval_js("Math.log10(100)"), 2)
end)

it("log10: 1 → +0", function()
  local r = eval_js("Math.log10(1)")
  assert_eq(r, 0)
  assert_eq(1 / r, math.huge)
end)

it("log10: +0 → -Infinity", function()
  assert_eq(eval_js("Math.log10(0)"), -math.huge)
end)

it("log10: -1 → NaN", function()
  local r = eval_js("Math.log10(-1)")
  assert(r ~= r, "expected NaN")
end)

it("log10: Infinity → Infinity", function()
  assert_eq(eval_js("Math.log10(1/0)"), math.huge)
end)

it("log10: NaN → NaN", function()
  local r = eval_js("Math.log10(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("log10: string arg coerced", function()
  assert_eq(eval_js('Math.log10("100")'), 2)
end)

-- ============================================================================
-- Math.cbrt
-- ============================================================================

it("cbrt: 27 → 3", function()
  assert_eq(eval_js("Math.cbrt(27)"), 3)
end)

it("cbrt: -8 → -2", function()
  assert_eq(eval_js("Math.cbrt(-8)"), -2)
end)

it("cbrt: 0 → +0", function()
  local r = eval_js("Math.cbrt(0)")
  assert_eq(r, 0)
  assert_eq(1 / r, math.huge)
end)

it("cbrt: -0 → -0", function()
  local r = eval_js("1 / Math.cbrt(-0)")
  assert_eq(r, -math.huge)
end)

it("cbrt: Infinity → Infinity", function()
  assert_eq(eval_js("Math.cbrt(1/0)"), math.huge)
end)

it("cbrt: -Infinity → -Infinity", function()
  assert_eq(eval_js("Math.cbrt(-1/0)"), -math.huge)
end)

it("cbrt: NaN → NaN", function()
  local r = eval_js("Math.cbrt(0/0)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.hypot
-- ============================================================================

it("hypot: 3,4 → 5", function()
  assert_eq(eval_js("Math.hypot(3, 4)"), 5)
end)

it("hypot: no args → 0", function()
  assert_eq(eval_js("Math.hypot()"), 0)
end)

it("hypot: Infinity → Infinity", function()
  assert_eq(eval_js("Math.hypot(1/0, 0)"), math.huge)
end)

it("hypot: NaN → NaN", function()
  local r = eval_js("Math.hypot(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("hypot: 0,0 → 0", function()
  assert_eq(eval_js("Math.hypot(0, 0)"), 0)
end)

it("hypot: single arg", function()
  assert_eq(eval_js("Math.hypot(5)"), 5)
end)

it("hypot: three args", function()
  assert_eq(eval_js("Math.hypot(2, 3, 6)"), 7)
end)

it("hypot: string arg coerced", function()
  assert_eq(eval_js('Math.hypot("3", "4")'), 5)
end)

-- ============================================================================
-- Math.expm1
-- ============================================================================

it("expm1: 0 → +0", function()
  local r = eval_js("Math.expm1(0)")
  assert_eq(r, 0)
  assert_eq(1 / r, math.huge)
end)

it("expm1: -0 → -0", function()
  local r = eval_js("1 / Math.expm1(-0)")
  assert_eq(r, -math.huge)
end)

it("expm1: 1 → e-1", function()
  assert_eq(eval_js("Math.expm1(1)"), 1.718281828459045)
end)

it("expm1: Infinity → Infinity", function()
  assert_eq(eval_js("Math.expm1(1/0)"), math.huge)
end)

it("expm1: -Infinity → -1", function()
  assert_eq(eval_js("Math.expm1(-1/0)"), -1)
end)

it("expm1: NaN → NaN", function()
  local r = eval_js("Math.expm1(0/0)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.log1p
-- ============================================================================

it("log1p: 0 → +0", function()
  local r = eval_js("Math.log1p(0)")
  assert_eq(r, 0)
  assert_eq(1 / r, math.huge)
end)

it("log1p: -0 → -0", function()
  local r = eval_js("1 / Math.log1p(-0)")
  assert_eq(r, -math.huge)
end)

it("log1p: 1 → ln(2)", function()
  assert_eq(eval_js("Math.log1p(1)"), 0.6931471805599453)
end)

it("log1p: -1 → -Infinity", function()
  assert_eq(eval_js("Math.log1p(-1)"), -math.huge)
end)

it("log1p: -2 → NaN", function()
  local r = eval_js("Math.log1p(-2)")
  assert(r ~= r, "expected NaN")
end)

it("log1p: Infinity → Infinity", function()
  assert_eq(eval_js("Math.log1p(1/0)"), math.huge)
end)

it("log1p: NaN → NaN", function()
  local r = eval_js("Math.log1p(0/0)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.imul
-- ============================================================================

it("imul: 2,3 → 6", function()
  assert_eq(eval_js("Math.imul(2, 3)"), 6)
end)

it("imul: -1,1 → -1", function()
  assert_eq(eval_js("Math.imul(-1, 1)"), -1)
end)

it("imul: 0xFFFFFFFF,1 → -1", function()
  assert_eq(eval_js("Math.imul(0xFFFFFFFF, 1)"), -1)
end)

it("imul: large multiply wraps", function()
  assert_eq(eval_js("Math.imul(0x7FFFFFFF, 0x7FFFFFFF)"), 1)
end)

it("imul: 0,anything → 0", function()
  assert_eq(eval_js("Math.imul(0, 12345)"), 0)
end)

-- ============================================================================
-- Math.clz32
-- ============================================================================

it("clz32: 1 → 31", function()
  assert_eq(eval_js("Math.clz32(1)"), 31)
end)

it("clz32: 0 → 32", function()
  assert_eq(eval_js("Math.clz32(0)"), 32)
end)

it("clz32: -1 → 0", function()
  assert_eq(eval_js("Math.clz32(-1)"), 0)
end)

it("clz32: 0x80000000 → 0", function()
  assert_eq(eval_js("Math.clz32(0x80000000)"), 0)
end)

it("clz32: NaN → 32", function()
  assert_eq(eval_js("Math.clz32(0/0)"), 32)
end)

it("clz32: true → 31", function()
  assert_eq(eval_js("Math.clz32(true)"), 31)
end)
