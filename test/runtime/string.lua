local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq, assert_js = R.test, R.assert_eq, R.assert_js
local eval_js, exec_js = R.eval_js, R.exec_js

test("string .length returns correct length", function()
  assert_js('"hello".length', 5)
end)

test("empty string .length is 0", function()
  assert_js('"".length', 0)
end)

test("string bracket indexing returns character", function()
  assert_js('"hello"[0]', "h")
end)

test("string bracket indexing last character", function()
  assert_js('"hello"[4]', "o")
end)

test("string bracket indexing with string numeric key", function()
  assert_eq(exec_js('var s = "hello"; return s["0"];'), "h")
end)

test("string bracket indexing string numeric key mid-string", function()
  assert_eq(exec_js('var s = "hello"; return s["2"];'), "l")
end)

test("string bracket indexing string numeric key OOB returns undefined", function()
  assert_eq(exec_js('var s = "hello"; return s["5"] === undefined;'), true)
end)

test("string bracket indexing string numeric key negative returns undefined", function()
  assert_eq(exec_js('var s = "hello"; return s["-1"] === undefined;'), true)
end)

test("string bracket indexing OOB returns undefined", function()
  assert_eq(exec_js('return "hello"[5] === undefined;'), true)
end)

test("string bracket indexing negative returns undefined", function()
  assert_eq(exec_js('return "hello"[-1] === undefined;'), true)
end)

test("string bracket indexing ASCII returns character", function()
  assert_js('"hello"[1]', "e")
end)

test("string bracket indexing returns code point for 2-byte UTF-8 char", function()
  assert_js('"caf\\u00e9"[3]', "\xc3\xa9")
end)

test("string bracket indexing returns code point for 3-byte UTF-8 char", function()
  assert_js('"\\u65e5\\u672c\\u8a9e"[0]', "\xe6\x97\xa5")
end)

test("string bracket indexing returns code point for second 3-byte char", function()
  assert_js('"\\u65e5\\u672c\\u8a9e"[1]', "\xe6\x9c\xac")
end)

test("string bracket indexing OOB with multi-byte returns undefined", function()
  assert_js('"\\u65e5\\u672c"[10] === undefined', true)
end)

test("string bracket indexing single char returns itself", function()
  assert_js('"a"[0]', "a")
end)

test("string bracket indexing with string key returns UTF-8 code point", function()
  assert_eq(exec_js('var s = "caf\\u00e9"; return s["3"];'), "\xc3\xa9")
end)

test("string toString still works", function()
  assert_js('"hello".toString()', "hello")
end)

test("string valueOf still works", function()
  assert_js('"hello".valueOf()', "hello")
end)

test("string length via variable", function()
  assert_eq(exec_js('var s = "hello"; return s.length;'), 5)
end)

test("string bracket access via variable", function()
  assert_eq(exec_js('var s = "hello"; return s[0];'), "h")
end)

test("string .length via bracket notation", function()
  assert_js('"hello"["length"]', 5)
end)

test("string charCodeAt returns code at index", function()
  assert_js('"A".charCodeAt(0)', 65)
end)

test("string charCodeAt mid-string", function()
  assert_js('"ABC".charCodeAt(2)', 67)
end)

test("string charCodeAt last char", function()
  assert_js('"hello".charCodeAt(4)', 111)
end)

test("string charCodeAt out of range returns NaN", function()
  local result = exec_js('return "hello".charCodeAt(10);')
  assert_eq(result ~= result, true)
end)

test("string charCodeAt negative index returns NaN", function()
  local result = exec_js('return "hello".charCodeAt(-1);')
  assert_eq(result ~= result, true)
end)

test("String.fromCharCode single char", function()
  assert_js("String.fromCharCode(65)", "A")
end)

test("String.fromCharCode multiple chars", function()
  assert_js("String.fromCharCode(72, 101, 108, 108, 111)", "Hello")
end)

test("String.fromCharCode no args returns empty string", function()
  assert_js("String.fromCharCode()", "")
end)

test("string charCodeAt NaN returns first char", function()
  assert_js('"hello".charCodeAt(NaN)', 104)
end)

test("string charCodeAt negative fraction truncates toward zero", function()
  assert_js('"hello".charCodeAt(-0.5)', 104)
end)

test("string charCodeAt positive fraction truncates toward zero", function()
  assert_js('"hello".charCodeAt(0.9)', 104)
end)

test("String.fromCharCode NaN returns null char", function()
  assert_js("String.fromCharCode(NaN)", "\0")
end)

test("String.fromCharCode negative fraction truncates toward zero", function()
  assert_js("String.fromCharCode(-0.5)", "\0")
end)

