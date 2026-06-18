local R = require("test.helpers.runtime")
local eval_js, exec_js, transpile_js = R.eval_js, R.exec_js, R.transpile_js

-- ============================================================================
-- typeof and identity
-- ============================================================================

it("typeof Math is 'object'", function()
  assert.are.equal("object", eval_js("typeof Math"))
end)

it("Math is not a constructor", function()
  local ok, _ = pcall(exec_js, "Math();")
  assert(not ok, "Math() should throw")
end)

-- ============================================================================
-- Constants
-- ============================================================================

it("Math.PI", function()
  assert.are.equal(math.pi, eval_js("Math.PI"))
end)

it("Math.E", function()
  assert.are.equal(2.718281828459045, eval_js("Math.E"))
end)

it("Math.LN2", function()
  assert.are.equal(0.6931471805599453, eval_js("Math.LN2"))
end)

it("Math.LN10", function()
  assert.are.equal(2.302585092994046, eval_js("Math.LN10"))
end)

it("Math.SQRT2", function()
  assert.are.equal(1.4142135623730951, eval_js("Math.SQRT2"))
end)

it("Math.LOG2E", function()
  assert.are.equal(1.4426950408889634, eval_js("Math.LOG2E"))
end)

it("Math.LOG10E", function()
  assert.are.equal(0.4342944819032518, eval_js("Math.LOG10E"))
end)

it("Math.SQRT1_2", function()
  assert.are.equal(0.7071067811865476, eval_js("Math.SQRT1_2"))
end)

-- ============================================================================
-- Math.abs
-- ============================================================================

it("abs: positive", function()
  assert.are.equal(5, eval_js("Math.abs(5)"))
end)

it("abs: negative", function()
  assert.are.equal(5, eval_js("Math.abs(-5)"))
end)

it("abs: zero", function()
  assert.are.equal(0, eval_js("Math.abs(0)"))
end)

