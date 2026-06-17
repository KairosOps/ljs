local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

it("Date is defined and typeof is function", function()
  assert.are.equal("function", eval_js("typeof Date"))
end)

it("Date.now returns a number", function()
  assert.are.equal("number", eval_js("typeof Date.now()"))
end)

it("Date.now returns milliseconds since epoch", function()
  local ms = eval_js("Date.now()")
  assert.are.equal(true, ms > 0)
  local sec = os.time()
  assert.are.equal(true, ms / 1000 > sec - 2 and ms / 1000 < sec + 2)
end)

it("new Date() creates a Date object", function()
  assert.are.equal("object", eval_js("typeof new Date()"))
end)

it("new Date(milliseconds) stores time value", function()
  assert.are.equal(0, exec_js("return new Date(0).getTime();"))
  assert.are.equal(1000, exec_js("return new Date(1000).getTime();"))
  assert.are.equal(123456789, exec_js("return new Date(123456789).getTime();"))
end)

it("new Date() getTime is close to Date.now()", function()
  assert.are.equal(
    true,
    exec_js([[
  var a = Date.now();
  var b = new Date().getTime();
  return Math.abs(a - b) < 1000;
    ]])
  )
end)

it("new Date(year, month) constructs from components", function()
  local ms = exec_js("return new Date(2024, 0).getTime();")
  local expected = os.time({ year = 2024, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
  assert.are.equal(expected, ms)
end)

it("new Date(year, month, day) constructs from components", function()
  local ms = exec_js("return new Date(2024, 0, 15).getTime();")
  local expected = os.time({ year = 2024, month = 1, day = 15, hour = 0, min = 0, sec = 0 }) * 1000
  assert.are.equal(expected, ms)
end)

it("new Date(year, month, day, hour, min, sec, ms)", function()
  local ms = exec_js("return new Date(2024, 0, 1, 12, 30, 45, 500).getTime();")
  local expected = os.time({ year = 2024, month = 1, day = 1, hour = 12, min = 30, sec = 45 })
      * 1000
    + 500
  assert.are.equal(expected, ms)
end)

it("Date.prototype.valueOf returns same as getTime", function()
  assert.are.equal(
    true,
    exec_js([[
  var d = new Date(123456);
  return d.valueOf() === d.getTime();
    ]])
  )
end)

it("Date.prototype.toString returns a string", function()
  assert.are.equal("string", eval_js("typeof new Date(0).toString()"))
end)

it("Date.prototype.toString for epoch", function()
  local s = exec_js("return new Date(0).toString();")
  assert.are.equal("string", type(s))
  assert.are.equal(true, #s > 10)
end)

it("Date.prototype.toString contains day/month/year info", function()
  local epoch_ms = os.time({ year = 2024, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
  local s = exec_js("return new Date(" .. epoch_ms .. ").toString();")
  assert.are.equal(true, s:find("Jan") ~= nil)
  assert.are.equal(true, s:find("2024") ~= nil)
end)

it("Date called without new returns string", function()
  assert.are.equal("string", eval_js("typeof Date()"))
end)

it("Date.prototype.toString Invalid Date for NaN", function()
  assert.are.equal("Invalid Date", eval_js("new Date(NaN).toString()"))
end)

it("new Date(dateString) parses ISO 8601 with Z", function()
  assert.are.equal(1704067200000, exec_js("return new Date('2024-01-01T00:00:00Z').getTime();"))
end)

it("new Date(dateString) parses ISO 8601 with offset", function()
  assert.are.equal(
    1704067200000,
    exec_js("return new Date('2024-01-01T03:00:00+03:00').getTime();")
  )
end)

it("new Date(dateString) simple date is local time", function()
  local ms = exec_js("return new Date('2024-06-15').getTime();")
  local expected = os.time({ year = 2024, month = 6, day = 15, hour = 0, min = 0, sec = 0 }) * 1000
  assert.are.equal(expected, ms)
end)

it("instanceof checks", function()
  assert.are.equal(true, exec_js("return new Date() instanceof Date;"))
end)

it("Date constructor has prototype", function()
  assert.are.equal("object", eval_js("typeof Date.prototype"))
  assert.are.equal(true, eval_js("Date.prototype.constructor === Date"))
end)

it("Date.parse static method", function()
  assert.are.equal(1704067200000, exec_js("return Date.parse('2024-01-01T00:00:00Z');"))
end)

it("new Date(ms) negative values", function()
  assert.are.equal(-1000, exec_js("return new Date(-1000).getTime();"))
end)

it("new Date(50, 0) year 0-99 maps to 1900+y", function()
  local ms = exec_js("return new Date(50, 0).getTime();")
  local expected = os.time({ year = 1950, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
  assert.are.equal(expected, ms)
end)

describe("Date constructor with non-finite year", function()
  it("new Date(Infinity, 0) is Invalid Date (NaN)", function()
    local val = eval_js("new Date(Infinity, 0).getTime()")
    assert(val ~= val, "expected NaN")
  end)

  it("new Date(-Infinity, 0) is Invalid Date (NaN)", function()
    local val = eval_js("new Date(-Infinity, 0).getTime()")
    assert(val ~= val, "expected NaN")
  end)

  it("new Date(NaN, 0) is Invalid Date (NaN)", function()
    local val = eval_js("new Date(NaN, 0).getTime()")
    assert(val ~= val, "expected NaN")
  end)

  it("new Date(Infinity, 0).toString() is 'Invalid Date'", function()
    assert.are.equal("Invalid Date", eval_js("new Date(Infinity, 0).toString()"))
  end)
end)

it("new Date(NaN).toISOString() throws RangeError", function()
  local ok, err = pcall(exec_js, "return new Date(NaN).toISOString();")
  assert(not ok, "expected RangeError")
  assert(err.name == "RangeError", "expected RangeError, got: " .. tostring(err.name))
end)

it("Date.parse('invalid') returns NaN", function()
  local val = eval_js("Date.parse('invalid')")
  assert(val ~= val, "Date.parse('invalid') should be NaN")
end)

it("new Date(anotherDate) copies time value", function()
  assert.are.equal(123456, exec_js("var d = new Date(123456); return new Date(d).getTime();"))
end)

describe("Date.prototype.getYear", function()
  it("returns year - 1900 for 1899", function()
    assert.are.equal(-1, exec_js("return new Date(1899, 0).getYear();"))
  end)

  it("returns 0 for 1900", function()
    assert.are.equal(0, exec_js("return new Date(1900, 0).getYear();"))
  end)

  it("returns 70 for 1970", function()
    assert.are.equal(70, exec_js("return new Date(1970, 0).getYear();"))
  end)

  it("returns 100 for 2000", function()
    assert.are.equal(100, exec_js("return new Date(2000, 0).getYear();"))
  end)

  it("returns NaN for invalid date", function()
    local val = eval_js("new Date(NaN).getYear()")
    assert(val ~= val, "expected NaN")
  end)

  it("throws TypeError on non-Date this", function()
    local ok, err = pcall(exec_js, "Date.prototype.getYear.call({})")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  end)
end)

describe("Date.prototype.setYear", function()
  it("sets year with absolute value >= 100", function()
    local result = exec_js([[
      var d = new Date(1970, 0);
      d.setYear(2000);
      return d.getTime();
    ]])
    local expected = os.time({ year = 2000, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
    assert.are.equal(expected, result)
  end)

  it("maps 0-99 to 1900+year", function()
    local result = exec_js([[
      var d = new Date(1970, 0);
      d.setYear(71);
      return d.getTime();
    ]])
    local expected = os.time({ year = 1971, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
    assert.are.equal(expected, result)
  end)

  it("returns the new timestamp", function()
    local expected = os.time({ year = 1971, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
    assert.are.equal(
      expected,
      exec_js([[
      var d = new Date(1970, 0);
      return d.setYear(71);
    ]])
    )
  end)

  it("returns NaN for NaN year", function()
    local val = exec_js([[
      var d = new Date(0);
      return d.setYear(NaN);
    ]])
    assert(val ~= val, "expected NaN")
  end)

  it("sets NaN when year is NaN", function()
    local val = exec_js([[
      var d = new Date(0);
      d.setYear(NaN);
      return d.getTime();
    ]])
    assert(val ~= val, "expected NaN")
  end)

  it("returns NaN for Infinity year", function()
    local val = exec_js([[ var d = new Date(0); return d.setYear(Infinity); ]])
    assert(val ~= val, "expected NaN")
  end)

  it("returns NaN for -Infinity year", function()
    local val = exec_js([[ var d = new Date(0); return d.setYear(-Infinity); ]])
    assert(val ~= val, "expected NaN")
  end)

  it("sets NaN when year is Infinity", function()
    local val = exec_js([[ var d = new Date(0); d.setYear(Infinity); return d.getTime(); ]])
    assert(val ~= val, "expected NaN")
  end)

  it("sets NaN when year is -Infinity", function()
    local val = exec_js([[ var d = new Date(0); d.setYear(-Infinity); return d.getTime(); ]])
    assert(val ~= val, "expected NaN")
  end)

  it("uses epoch local time when date is NaN", function()
    local result = exec_js([[
      var d = new Date(NaN);
      d.setYear(71);
      return d.getTime();
    ]])
    local expected = os.time({ year = 1971, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
    assert.are.equal(expected, result)
  end)

  it("preserves month/day/time when changing year", function()
    local result = exec_js([[
      var d = new Date(1970, 1, 2, 3, 4, 5);
      d.setYear(71);
      return d.getTime();
    ]])
    local expected = os.time({ year = 1971, month = 2, day = 2, hour = 3, min = 4, sec = 5 }) * 1000
    assert.are.equal(expected, result)
  end)

  it("throws TypeError on non-Date this", function()
    local ok, err = pcall(exec_js, "Date.prototype.setYear.call({}, 2000)")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  end)
end)

-- ECMA-262 §21.4.1.28 MakeDay step 1 and §21.4.1.27 MakeTime step 1:
-- any non-finite component short-circuits to a NaN time value.
describe("Date constructor with non-finite args (issue #1095)", function()
  -- Crash-repro slots: month, day, hour, min, sec are passed to os.time.
  local slots = {
    { name = "month", expr = "new Date(2024, %s).getTime()" },
    { name = "day", expr = "new Date(2024, 0, %s).getTime()" },
    { name = "hour", expr = "new Date(2024, 0, 1, %s).getTime()" },
    { name = "min", expr = "new Date(2024, 0, 1, 0, %s).getTime()" },
    { name = "sec", expr = "new Date(2024, 0, 1, 0, 0, %s).getTime()" },
  }
  local nonfinite = { "Infinity", "-Infinity", "NaN" }

  for _, slot in ipairs(slots) do
    for _, nf in ipairs(nonfinite) do
      it(("non-finite %s = %s yields NaN"):format(slot.name, nf), function()
        local val = eval_js((slot.expr):format(nf))
        assert(val ~= val, "expected NaN")
      end)
    end
  end

  -- ms slot: already returns NaN via _ljs_time_clip; guard for spec
  -- consistency and regression safety (MakeTime step 1 includes ms).
  for _, nf in ipairs(nonfinite) do
    it(("non-finite ms = %s yields NaN"):format(nf), function()
      local val = eval_js(("new Date(2024, 0, 1, 0, 0, 0, %s).getTime()"):format(nf))
      assert(val ~= val, "expected NaN")
    end)
  end

  it("non-finite month toString is 'Invalid Date'", function()
    assert.are.equal("Invalid Date", eval_js("new Date(2024, Infinity).toString()"))
  end)

  it("finite all-seven args still work (regression)", function()
    local ms = exec_js("return new Date(2024, 0, 1, 12, 30, 45, 500).getTime();")
    local expected = os.time({ year = 2024, month = 1, day = 1, hour = 12, min = 30, sec = 45 })
        * 1000
      + 500
    assert.are.equal(expected, ms)
  end)

  it("finite year 0-99 still maps to 1900+y (regression)", function()
    local ms = exec_js("return new Date(50, 0).getTime();")
    local expected = os.time({ year = 1950, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
    assert.are.equal(expected, ms)
  end)
end)
