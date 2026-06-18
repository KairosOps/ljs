local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

it("Number.prototype.toLocaleString: has own property toLocaleString", function()
  assert.are.equal(true, eval_js("Number.prototype.hasOwnProperty('toLocaleString')"))
end)

it("Number.prototype.toLocaleString: (42).toLocaleString() returns '42'", function()
  assert.are.equal("42", exec_js("return (42).toLocaleString();"))
end)

it("Number.prototype.toLocaleString: new Number(3.14).toLocaleString() returns '3.14'", function()
  assert.are.equal("3.14", exec_js("return new Number(3.14).toLocaleString();"))
end)

it("Number.prototype.toLocaleString: NaN/Infinity", function()
  assert.are.equal("NaN", exec_js("return NaN.toLocaleString();"))
  assert.are.equal("Infinity", exec_js("return Infinity.toLocaleString();"))
  assert.are.equal("-Infinity", exec_js("return (-Infinity).toLocaleString();"))
end)

it("Number.prototype.toLocaleString: negative and zero", function()
  assert.are.equal("-42", exec_js("return (-42).toLocaleString();"))
  assert.are.equal("0", exec_js("return (0).toLocaleString();"))
end)

it("Number.prototype.toLocaleString: TypeError for non-number this", function()
  local _, err = pcall(exec_js, "return Number.prototype.toLocaleString.call({});")
  assert.are.equal("TypeError", err.name)
end)

it("Number.prototype.valueOf: returns primitive value", function()
  assert.are.equal(42, exec_js("return (42).valueOf();"))
  assert.are.equal(42, exec_js("return new Number(42).valueOf();"))
end)

it("Number.prototype.valueOf: TypeError for non-number this", function()
  local _, err = pcall(exec_js, "return Number.prototype.valueOf.call({});")
  assert.are.equal("TypeError", err.name)
  local _, err2 = pcall(exec_js, "return Number.prototype.valueOf.call(new String('abc'));")
  assert.are.equal("TypeError", err2.name)
  local _, err3 = pcall(exec_js, "return Number.prototype.valueOf.call(true);")
  assert.are.equal("TypeError", err3.name)
  local _, err4 = pcall(exec_js, "return Number.prototype.valueOf.call(new Boolean(true));")
  assert.are.equal("TypeError", err4.name)
end)

it("Number.prototype.toExponential: auto precision", function()
  assert.are.equal("4.2e+1", exec_js("return (42).toExponential();"))
  assert.are.equal("0e+0", exec_js("return (0).toExponential();"))
  assert.are.equal("1e+2", exec_js("return (100).toExponential();"))
  assert.are.equal("1e-7", exec_js("return (0.0000001).toExponential();"))
  assert.are.equal("3.0000000000000004e-1", exec_js("return (0.1 + 0.2).toExponential();"))
end)

it("Number.prototype.toExponential: with fractionDigits", function()
  assert.are.equal("4.20e+1", exec_js("return (42).toExponential(2);"))
  assert.are.equal("4e+1", exec_js("return (42).toExponential(0);"))
  assert.are.equal("0.00e+0", exec_js("return (0).toExponential(2);"))
  assert.are.equal("1.23e-3", exec_js("return (0.00123).toExponential(2);"))
  assert.are.equal("1.23e+5", exec_js("return (123456).toExponential(2);"))
  assert.are.equal("1e+0", exec_js("return (1).toExponential(0);"))
  assert.are.equal("1." .. string.rep("0", 100) .. "e+0", exec_js("return (1).toExponential(100);"))
end)

it("Number.prototype.toExponential: NaN, Infinity, negatives", function()
  assert.are.equal("NaN", exec_js("return NaN.toExponential();"))
  assert.are.equal("Infinity", exec_js("return Infinity.toExponential();"))
  assert.are.equal("-Infinity", exec_js("return (-Infinity).toExponential();"))
  assert.are.equal("-4.20e+1", exec_js("return (-42).toExponential(2);"))
  assert.are.equal("0e+0", exec_js("return (-0).toExponential();"))
  assert.are.equal("0.000e+0", exec_js("return (-0).toExponential(3);"))
end)

it("Number.prototype.toExponential: RangeError", function()
  local _, err = pcall(exec_js, "return (42).toExponential(-1);")
  assert.are.equal("RangeError", err.name)
  local _, err2 = pcall(exec_js, "return (42).toExponential(101);")
  assert.are.equal("RangeError", err2.name)
end)