it("abs: NaN", function()
  local r = eval_js("Math.abs(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("abs: Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.abs(1/0)"))
end)

-- ============================================================================
-- Math.floor
-- ============================================================================

it("floor: positive", function()
  assert.are.equal(3, eval_js("Math.floor(3.7)"))
end)

it("floor: negative", function()
  assert.are.equal(-4, eval_js("Math.floor(-3.7)"))
end)

it("floor: zero", function()
  assert.are.equal(0, eval_js("Math.floor(0)"))
end)

it("floor: NaN", function()
  local r = eval_js("Math.floor(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("floor: Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.floor(1/0)"))
end)

-- ============================================================================
-- Math.ceil
-- ============================================================================

it("ceil: positive", function()
  assert.are.equal(4, eval_js("Math.ceil(3.2)"))
end)

it("ceil: negative", function()
  assert.are.equal(-3, eval_js("Math.ceil(-3.2)"))
end)

it("ceil: zero", function()
  assert.are.equal(0, eval_js("Math.ceil(0)"))
end)

it("ceil: NaN", function()
  local r = eval_js("Math.ceil(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("ceil: Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.ceil(1/0)"))
end)

-- ============================================================================
-- Math.round
-- ============================================================================

it("round: positive .5 up", function()
  assert.are.equal(3, eval_js("Math.round(2.5)"))
end)

it("round: positive .4 down", function()
  assert.are.equal(2, eval_js("Math.round(2.4)"))
end)

it("round: negative .5 toward +Inf", function()
  assert.are.equal(-2, eval_js("Math.round(-2.5)"))
end)

it("round: negative .4", function()
  assert.are.equal(-2, eval_js("Math.round(-2.4)"))
end)

it("round: 0.5", function()
  assert.are.equal(1, eval_js("Math.round(0.5)"))
end)

it("round: -0.5 returns -0", function()
  local r = eval_js("1 / Math.round(-0.5)")
  assert.are.equal(-math.huge, r)
end)

it("round: -0 returns -0", function()
  local r = eval_js("1 / Math.round(-0)")
  assert.are.equal(-math.huge, r)
end)

it("round: +0 returns +0", function()
  local r = eval_js("1 / Math.round(0)")
  assert.are.equal(math.huge, r)
end)

it("round: NaN", function()
  local r = eval_js("Math.round(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("round: Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.round(1/0)"))
end)

-- ============================================================================
-- Math.trunc
-- ============================================================================

it("trunc: positive", function()
  assert.are.equal(3, eval_js("Math.trunc(3.7)"))
end)

it("trunc: negative", function()
  assert.are.equal(-3, eval_js("Math.trunc(-3.7)"))
end)

it("trunc: zero", function()
  assert.are.equal(0, eval_js("Math.trunc(0)"))
end)

it("trunc: NaN", function()
  local r = eval_js("Math.trunc(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("trunc: Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.trunc(1/0)"))
end)

-- ============================================================================
-- Math.sign
-- ============================================================================

it("sign: positive", function()
  assert.are.equal(1, eval_js("Math.sign(5)"))
end)

it("sign: negative", function()
  assert.are.equal(-1, eval_js("Math.sign(-5)"))
end)

it("sign: zero", function()
  local r = eval_js("Math.sign(0)")
  assert.are.equal(0, r)
end)

it("sign: NaN", function()
  local r = eval_js("Math.sign(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("sign: Infinity", function()
  assert.are.equal(1, eval_js("Math.sign(1/0)"))
end)

-- ============================================================================
-- Math.min
-- ============================================================================

it("min: two numbers", function()
  assert.are.equal(3, eval_js("Math.min(3, 7)"))
end)

it("min: negative and positive", function()
  assert.are.equal(-5, eval_js("Math.min(-5, 5)"))
end)

it("min: three numbers", function()
  assert.are.equal(1, eval_js("Math.min(3, 7, 1)"))
end)

it("min: no args → +Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.min()"))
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
  assert.are.equal(true, r)
end)

-- ============================================================================
-- Math.max
-- ============================================================================

it("max: two numbers", function()
  assert.are.equal(7, eval_js("Math.max(3, 7)"))
end)

it("max: negative and positive", function()
  assert.are.equal(5, eval_js("Math.max(-5, 5)"))
end)

it("max: three numbers", function()
  assert.are.equal(7, eval_js("Math.max(3, 7, 1)"))
end)

it("max: no args → -Infinity", function()
  assert.are.equal(-math.huge, eval_js("Math.max()"))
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
  assert.are.equal(true, r)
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
  assert.are.equal(8, eval_js("Math.pow(2, 3)"))
end)

it("pow: negative exponent", function()
  assert.are.equal(0.5, eval_js("Math.pow(2, -1)"))
end)

it("pow: 0^0", function()
  assert.are.equal(1, eval_js("Math.pow(0, 0)"))
end)

it("pow: 1 ** Infinity → NaN (spec §6.1.6.1.3)", function()
  local r = eval_js("Math.pow(1, Infinity)")
  assert(r ~= r, "expected NaN")
end)

it("pow: -1 ** Infinity → NaN (spec §6.1.6.1.3)", function()
  local r = eval_js("Math.pow(-1, Infinity)")
  assert(r ~= r, "expected NaN")
end)

it("pow: 1 ** -Infinity → NaN (spec §6.1.6.1.3)", function()
  local r = eval_js("Math.pow(1, -Infinity)")
  assert(r ~= r, "expected NaN")
end)

it("pow: -1 ** -Infinity → NaN (spec §6.1.6.1.3)", function()
  local r = eval_js("Math.pow(-1, -Infinity)")
  assert(r ~= r, "expected NaN")
end)

it("pow: 1 ** NaN → NaN (spec §6.1.6.1.3)", function()
  local r = eval_js("Math.pow(1, NaN)")
  assert(r ~= r, "expected NaN")
end)

it("pow: 2 ** Infinity → Infinity (no regression)", function()
  assert.are.equal(math.huge, eval_js("Math.pow(2, Infinity)"))
end)

it("pow: 0.5 ** Infinity → 0 (no regression)", function()
  assert.are.equal(0, eval_js("Math.pow(0.5, Infinity)"))
end)

-- ============================================================================
-- Math.sqrt
-- ============================================================================

it("sqrt: 9", function()
  assert.are.equal(3, eval_js("Math.sqrt(9)"))
end)

it("sqrt: 2", function()
  assert.are.equal(math.sqrt(2), eval_js("Math.sqrt(2)"))
end)

it("sqrt: negative → NaN", function()
  local r = eval_js("Math.sqrt(-1)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.log
-- ============================================================================

it("log: e → 1", function()
  assert.are.equal(1, eval_js("Math.log(Math.E)"))
end)

it("log: 1 → 0", function()
  assert.are.equal(0, eval_js("Math.log(1)"))
end)

it("log: negative → NaN", function()
  local r = eval_js("Math.log(-1)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.exp
-- ============================================================================

it("exp: 0 → 1", function()
  assert.are.equal(1, eval_js("Math.exp(0)"))
end)

it("exp: 1 → ~e", function()
  assert.are.equal(math.exp(1), eval_js("Math.exp(1)"))
end)

-- ============================================================================
-- Math.sin / Math.cos / Math.tan
-- ============================================================================

it("sin: 0", function()
  assert.are.equal(0, eval_js("Math.sin(0)"))
end)

it("cos: 0", function()
  assert.are.equal(1, eval_js("Math.cos(0)"))
end)

it("tan: 0", function()
  assert.are.equal(0, eval_js("Math.tan(0)"))
end)

it("sin(π/2)", function()
  assert.are.equal(1, eval_js("Math.sin(Math.PI / 2)"))
end)

-- ============================================================================
-- Math.asin / Math.acos / Math.atan / Math.atan2
-- ============================================================================

it("asin: 0", function()
  assert.are.equal(0, eval_js("Math.asin(0)"))
end)

it("asin: 1 → π/2", function()
  assert.are.equal(math.pi / 2, eval_js("Math.asin(1)"))
end)

it("acos: 1", function()
  assert.are.equal(0, eval_js("Math.acos(1)"))
end)

it("atan: 0", function()
  assert.are.equal(0, eval_js("Math.atan(0)"))
end)

it("atan: 1 → π/4", function()
  assert.are.equal(math.pi / 4, eval_js("Math.atan(1)"))
end)

it("atan2: (1, 1) → π/4", function()
  assert.are.equal(math.pi / 4, eval_js("Math.atan2(1, 1)"))
end)

it("atan2: (0, -1) → π", function()
  assert.are.equal(math.pi, eval_js("Math.atan2(0, -1)"))
end)

-- ============================================================================
-- Code generation checks
-- ============================================================================

-- ============================================================================
-- ToNumber coercion (ECMA-262 §21.3.2.1: each Math method calls ToNumber)
-- ============================================================================

it("abs: string arg coerced", function()
  assert.are.equal(5, eval_js('Math.abs("-5")'))
end)

it("abs: undefined → NaN", function()
  local r = eval_js("Math.abs(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("abs: null → 0", function()
  assert.are.equal(0, eval_js("Math.abs(null)"))
end)

it("abs: true → 1", function()
  assert.are.equal(1, eval_js("Math.abs(true)"))
end)

it("abs: no args → NaN", function()
  local r = eval_js("Math.abs()")
  assert(r ~= r, "expected NaN")
end)

it("ceil: string arg coerced", function()
  assert.are.equal(4, eval_js('Math.ceil("3.7")'))
end)

it("ceil: undefined → NaN", function()
  local r = eval_js("Math.ceil(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("floor: string arg coerced", function()
  assert.are.equal(3, eval_js('Math.floor("3.7")'))
end)

it("floor: undefined → NaN", function()
  local r = eval_js("Math.floor(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("round: string arg coerced", function()
  assert.are.equal(4, eval_js('Math.round("3.5")'))
end)

it("round: undefined → NaN", function()
  local r = eval_js("Math.round(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("trunc: string arg coerced", function()
  assert.are.equal(4, eval_js('Math.trunc("4.7")'))
end)

it("trunc: undefined → NaN", function()
  local r = eval_js("Math.trunc(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("sign: string arg coerced", function()
  assert.are.equal(-1, eval_js('Math.sign("-5")'))
end)

it("sign: undefined → NaN", function()
  local r = eval_js("Math.sign(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("pow: string args coerced", function()
  assert.are.equal(8, eval_js('Math.pow("2", "3")'))
end)

it("pow: undefined base → NaN", function()
  local r = eval_js("Math.pow(undefined, 2)")
  assert(r ~= r, "expected NaN")
end)

it("sqrt: string arg coerced", function()
  assert.are.equal(2, eval_js('Math.sqrt("4")'))
end)

it("sqrt: undefined → NaN", function()
  local r = eval_js("Math.sqrt(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("log: string arg coerced", function()
  assert.are.equal(0, eval_js('Math.log("1")'))
end)

it("log: undefined → NaN", function()
  local r = eval_js("Math.log(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("exp: string arg coerced", function()
  assert.are.equal(1, eval_js('Math.exp("0")'))
end)

it("exp: undefined → NaN", function()
  local r = eval_js("Math.exp(undefined)")
  assert(r ~= r, "expected NaN")
end)

it("sin: string arg coerced", function()
  assert.are.equal(0, eval_js('Math.sin("0")'))
end)

it("cos: string arg coerced", function()
  assert.are.equal(1, eval_js('Math.cos("0")'))
end)

it("tan: string arg coerced", function()
  assert.are.equal(0, eval_js('Math.tan("0")'))
end)

it("asin: string arg coerced", function()
  assert.are.equal(0, eval_js('Math.asin("0")'))
end)

it("acos: string arg coerced", function()
  assert.are.equal(0, eval_js('Math.acos("1")'))
end)

it("atan: string arg coerced", function()
  assert.are.equal(0, eval_js('Math.atan("0")'))
end)

it("atan2: string args coerced", function()
  assert.are.equal(math.pi / 4, eval_js('Math.atan2("1", "1")'))
end)

it("min: string args coerced", function()
  assert.are.equal(1, eval_js('Math.min("1", 2)'))
end)

it("min: undefined → NaN", function()
  local r = eval_js("Math.min(1, undefined)")
  assert(r ~= r, "expected NaN")
end)

it("max: string args coerced", function()
  assert.are.equal(2, eval_js('Math.max("1", 2)'))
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
  assert.are.equal(3, eval_js("Math.log2(8)"))
end)

it("log2: 1 → +0", function()
  local r = eval_js("Math.log2(1)")
  assert.are.equal(0, r)
  assert.are.equal(math.huge, 1 / r)
end)

it("log2: +0 → -Infinity", function()
  assert.are.equal(-math.huge, eval_js("Math.log2(0)"))
end)

it("log2: -1 → NaN", function()
  local r = eval_js("Math.log2(-1)")
  assert(r ~= r, "expected NaN")
end)

it("log2: Infinity → Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.log2(1/0)"))
end)

it("log2: NaN → NaN", function()
  local r = eval_js("Math.log2(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("log2: string arg coerced", function()
  assert.are.equal(3, eval_js('Math.log2("8")'))
end)

it("log2: 10 precision (was buggy — division approach)", function()
  assert.are.equal(3.3219280948873622, eval_js("Math.log2(10)"))
end)

it("log2: 100 precision", function()
  assert.are.equal(6.6438561897747244, eval_js("Math.log2(100)"))
end)

it("log2: 10000 precision", function()
  assert.are.equal(13.287712379549449, eval_js("Math.log2(10000)"))
end)

it("log2: 31 precision", function()
  assert.are.equal(4.9541963103868749, eval_js("Math.log2(31)"))
end)

-- ============================================================================
-- Math.log10
-- ============================================================================

it("log10: 100 → 2", function()
  assert.are.equal(2, eval_js("Math.log10(100)"))
end)

it("log10: 1 → +0", function()
  local r = eval_js("Math.log10(1)")
  assert.are.equal(0, r)
  assert.are.equal(math.huge, 1 / r)
end)

it("log10: +0 → -Infinity", function()
  assert.are.equal(-math.huge, eval_js("Math.log10(0)"))
end)

it("log10: -1 → NaN", function()
  local r = eval_js("Math.log10(-1)")
  assert(r ~= r, "expected NaN")
end)

it("log10: Infinity → Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.log10(1/0)"))
end)

it("log10: NaN → NaN", function()
  local r = eval_js("Math.log10(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("log10: string arg coerced", function()
  assert.are.equal(2, eval_js('Math.log10("100")'))
end)

it("log10: 1000 precision (was buggy — division approach)", function()
  assert.are.equal(3, eval_js("Math.log10(1000)"))
end)

it("log10: 2 precision", function()
  assert.are.equal(0.3010299956639812, eval_js("Math.log10(2)"))
end)

it("log10: 1000000 precision", function()
  assert.are.equal(6, eval_js("Math.log10(1000000)"))
end)

it("log10: 0.1 precision", function()
  assert.are.equal(-1, eval_js("Math.log10(0.1)"))
end)

it("log10: 0.01 precision", function()
  assert.are.equal(-2, eval_js("Math.log10(0.01)"))
end)

it("log10: 0.5 precision", function()
  assert.are.equal(-0.3010299956639812, eval_js("Math.log10(0.5)"))
end)

it("log10: 7 precision", function()
  assert.are.equal(0.84509804001425681, eval_js("Math.log10(7)"))
end)

it("log10: 1024 precision", function()
  assert.are.equal(3.0102999566398121, eval_js("Math.log10(1024)"))
end)

it("log10: 8 precision", function()
  assert.are.equal(0.90308998699194354, eval_js("Math.log10(8)"))
end)

-- ============================================================================
-- Math.cbrt
-- ============================================================================

it("cbrt: 27 → 3", function()
  assert.are.equal(3, eval_js("Math.cbrt(27)"))
end)

it("cbrt: -8 → -2", function()
  assert.are.equal(-2, eval_js("Math.cbrt(-8)"))
end)

it("cbrt: 0 → +0", function()
  local r = eval_js("Math.cbrt(0)")
  assert.are.equal(0, r)
  assert.are.equal(math.huge, 1 / r)
end)

it("cbrt: -0 → -0", function()
  local r = eval_js("1 / Math.cbrt(-0)")
  assert.are.equal(-math.huge, r)
end)

it("cbrt: Infinity → Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.cbrt(1/0)"))
end)

it("cbrt: -Infinity → -Infinity", function()
  assert.are.equal(-math.huge, eval_js("Math.cbrt(-1/0)"))
end)

it("cbrt: NaN → NaN", function()
  local r = eval_js("Math.cbrt(0/0)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.hypot
-- ============================================================================

it("hypot: 3,4 → 5", function()
  assert.are.equal(5, eval_js("Math.hypot(3, 4)"))
end)

it("hypot: no args → 0", function()
  assert.are.equal(0, eval_js("Math.hypot()"))
end)

it("hypot: Infinity → Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.hypot(1/0, 0)"))
end)

it("hypot: NaN → NaN", function()
  local r = eval_js("Math.hypot(0/0)")
  assert(r ~= r, "expected NaN")
end)

it("hypot: 0,0 → 0", function()
  assert.are.equal(0, eval_js("Math.hypot(0, 0)"))
end)

it("hypot: single arg", function()
  assert.are.equal(5, eval_js("Math.hypot(5)"))
end)

it("hypot: three args", function()
  assert.are.equal(7, eval_js("Math.hypot(2, 3, 6)"))
end)

it("hypot: string arg coerced", function()
  assert.are.equal(5, eval_js('Math.hypot("3", "4")'))
end)

-- ============================================================================
-- Math.expm1
-- ============================================================================

it("expm1: 0 → +0", function()
  local r = eval_js("Math.expm1(0)")
  assert.are.equal(0, r)
  assert.are.equal(math.huge, 1 / r)
end)

it("expm1: -0 → -0", function()
  local r = eval_js("1 / Math.expm1(-0)")
  assert.are.equal(-math.huge, r)
end)

it("expm1: 1 → e-1", function()
  assert.are.equal(1.718281828459045, eval_js("Math.expm1(1)"))
end)

it("expm1: Infinity → Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.expm1(1/0)"))
end)

it("expm1: -Infinity → -1", function()
  assert.are.equal(-1, eval_js("Math.expm1(-1/0)"))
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
  assert.are.equal(0, r)
  assert.are.equal(math.huge, 1 / r)
end)

it("log1p: -0 → -0", function()
  local r = eval_js("1 / Math.log1p(-0)")
  assert.are.equal(-math.huge, r)
end)

it("log1p: 1 → ln(2)", function()
  assert.are.equal(0.6931471805599453, eval_js("Math.log1p(1)"))
end)

it("log1p: -1 → -Infinity", function()
  assert.are.equal(-math.huge, eval_js("Math.log1p(-1)"))
end)

it("log1p: -2 → NaN", function()
  local r = eval_js("Math.log1p(-2)")
  assert(r ~= r, "expected NaN")
end)

it("log1p: Infinity → Infinity", function()
  assert.are.equal(math.huge, eval_js("Math.log1p(1/0)"))
end)

it("log1p: NaN → NaN", function()
  local r = eval_js("Math.log1p(0/0)")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- Math.imul
-- ============================================================================

it("imul: 2,3 → 6", function()
  assert.are.equal(6, eval_js("Math.imul(2, 3)"))
end)

it("imul: -1,1 → -1", function()
  assert.are.equal(-1, eval_js("Math.imul(-1, 1)"))
end)

it("imul: 0xFFFFFFFF,1 → -1", function()
  assert.are.equal(-1, eval_js("Math.imul(0xFFFFFFFF, 1)"))
end)

it("imul: large multiply wraps", function()
  assert.are.equal(1, eval_js("Math.imul(0x7FFFFFFF, 0x7FFFFFFF)"))
end)

it("imul: 0,anything → 0", function()
  assert.are.equal(0, eval_js("Math.imul(0, 12345)"))
end)

it("imul: 0.1,7 → 0 (truncation)", function()
  assert.are.equal(0, eval_js("Math.imul(0.1, 7)"))
end)
it("imul: 7,0.1 → 0 (truncation)", function()
  assert.are.equal(0, eval_js("Math.imul(7, 0.1)"))
end)
it("imul: 0.9,7 → 0 (truncation)", function()
  assert.are.equal(0, eval_js("Math.imul(0.9, 7)"))
end)
it("imul: 1.9,7 → 7 (truncation)", function()
  assert.are.equal(7, eval_js("Math.imul(1.9, 7)"))
end)
it("imul: 2.9,3 → 6 (truncation)", function()
  assert.are.equal(6, eval_js("Math.imul(2.9, 3)"))
end)
it("imul: -0.5,7 → 0 (truncate toward zero)", function()
  assert.are.equal(0, eval_js("Math.imul(-0.5, 7)"))
end)
it("imul: Infinity,7 → 0", function()
  assert.are.equal(0, eval_js("Math.imul(Infinity, 7)"))
end)
it("imul: NaN,7 → 0", function()
  assert.are.equal(0, eval_js("Math.imul(NaN, 7)"))
end)
it("imul: 7,undefined → 0", function()
  assert.are.equal(0, eval_js("Math.imul(7, undefined)"))
end)
it("imul: 1073741824,7 → -1073741824", function()
  assert.are.equal(-1073741824, eval_js("Math.imul(1073741824, 7)"))
end)
it("imul: 2147483648,2147483648 → 0", function()
  assert.are.equal(0, eval_js("Math.imul(2147483648, 2147483648)"))
end)

-- ============================================================================
-- Math.clz32
-- ============================================================================

it("clz32: 1 → 31", function()
  assert.are.equal(31, eval_js("Math.clz32(1)"))
end)

it("clz32: 0 → 32", function()
  assert.are.equal(32, eval_js("Math.clz32(0)"))
end)

it("clz32: -1 → 0", function()
  assert.are.equal(0, eval_js("Math.clz32(-1)"))
end)

it("clz32: 0x80000000 → 0", function()
  assert.are.equal(0, eval_js("Math.clz32(0x80000000)"))
end)

it("clz32: NaN → 32", function()
  assert.are.equal(32, eval_js("Math.clz32(0/0)"))
end)

it("clz32: true → 31", function()
  assert.are.equal(31, eval_js("Math.clz32(true)"))
end)

it("clz32: -0.5 → 32 (#1088 truncate toward zero)", function()
  assert.are.equal(32, eval_js("Math.clz32(-0.5)"))
end)

it("clz32: 0.5 → 32 (#1088)", function()
  assert.are.equal(32, eval_js("Math.clz32(0.5)"))
end)

it("clz32: -0.1 → 32 (#1088)", function()
  assert.are.equal(32, eval_js("Math.clz32(-0.1)"))
end)

it("clz32: -1.9 → 0 (#1088)", function()
  assert.are.equal(0, eval_js("Math.clz32(-1.9)"))
end)

it("clz32: -1.5 → 0 (#1088)", function()
  assert.are.equal(0, eval_js("Math.clz32(-1.5)"))
end)

it("clz32: Infinity → 32 (#1088)", function()
  assert.are.equal(32, eval_js("Math.clz32(Infinity)"))
end)

it("clz32: -Infinity → 32 (#1088)", function()
  assert.are.equal(32, eval_js("Math.clz32(-Infinity)"))
end)

-- ============================================================================
-- Math method .length and .name (issue #1026, spec §21.3.2.25/.26)
-- ============================================================================

it("Math.max.length === 2 (spec §21.3.2.25)", function()
  assert.are.equal(2, eval_js("Math.max.length"))
end)

it("Math.min.length === 2 (spec §21.3.2.26)", function()
  assert.are.equal(2, eval_js("Math.min.length"))
end)

it("Math.hypot.length === 2 (variadic, spec override)", function()
  assert.are.equal(2, eval_js("Math.hypot.length"))
end)

it("Math.abs.length === 1", function()
  assert.are.equal(1, eval_js("Math.abs.length"))
end)

it("Math.pow.length === 2", function()
  assert.are.equal(2, eval_js("Math.pow.length"))
end)

it("Math.atan2.length === 2", function()
  assert.are.equal(2, eval_js("Math.atan2.length"))
end)

it("Math.imul.length === 2", function()
  assert.are.equal(2, eval_js("Math.imul.length"))
end)

it("Math.random.length === 0", function()
  assert.are.equal(0, eval_js("Math.random.length"))
end)

it("Math method names are set correctly", function()
  assert.are.equal("max", eval_js("Math.max.name"))
  assert.are.equal("min", eval_js("Math.min.name"))
  assert.are.equal("abs", eval_js("Math.abs.name"))
end)

-- ============================================================================
-- Math method slot + .length/.name descriptors (issue #1098, spec §21.3 + §18)
-- Per §18 the default data-property attributes are
-- { Writable:true, Enumerable:false, Configurable:true }. The method's own
-- .length/.name descriptors are { false,false,true } (spec §18 — built-in fn).
-- ============================================================================

describe("Math method slot + .length/.name descriptors (#1098)", function()
  local methods = {
    { "abs", 1 },
    { "ceil", 1 },
    { "floor", 1 },
    { "round", 1 },
    { "trunc", 1 },
    { "sign", 1 },
    { "min", 2 },
    { "max", 2 },
    { "random", 0 },
    { "pow", 2 },
    { "sqrt", 1 },
    { "log", 1 },
    { "exp", 1 },
    { "sin", 1 },
    { "cos", 1 },
    { "tan", 1 },
    { "asin", 1 },
    { "acos", 1 },
    { "atan", 1 },
    { "atan2", 2 },
    { "log2", 1 },
    { "log10", 1 },
    { "cbrt", 1 },
    { "hypot", 2 },
    { "expm1", 1 },
    { "log1p", 1 },
    { "imul", 2 },
    { "clz32", 1 },
  }
  for _, t in ipairs(methods) do
    local name, len = t[1], t[2]

    it("Math." .. name .. " slot is writable/non-enum/configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(Math,'"
        .. name
        .. "');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable;"
      assert.are.equal("true,false,true", exec_js(js))
    end)

    it(name .. ".length descriptor is non-writable/non-enum/configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(Math."
        .. name
        .. ",'length');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
      assert.are.equal("false,false,true," .. len, exec_js(js))
    end)
  end
end)
