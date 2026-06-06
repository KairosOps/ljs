local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, expr_code, run_js = H.transpile_ok, H.expr_code, H.run_js
local eval_js = R.eval_js

local function assert_nan(val, msg)
  assert(val ~= val, (msg or "") .. " expected NaN, got " .. tostring(val))
end

local function assert_minus_zero(val, msg)
  msg = msg or ""
  assert(val == 0, msg .. " expected ±0, got " .. tostring(val))
  assert(1 / val < 0, msg .. " expected -0, got +0")
end

-- ============================================================================
-- Unit tests — code generation (% operator)
-- ============================================================================

it("% emits _ljs_mod with ToNumber coercion", function()
  local code = expr_code("a % b")
  assert.are.equal("_ljs_mod(_ljs_to_number(a), _ljs_to_number(b))", code)
end)

it("%= emits _ljs_mod with ToNumber assignment", function()
  local code = expr_code("a %= b")
  assert.are.equal("a = _ljs_mod(_ljs_to_number(a), _ljs_to_number(b))", code)
end)

it("_ljs_mod helper in preamble when % used", function()
  local code = transpile_ok("let x = a % b;")
  assert(code:find("local function _ljs_mod"), "expected _ljs_mod helper in output")
end)

it("_ljs_mod present in preamble", function()
  local code = transpile_ok("let x = 1;")
  assert(code:find("local function _ljs_mod"), "expected _ljs_mod in preamble")
end)

-- ============================================================================
-- Integration tests — JS modulo semantics (ECMA-262 §6.1.6.1.6)
-- ============================================================================

-- Positive operands — both Lua and JS agree
it("7 % 3 = 1", function()
  assert.are.equal(1, eval_js("7 % 3"))
end)

it("10 % 4 = 2", function()
  assert.are.equal(2, eval_js("10 % 4"))
end)

-- Negative dividend — JS sign follows dividend (truncated division)
it("-7 % 3 = -1", function()
  assert.are.equal(-1, eval_js("-7 % 3"))
end)

it("-10 % 3 = -1", function()
  assert.are.equal(-1, eval_js("-10 % 3"))
end)

-- Negative divisor — JS sign follows dividend
it("7 % -3 = 1", function()
  assert.are.equal(1, eval_js("7 % -3"))
end)

it("10 % -3 = 1", function()
  assert.are.equal(1, eval_js("10 % -3"))
end)

-- Both negative
it("-7 % -3 = -1", function()
  assert.are.equal(-1, eval_js("-7 % -3"))
end)

it("-10 % -3 = -1", function()
  assert.are.equal(-1, eval_js("-10 % -3"))
end)

-- Float operands
it("5.5 % 2.5 = 0.5", function()
  assert.are.equal(0.5, eval_js("5.5 % 2.5"))
end)

it("-5.5 % 2.5 = -0.5", function()
  assert.are.equal(-0.5, eval_js("-5.5 % 2.5"))
end)

it("5.5 % -2.5 = 0.5", function()
  assert.are.equal(0.5, eval_js("5.5 % -2.5"))
end)

-- Division by zero → NaN (Lua would crash)
it("1 % 0 = NaN", function()
  assert_nan(eval_js("1 % 0"))
end)

it("0 % 0 = NaN", function()
  assert_nan(eval_js("0 % 0"))
end)

it("-1 % 0 = NaN", function()
  assert_nan(eval_js("-1 % 0"))
end)

-- NaN input → NaN
it("NaN % 1 = NaN", function()
  assert_nan(eval_js("(0/0) % 1"))
end)

it("1 % NaN = NaN", function()
  assert_nan(eval_js("1 % (0/0)"))
end)

-- Infinity dividend → NaN
it("Infinity % 1 = NaN", function()
  assert_nan(eval_js("(1/0) % 1"))
end)

it("-Infinity % 1 = NaN", function()
  assert_nan(eval_js("(-1/0) % 1"))
end)

-- Infinity divisor → dividend
it("1 % Infinity = 1", function()
  assert.are.equal(1, eval_js("1 % (1/0)"))
end)

it("5 % Infinity = 5", function()
  assert.are.equal(5, eval_js("5 % (1/0)"))
end)

it("-5 % Infinity = -5", function()
  assert.are.equal(-5, eval_js("-5 % (1/0)"))
end)

it("1 % -Infinity = 1", function()
  assert.are.equal(1, eval_js("1 % (-1/0)"))
end)

it("-5 % -Infinity = -5", function()
  assert.are.equal(-5, eval_js("-5 % (-1/0)"))
end)

-- Infinity % Infinity → NaN
it("Infinity % Infinity = NaN", function()
  assert_nan(eval_js("(1/0) % (1/0)"))
end)

-- -0 dividend → -0
it("-0 % 5 = -0", function()
  assert_minus_zero(eval_js("(-0) % 5"))
end)

it("-0 % -5 = -0", function()
  assert_minus_zero(eval_js("(-0) % (-5)"))
end)

-- +0 dividend → +0
it("0 % 5 = 0", function()
  local r = eval_js("0 % 5")
  assert.are.equal(0, r)
  assert(1 / r > 0, "expected +0")
end)

-- -0 % 0 → NaN (divisor is 0)
it("-0 % 0 = NaN", function()
  assert_nan(eval_js("(-0) % 0"))
end)

-- %= compound assignment
it("x %= 3 uses _ljs_mod with ToNumber", function()
  local code = expr_code("x %= 3")
  assert.are.equal("x = _ljs_mod(_ljs_to_number(x), _ljs_to_number(3))", code)
end)

it("%= compound assignment runtime", function()
  local output = run_js("let x = -7; x %= 3; console.log(x);")
  assert.are.equal("-1", output:gsub("%s+", ""))
end)

-- Full end-to-end
it("% in expression context", function()
  local output = run_js("console.log(-7 % 3);")
  assert.are.equal("-1", output:gsub("%s+", ""))
end)

it("% in variable assignment", function()
  local output = run_js("let r = 7 % -3; console.log(r);")
  assert.are.equal("1", output:gsub("%s+", ""))
end)
