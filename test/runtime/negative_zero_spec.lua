local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

local function assert_minus_zero(val, msg)
  msg = msg or ""
  assert(val == 0, msg .. " expected ±0, got " .. tostring(val))
  assert(1 / val < 0, msg .. " expected -0, got +0")
end

local function assert_plus_zero(val, msg)
  msg = msg or ""
  assert(val == 0, msg .. " expected ±0, got " .. tostring(val))
  assert(1 / val > 0, msg .. " expected +0, got -0")
end

it("multiply: 0 * -1 produces -0", function()
  assert_minus_zero(eval_js("0 * -1"), "0 * -1")
end)

it("multiply: -1 * 0 produces -0", function()
  assert_minus_zero(eval_js("-1 * 0"), "-1 * 0")
end)

it("multiply: -0 * 1 produces -0", function()
  assert_minus_zero(eval_js("(-0) * 1"), "(-0) * 1")
end)

it("multiply: 0 * 0 produces +0", function()
  assert_plus_zero(eval_js("0 * 0"), "0 * 0")
end)

it("multiply: 2 * 3 = 6 (regression)", function()
  assert.are.equal(6, eval_js("2 * 3"))
end)

it("subtract: -0 - 0 produces -0", function()
  assert_minus_zero(eval_js("(-0) - 0"), "(-0) - 0")
end)

it("subtract: 0 - 0 produces +0", function()
  assert_plus_zero(eval_js("0 - 0"), "0 - 0")
end)

it("subtract: 5 - 3 = 2 (regression)", function()
  assert.are.equal(2, eval_js("5 - 3"))
end)

it("add: -0 + -0 produces -0", function()
  assert_minus_zero(eval_js("(-0) + (-0)"), "(-0) + (-0)")
end)

it("add: 0 + 0 produces +0", function()
  assert_plus_zero(eval_js("0 + 0"), "0 + 0")
end)

it("add: 2 + 3 = 5 (regression)", function()
  assert.are.equal(5, eval_js("2 + 3"))
end)

it("unary minus: -0 produces -0", function()
  assert_minus_zero(eval_js("-0"), "-0")
end)

it("unary minus: -x where x is integer 0 produces -0", function()
  assert_minus_zero(eval_js("(function() { var x = 0; return -x; })()"), "-(integer 0)")
end)

it("unary minus: -(-0) produces +0", function()
  assert_plus_zero(eval_js("-(-0)"), "-(-0)")
end)

it("unary minus: -5 produces -5 (regression)", function()
  assert.are.equal(-5, eval_js("-5"))
end)

it("pow: (-0) ** 3 produces -0", function()
  assert_minus_zero(eval_js("(-0) ** 3"), "(-0) ** 3")
end)

it("pow: (-0) ** 2 produces +0", function()
  assert_plus_zero(eval_js("(-0) ** 2"), "(-0) ** 2")
end)

it("pow: 0 ** 3 produces +0", function()
  assert_plus_zero(eval_js("0 ** 3"), "0 ** 3")
end)

it("pow: 2 ** 3 = 8 (regression)", function()
  assert.are.equal(8, eval_js("2 ** 3"))
end)

-- ============================================================================
-- Console display (matches Node.js behavior)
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

it("console.log(-0) displays '-0'", function()
  local out = capture_stdout(function()
    exec_js("console.log(-0);")
  end)
  assert.are.equal("-0\n", out)
end)

it("console.log(0 * -1) displays '-0'", function()
  local out = capture_stdout(function()
    exec_js("console.log(0 * -1);")
  end)
  assert.are.equal("-0\n", out)
end)

-- ============================================================================
-- String/toString regression (spec: both +0 and -0 stringify to "0")
-- ============================================================================

it("String(-0) returns '0' (regression)", function()
  assert.are.equal("0", eval_js("String(-0)"))
end)

it("(-0).toString() returns '0' (regression)", function()
  assert.are.equal("0", eval_js("(-0).toString()"))
end)

it("String(0 * -1) returns '0'", function()
  assert.are.equal("0", eval_js("String(0 * -1)"))
end)

-- ============================================================================
-- Object.is still distinguishes ±0
-- ============================================================================

it("Object.is(0, 0 * -1) returns false", function()
  assert.are.equal(false, eval_js("Object.is(0, 0 * -1)"))
end)

it("Object.is(-0, 0 * -1) returns true", function()
  assert.are.equal(true, eval_js("Object.is(-0, 0 * -1)"))
end)

-- ============================================================================
-- Mixed operations (end-to-end)
-- ============================================================================

it("(0 * -1) % 5 produces -0", function()
  assert_minus_zero(eval_js("(0 * -1) % 5"), "(0 * -1) % 5")
end)

it("let x = 0; -x * 1 produces -0", function()
  assert_minus_zero(eval_js("(function() { var x = 0; return -x * 1; })()"), "-x * 1")
end)

-- ============================================================================
-- Math.imul (spec: result is never -0)
-- ============================================================================
it("imul: (-0, 7) produces +0", function()
  assert_plus_zero(eval_js("Math.imul(-0, 7)"), "Math.imul(-0, 7)")
end)
it("imul: (7, -0) produces +0", function()
  assert_plus_zero(eval_js("Math.imul(7, -0)"), "Math.imul(7, -0)")
end)
it("imul: (-0, -0) produces +0", function()
  assert_plus_zero(eval_js("Math.imul(-0, -0)"), "Math.imul(-0, -0)")
end)
