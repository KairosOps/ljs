local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

test("Date is defined and typeof is function", function()
  assert_eq(eval_js("typeof Date"), "function")
end)

test("Date.now returns a number", function()
  assert_eq(eval_js("typeof Date.now()"), "number")
end)

test("Date.now returns milliseconds since epoch", function()
  local ms = eval_js("Date.now()")
  assert_eq(ms > 0, true)
  local sec = os.time()
  assert_eq(ms / 1000 > sec - 2 and ms / 1000 < sec + 2, true)
end)

test("new Date() creates a Date object", function()
  assert_eq(eval_js("typeof new Date()"), "object")
end)

test("new Date(milliseconds) stores time value", function()
  assert_eq(exec_js("return new Date(0).getTime();"), 0)
  assert_eq(exec_js("return new Date(1000).getTime();"), 1000)
  assert_eq(exec_js("return new Date(123456789).getTime();"), 123456789)
end)

test("new Date() getTime is close to Date.now()", function()
  assert_eq(
    exec_js([[
    var a = Date.now();
    var b = new Date().getTime();
    return Math.abs(a - b) < 1000;
  ]]),
    true
  )
end)

test("new Date(year, month) constructs from components", function()
  local ms = exec_js("return new Date(2024, 0).getTime();")
  local expected = os.time({ year = 2024, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
  assert_eq(ms, expected)
end)

test("new Date(year, month, day) constructs from components", function()
  local ms = exec_js("return new Date(2024, 0, 15).getTime();")
  local expected = os.time({ year = 2024, month = 1, day = 15, hour = 0, min = 0, sec = 0 }) * 1000
  assert_eq(ms, expected)
end)

test("new Date(year, month, day, hour, min, sec, ms)", function()
  local ms = exec_js("return new Date(2024, 0, 1, 12, 30, 45, 500).getTime();")
  local expected = os.time({ year = 2024, month = 1, day = 1, hour = 12, min = 30, sec = 45 })
      * 1000
    + 500
  assert_eq(ms, expected)
end)

test("Date.prototype.valueOf returns same as getTime", function()
  assert_eq(
    exec_js([[
    var d = new Date(123456);
    return d.valueOf() === d.getTime();
  ]]),
    true
  )
end)

test("Date.prototype.toString returns a string", function()
  assert_eq(eval_js("typeof new Date(0).toString()"), "string")
end)

test("Date.prototype.toString for epoch", function()
  local s = exec_js("return new Date(0).toString();")
  assert_eq(type(s), "string")
  assert_eq(#s > 10, true)
end)

test("Date.prototype.toString contains day/month/year info", function()
  local epoch_ms = os.time({ year = 2024, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
  local s = exec_js("return new Date(" .. epoch_ms .. ").toString();")
  assert_eq(s:find("Jan") ~= nil, true)
  assert_eq(s:find("2024") ~= nil, true)
end)

test("Date called without new returns string", function()
  assert_eq(eval_js("typeof Date()"), "string")
end)

test("Date.prototype.toString Invalid Date for NaN", function()
  assert_eq(eval_js("new Date(NaN).toString()"), "Invalid Date")
end)

test("new Date(dateString) parses ISO 8601 with Z", function()
  assert_eq(exec_js("return new Date('2024-01-01T00:00:00Z').getTime();"), 1704067200000)
end)

test("new Date(dateString) parses ISO 8601 with offset", function()
  assert_eq(exec_js("return new Date('2024-01-01T03:00:00+03:00').getTime();"), 1704067200000)
end)

test("new Date(dateString) simple date is local time", function()
  local ms = exec_js("return new Date('2024-06-15').getTime();")
  local expected = os.time({ year = 2024, month = 6, day = 15, hour = 0, min = 0, sec = 0 }) * 1000
  assert_eq(ms, expected)
end)

test("instanceof checks", function()
  assert_eq(exec_js("return new Date() instanceof Date;"), true)
end)

test("Date constructor has prototype", function()
  assert_eq(eval_js("typeof Date.prototype"), "object")
  assert_eq(eval_js("Date.prototype.constructor === Date"), true)
end)

test("Date.parse static method", function()
  assert_eq(exec_js("return Date.parse('2024-01-01T00:00:00Z');"), 1704067200000)
end)

test("new Date(ms) negative values", function()
  assert_eq(exec_js("return new Date(-1000).getTime();"), -1000)
end)

test("new Date(50, 0) year 0-99 maps to 1900+y", function()
  local ms = exec_js("return new Date(50, 0).getTime();")
  local expected = os.time({ year = 1950, month = 1, day = 1, hour = 0, min = 0, sec = 0 }) * 1000
  assert_eq(ms, expected)
end)

test("new Date(NaN).toISOString() throws RangeError", function()
  local ok, err = pcall(exec_js, "return new Date(NaN).toISOString();")
  assert(not ok, "expected RangeError")
  assert(err.name == "RangeError", "expected RangeError, got: " .. tostring(err.name))
end)

test("Date.parse('invalid') returns NaN", function()
  local val = eval_js("Date.parse('invalid')")
  assert(val ~= val, "Date.parse('invalid') should be NaN")
end)

test("new Date(anotherDate) copies time value", function()
  assert_eq(exec_js("var d = new Date(123456); return new Date(d).getTime();"), 123456)
end)