it("Number.prototype.toExponential: argument coercion", function()
  assert.are.equal("4.2e+1", exec_js("return (42).toExponential(undefined);"))
  assert.are.equal("4e+1", exec_js("return (42).toExponential(NaN);"))
  assert.are.equal("4e+1", exec_js("return (42).toExponential(0.7);"))
  assert.are.equal("4.2e+1", exec_js("return (42).toExponential(true);"))
  assert.are.equal("4e+1", exec_js("return (42).toExponential(false);"))
  local _, err = pcall(exec_js, "return Number.prototype.toExponential.call({});")
  assert.are.equal("TypeError", err.name)
end)

it("Number.prototype.toPrecision: fixed form", function()
  assert.are.equal("42.0", exec_js("return (42).toPrecision(3);"))
  assert.are.equal("42.000", exec_js("return (42).toPrecision(5);"))
  assert.are.equal("0", exec_js("return (0).toPrecision(1);"))
  assert.are.equal("0.0000", exec_js("return (0).toPrecision(5);"))
  assert.are.equal("-42.0", exec_js("return (-42).toPrecision(3);"))
  assert.are.equal("1234.500", exec_js("return (1234.5).toPrecision(7);"))
  assert.are.equal("100", exec_js("return (100).toPrecision(3);"))
  assert.are.equal("0.00100", exec_js("return (0.001).toPrecision(3);"))
end)

it("Number.prototype.toPrecision: exponential form", function()
  assert.are.equal("4e+1", exec_js("return (42).toPrecision(1);"))
  assert.are.equal("1e+2", exec_js("return (100).toPrecision(1);"))
  assert.are.equal("1e+1", exec_js("return (10).toPrecision(1);"))
  assert.are.equal("1.00e-7", exec_js("return (0.0000001).toPrecision(3);"))
  assert.are.equal("1e-7", exec_js("return (0.0000001).toPrecision(1);"))
  assert.are.equal("0.00000100", exec_js("return (0.000001).toPrecision(3);"))
  assert.are.equal("0.000001", exec_js("return (0.000001).toPrecision(1);"))
  assert.are.equal("5e-7", exec_js("return (0.0000005).toPrecision(1);"))
end)

it("Number.prototype.toPrecision: undefined precision returns ToString", function()
  assert.are.equal("42", exec_js("return (42).toPrecision();"))
  assert.are.equal("42", exec_js("return (42).toPrecision(undefined);"))
  assert.are.equal("4e+1", exec_js("return (42).toPrecision(true);"))
  assert.are.equal("NaN", exec_js("return NaN.toPrecision(1);"))
  assert.are.equal("Infinity", exec_js("return Infinity.toPrecision(1);"))
  assert.are.equal("-Infinity", exec_js("return (-Infinity).toPrecision(1);"))
  assert.are.equal("0", exec_js("return (-0).toPrecision(1);"))
  assert.are.equal("0.00", exec_js("return (-0).toPrecision(3);"))
end)

it("Number.prototype.toPrecision: RangeError and TypeError", function()
  local _, err = pcall(exec_js, "return (42).toPrecision(0);")
  assert.are.equal("RangeError", err.name)
  local _, err2 = pcall(exec_js, "return (42).toPrecision(101);")
  assert.are.equal("RangeError", err2.name)
  local _, err3 = pcall(exec_js, "return (42).toPrecision(-1);")
  assert.are.equal("RangeError", err3.name)
  local _, err4 = pcall(exec_js, "return Number.prototype.toPrecision.call({});")
  assert.are.equal("TypeError", err4.name)
end)

-- ============================================================================
-- Number.isNaN (ECMA-262 §21.1.2.4)
-- ============================================================================

it("Number.isNaN(NaN) is true", function()
  assert.are.equal(true, eval_js("Number.isNaN(NaN)"))
end)

it("Number.isNaN(0/0) is true", function()
  assert.are.equal(true, eval_js("Number.isNaN(0/0)"))
end)

it("Number.isNaN(42) is false", function()
  assert.are.equal(false, eval_js("Number.isNaN(42)"))
end)

it("Number.isNaN(Infinity) is false", function()
  assert.are.equal(false, eval_js("Number.isNaN(Infinity)"))
end)