test("String.fromCharCode(128) produces UTF-8 two-byte encoding", function()
  assert_js("String.fromCharCode(128)", "\xc2\x80")
end)

test("String.fromCharCode(256) produces correct UTF-8", function()
  assert_js("String.fromCharCode(256)", "\xc4\x80")
end)

test("String.fromCharCode(0x4E16) produces three-byte UTF-8", function()
  assert_js("String.fromCharCode(0x4E16)", "\xe4\xb8\x96")
end)

test("String.fromCharCode(65535) produces correct UTF-8", function()
  assert_js("String.fromCharCode(65535)", "\xef\xbf\xbf")
end)

test("String.fromCharCode(-1) wraps via modulo 65536", function()
  assert_js("String.fromCharCode(-1)", "\xef\xbf\xbf")
end)

test("String.fromCharCode(65536) wraps to 0", function()
  assert_js("String.fromCharCode(65536)", "\0")
end)

test("String.fromCharCode(Infinity) returns null char", function()
  assert_js("String.fromCharCode(Infinity)", "\0")
end)

test("String.fromCharCode(-Infinity) returns null char", function()
  assert_js("String.fromCharCode(-Infinity)", "\0")
end)

test("string bracket rejects whitespace-padded index", function()
  assert_js('"hello"[" 1"] === undefined', true)
end)

test("string bracket rejects hex index", function()
  assert_js('"hello"["0x0"] === undefined', true)
end)

test("string bracket rejects exponential index", function()
  assert_js('"hello"["1e0"] === undefined', true)
end)

test("string bracket rejects leading plus index", function()
  assert_js('"hello"["+1"] === undefined', true)
end)

test("string bracket rejects leading zero index", function()
  assert_js('"hello"["01"] === undefined', true)
end)

test("string bracket rejects negative zero index", function()
  assert_js('"hello"["-0"] === undefined', true)
end)

test("string bracket rejects decimal integer index", function()
  assert_js('"hello"["1.0"] === undefined', true)
end)

test("string .length counts UTF-8 code points for 2-byte chars", function()
  assert_js('"caf\\u00e9".length', 4)
end)

test("string .length counts UTF-8 code points for 3-byte chars", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".length', 3)
end)

test("string .length counts mixed ASCII and multibyte", function()
  assert_js('"h\\u00e9llo".length', 5)
end)

test("string .length for empty string is still 0", function()
  assert_js('"".length', 0)
end)

test('"hello world".indexOf("world") returns 6', function()
  assert_js('"hello world".indexOf("world")', 6)
end)

test('"hello world".indexOf("o") returns 4', function()
  assert_js('"hello world".indexOf("o")', 4)
end)

test('"hello world".indexOf("o", 5) returns 7', function()
  assert_js('"hello world".indexOf("o", 5)', 7)
end)

test('"hello".indexOf("x") returns -1', function()
  assert_js('"hello".indexOf("x")', -1)
end)

test('"hello".indexOf("") returns 0', function()
  assert_js('"hello".indexOf("")', 0)
end)

test('"hello".indexOf("", 5) returns 5', function()
  assert_js('"hello".indexOf("", 5)', 5)
end)

test('"hello".indexOf("hello") returns 0', function()
  assert_js('"hello".indexOf("hello")', 0)
end)

test('"hello".indexOf("Hello") returns -1 (case sensitive)', function()
  assert_js('"hello".indexOf("Hello")', -1)
end)

test('"abc".indexOf("abc", 1) returns -1', function()
  assert_js('"abc".indexOf("abc", 1)', -1)
end)

test("indexOf within multibyte string", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".indexOf("\\u672c")', 1)
end)

test("indexOf with position offset into multibyte string", function()
  assert_js('"a\\u00e9b\\u00e9c".indexOf("\\u00e9", 2)', 3)
end)

test("indexOf with no arguments coerces undefined to string", function()
  assert_js('"undefined".indexOf()', 0)
end)

test("indexOf negative position clamped to 0", function()
  assert_js('"hello".indexOf("h", -5)', 0)
end)

test("indexOf NaN position treated as 0", function()
  assert_js('"hello".indexOf("h", NaN)', 0)
end)

test("indexOf Infinity position clamped to length", function()
  assert_js('"hello".indexOf("o", Infinity)', -1)
end)

test("indexOf -Infinity position clamped to 0", function()
  assert_js('"hello".indexOf("h", -Infinity)', 0)
end)

test("indexOf fractional position truncated toward zero", function()
  assert_js('"hello".indexOf("o", 3.9)', 4)
end)
