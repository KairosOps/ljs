local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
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
  assert.are.equal(true, exec_js([[
  var a = Date.now();
  var b = new Date().getTime();
  return Math.abs(a - b) < 1000;
    ]]))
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
  assert.are.equal(true, exec_js([[
  var d = new Date(123456);
  return d.valueOf() === d.getTime();
    ]]))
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
  assert.are.equal(1704067200000, exec_js("return new Date('2024-01-01T03:00:00+03:00').getTime();"))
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