it("Number.isNaN(-Infinity) is false", function()
  assert.are.equal(false, eval_js("Number.isNaN(-Infinity)"))
end)

it("Number.isNaN('NaN') is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isNaN('NaN')"))
end)

it("Number.isNaN(undefined) is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isNaN(undefined)"))
end)

it("Number.isNaN('hello') is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isNaN('hello')"))
end)

it("Number.isNaN(true) is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isNaN(true)"))
end)

it("Number.isNaN(null) is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isNaN(null)"))
end)

-- ============================================================================
-- Number.isFinite (ECMA-262 §21.1.2.2)
-- ============================================================================

it("Number.isFinite(42) is true", function()
  assert.are.equal(true, eval_js("Number.isFinite(42)"))
end)

it("Number.isFinite(0) is true", function()
  assert.are.equal(true, eval_js("Number.isFinite(0)"))
end)

it("Number.isFinite(Infinity) is false", function()
  assert.are.equal(false, eval_js("Number.isFinite(Infinity)"))
end)

it("Number.isFinite(-Infinity) is false", function()
  assert.are.equal(false, eval_js("Number.isFinite(-Infinity)"))
end)

it("Number.isFinite(NaN) is false", function()
  assert.are.equal(false, eval_js("Number.isFinite(NaN)"))
end)

it("Number.isFinite('42') is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isFinite('42')"))
end)

it("Number.isFinite(null) is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isFinite(null)"))
end)

it("Number.isFinite(undefined) is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isFinite(undefined)"))
end)

-- ============================================================================
-- Number.parseInt (ECMA-262 §21.1.2.13)
-- ============================================================================

it("Number.parseInt('42') is 42", function()
  assert.are.equal(42, eval_js("Number.parseInt('42')"))
end)

it("Number.parseInt('FF', 16) is 255", function()
  assert.are.equal(255, eval_js("Number.parseInt('FF', 16)"))
end)

it("typeof Number.parseInt is 'function'", function()
  assert.are.equal("function", eval_js("typeof Number.parseInt"))
end)

-- ============================================================================
-- Number.parseFloat (ECMA-262 §21.1.2.12)
-- ============================================================================

it("Number.parseFloat('3.14abc') is 3.14", function()
  assert.are.equal(3.14, eval_js("Number.parseFloat('3.14abc')"))
end)

it("Number.parseFloat === parseFloat is true", function()
  assert.are.equal(true, eval_js("Number.parseFloat === parseFloat"))
end)

-- ============================================================================
-- Number.prototype.toFixed (ECMA-262 §21.1.3.3)
-- ============================================================================

it("Number.prototype.toFixed: (3.14159).toFixed(2) returns '3.14'", function()
  assert.are.equal("3.14", exec_js("return (3.14159).toFixed(2);"))
end)

it("Number.prototype.toFixed: basic cases", function()
  assert.are.equal("3", exec_js("return (3.14159).toFixed(0);"))
  assert.are.equal("42.5", exec_js("return (42.5).toFixed(1);"))
  assert.are.equal("42", exec_js("return (42).toFixed();"))
  assert.are.equal("100", exec_js("return (100).toFixed(0);"))
  assert.are.equal("-1.2", exec_js("return (-1.23).toFixed(1);"))
end)

it("Number.prototype.toFixed: rounding with carry", function()
  assert.are.equal("10.0", exec_js("return (9.99).toFixed(1);"))
  assert.are.equal("1", exec_js("return (0.6).toFixed(0);"))
end)

it("Number.prototype.toFixed: round half toward +Infinity on tie", function()
  assert.are.equal("-3", exec_js("return (-2.5).toFixed(0);"))
  assert.are.equal("3", exec_js("return (2.5).toFixed(0);"))
  assert.are.equal("1", exec_js("return (0.5).toFixed(0);"))
end)

it("Number.prototype.toFixed: zero padding", function()
  assert.are.equal("0.00000", exec_js("return (0).toFixed(5);"))
  assert.are.equal("0.0001", exec_js("return (0.0001).toFixed(4);"))
end)

it("Number.prototype.toFixed: negative zero", function()
  assert.are.equal("0", exec_js("return (-0).toFixed(0);"))
end)

it("Number.prototype.toFixed: special values NaN, Infinity", function()
  assert.are.equal("NaN", exec_js("return NaN.toFixed();"))
  assert.are.equal("Infinity", exec_js("return Infinity.toFixed();"))
  assert.are.equal("-Infinity", exec_js("return (-Infinity).toFixed(2);"))
end)

it("Number.prototype.toFixed: large number below 1e21", function()
  assert.are.equal("100000000000000000000", exec_js("return (1e20).toFixed(0);"))
end)

it("Number.prototype.toFixed: x >= 1e21 uses ToString", function()
  assert.are.equal("1e+21", exec_js("return (1e21).toFixed(0);"))
  assert.are.equal("1e+21", exec_js("return (1e21).toFixed(2);"))
end)

it("Number.prototype.toFixed: RangeError for invalid fractionDigits", function()
  local _, err = pcall(exec_js, "return (1).toFixed(-1);")
  assert.are.equal("RangeError", err.name)
  local _, err2 = pcall(exec_js, "return (1).toFixed(101);")
  assert.are.equal("RangeError", err2.name)
end)

it("Number.prototype.toFixed: TypeError for non-number this", function()
  local _, err = pcall(exec_js, "return Number.prototype.toFixed.call({});")
  assert.are.equal("TypeError", err.name)
end)

it("Number.prototype.toFixed.length is 1", function()
  assert.are.equal(1, eval_js("Number.prototype.toFixed.length"))
end)

it("Number.prototype.toFixed: (3).toFixed(100) returns correct long precision", function()
  local expected = "3." .. string.rep("0", 100)
  assert.are.equal(expected, exec_js("return (3).toFixed(100);"))
end)

-- ============================================================================
-- Number.isInteger (ECMA-262 §21.1.2.3)
-- ============================================================================

it("Number.isInteger(1) is true", function()
  assert.are.equal(true, eval_js("Number.isInteger(1)"))
end)

it("Number.isInteger(1.0) is true", function()
  assert.are.equal(true, eval_js("Number.isInteger(1.0)"))
end)

it("Number.isInteger(1.5) is false", function()
  assert.are.equal(false, eval_js("Number.isInteger(1.5)"))
end)

it("Number.isInteger(0) is true", function()
  assert.are.equal(true, eval_js("Number.isInteger(0)"))
end)

it("Number.isInteger(-0) is true", function()
  assert.are.equal(true, eval_js("Number.isInteger(-0)"))
end)

it("Number.isInteger(NaN) is false", function()
  assert.are.equal(false, eval_js("Number.isInteger(NaN)"))
end)

it("Number.isInteger(Infinity) is false", function()
  assert.are.equal(false, eval_js("Number.isInteger(Infinity)"))
end)

it("Number.isInteger(-Infinity) is false", function()
  assert.are.equal(false, eval_js("Number.isInteger(-Infinity)"))
end)

it("Number.isInteger('1') is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isInteger('1')"))
end)

it("Number.isInteger(null) is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isInteger(null)"))
end)

it("Number.isInteger(undefined) is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isInteger(undefined)"))
end)

it("Number.isInteger(true) is false (no coercion)", function()
  assert.are.equal(false, eval_js("Number.isInteger(true)"))
end)

it("Number.isInteger(-42) is true", function()
  assert.are.equal(true, eval_js("Number.isInteger(-42)"))
end)

it("Number.isInteger(9007199254740992) is true", function()
  assert.are.equal(true, eval_js("Number.isInteger(9007199254740992)"))
end)

-- ============================================================================
-- Number static constants (ECMA-262 §21.1.2.1, §21.1.2.6–11, §21.1.2.14)
-- ============================================================================

it("Number.POSITIVE_INFINITY === Infinity", function()
  assert.are.equal(true, eval_js("Number.POSITIVE_INFINITY === Infinity"))
end)

it("Number.NEGATIVE_INFINITY === -Infinity", function()
  assert.are.equal(true, eval_js("Number.NEGATIVE_INFINITY === -Infinity"))
end)

it("Number.MAX_VALUE is 1.7976931348623157e+308", function()
  assert.are.equal(true, eval_js("Number.MAX_VALUE === 1.7976931348623157e+308"))
end)

it("Number.MIN_VALUE is 5e-324", function()
  assert.are.equal(true, eval_js("Number.MIN_VALUE === 5e-324"))
end)

it("Number.MAX_SAFE_INTEGER is 9007199254740991", function()
  assert.are.equal(true, eval_js("Number.MAX_SAFE_INTEGER === 9007199254740991"))
end)

it("Number.MIN_SAFE_INTEGER is -9007199254740991", function()
  assert.are.equal(true, eval_js("Number.MIN_SAFE_INTEGER === -9007199254740991"))
end)

it("Number.EPSILON is 2.220446049250313e-16", function()
  assert.are.equal(true, eval_js("Number.EPSILON === 2.220446049250313e-16"))
end)

it("Number.NaN is NaN", function()
  assert.are.equal(true, eval_js("isNaN(Number.NaN)"))
end)

it("Number subclassing", function()
  assert.are.equal(
    true,
    exec_js([[
  class MyNumber extends Number {}
  const n = new MyNumber(42);
  return n.valueOf() === 42 && n instanceof MyNumber && n instanceof Number;
    ]])
  )
end)

-- ============================================================================
-- Number static constant descriptors (#1062)
-- Per ES spec §21.1.2.x (each constant states its attribute triplet verbatim),
-- every Number constant is {writable:false, enumerable:false, configurable:false}.
-- Values verified against Node.js.
-- ============================================================================
describe("Number constant descriptors (#1062)", function()
  local consts = {
    { "EPSILON", 2.220446049250313e-16 },
    { "MAX_SAFE_INTEGER", 9007199254740991 },
    { "MAX_VALUE", 1.7976931348623157e+308 },
    { "MIN_SAFE_INTEGER", -9007199254740991 },
    { "MIN_VALUE", 5e-324 },
    { "NaN", "(0/0)" }, -- special-cased below
    { "NEGATIVE_INFINITY", "(math.huge)" }, -- special-cased below
    { "POSITIVE_INFINITY", "(math.huge)" }, -- special-cased below
  }

  for _, t in ipairs(consts) do
    local name = t[1]

    it("Number." .. name .. " descriptor is non-writable/non-enum/non-configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(Number,'"
        .. name
        .. "');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable;"
      assert.are.equal("false,false,false", exec_js(js))
    end)
  end

  -- Value-correctness guards (regression: descriptors must not corrupt the value).
  it("Number.EPSILON value is unchanged", function()
    assert.are.equal(2.220446049250313e-16, exec_js("return Number.EPSILON;"))
  end)
  it("Number.MAX_SAFE_INTEGER value is unchanged", function()
    assert.are.equal(9007199254740991, exec_js("return Number.MAX_SAFE_INTEGER;"))
  end)
  it("Number.MAX_VALUE value is unchanged", function()
    assert.are.equal(1.7976931348623157e+308, exec_js("return Number.MAX_VALUE;"))
  end)
  it("Number.MIN_SAFE_INTEGER value is unchanged", function()
    assert.are.equal(-9007199254740991, exec_js("return Number.MIN_SAFE_INTEGER;"))
  end)
  it("Number.MIN_VALUE value is unchanged", function()
    assert.are.equal(5e-324, exec_js("return Number.MIN_VALUE;"))
  end)
  it("Number.NaN value is NaN", function()
    assert.are.equal(true, exec_js("return Number.NaN !== Number.NaN;"))
  end)
  it("Number.NEGATIVE_INFINITY value is -Infinity", function()
    assert.are.equal(true, exec_js("return Number.NEGATIVE_INFINITY === -Infinity;"))
  end)
  it("Number.POSITIVE_INFINITY value is Infinity", function()
    assert.are.equal(true, exec_js("return Number.POSITIVE_INFINITY === Infinity;"))
  end)

  -- Enumeration guard: constants must not appear in Object.keys(Number).
  -- (Note: Number.isNaN/isFinite/isInteger are still enumerable today — tracked
  -- by #1184, out of scope here. So Object.keys(Number) is NOT empty; we only
  -- assert the constants are absent.)
  it("Number constants are not enumerable", function()
    assert.are.equal(
      true,
      exec_js([[
      var keys = Object.keys(Number);
      return ["EPSILON","MAX_SAFE_INTEGER","MAX_VALUE","MIN_SAFE_INTEGER",
              "MIN_VALUE","NaN","NEGATIVE_INFINITY","POSITIVE_INFINITY"]
        .every(function(c) { return keys.indexOf(c) === -1; });
    ]])
    )
  end)
end)
