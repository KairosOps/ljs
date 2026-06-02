local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq, assert_js = R.test, R.assert_eq, R.assert_js
local eval_js, exec_js = R.eval_js, R.exec_js

-- String.prototype.charAt
test("charAt basic", function()
  assert_js('"abc".charAt(0)', "a")
  assert_js('"abc".charAt(1)', "b")
  assert_js('"abc".charAt(2)', "c")
end)

test("charAt OOB returns empty string", function()
  assert_js('"abc".charAt(3)', "")
  assert_js('"abc".charAt(-1)', "")
end)

test("charAt with UTF-8", function()
  assert_js('"caf\\u00e9".charAt(3)', "\xc3\xa9")
  assert_js('"\\u65e5\\u672c\\u8a9e".charAt(1)', "\xe6\x9c\xac")
end)

-- String.prototype.substring
test("substring basic", function()
  assert_js('"hello".substring(0, 2)', "he")
  assert_js('"hello".substring(2, 4)', "ll")
end)

test("substring swaps if start > end", function()
  assert_js('"hello".substring(4, 2)', "ll")
end)

test("substring with negative or NaN treated as 0", function()
  assert_js('"hello".substring(-1, 2)', "he")
  assert_js('"hello".substring(NaN, 2)', "he")
  assert_js('"hello".substring(2, -1)', "he")
end)

test("substring with OOB clamped to length", function()
  assert_js('"hello".substring(0, 10)', "hello")
  assert_js('"hello".substring(10, 0)', "hello")
end)

test("substring with UTF-8", function()
  assert_js('"caf\\u00e9".substring(1, 4)', "af\xc3\xa9")
  assert_js('"\\u65e5\\u672c\\u8a9e".substring(0, 2)', "\xe6\x97\xa5\xe6\x9c\xac")
end)

-- String.prototype.repeat
test("repeat basic", function()
  assert_js('"abc".repeat(3)', "abcabcabc")
end)

test("repeat 0 returns empty", function()
  assert_js('"abc".repeat(0)', "")
end)

test("repeat empty string", function()
  assert_js('"".repeat(5)', "")
end)

test("repeat count is fractional", function()
  assert_js('"a".repeat(2.9)', "aa")
end)

-- String.prototype.padStart
test("padStart basic", function()
  assert_js('"5".padStart(3, "0")', "005")
end)

test("padStart with default space", function()
  assert_js('"hi".padStart(4)', "  hi")
end)

test("padStart with multiple chars filler", function()
  assert_js('"hi".padStart(6, "abc")', "abcahi")
end)

test("padStart with length <= current length", function()
  assert_js('"hello".padStart(3, "x")', "hello")
end)

test("padStart with UTF-8", function()
  assert_js('"\\u65e5".padStart(3, "\\u672c")', "\xe6\x9c\xac\xe6\x9c\xac\xe6\x97\xa5")
end)

-- String.prototype.padEnd
test("padEnd basic", function()
  assert_js('"5".padEnd(3, "0")', "500")
end)

test("padEnd with default space", function()
  assert_js('"hi".padEnd(4)', "hi  ")
end)

test("padEnd with multiple chars filler", function()
  assert_js('"hi".padEnd(6, "abc")', "hiabca")
end)

-- String.prototype.startsWith
test("startsWith basic", function()
  assert_js('"hello".startsWith("he")', true)
  assert_js('"hello".startsWith("lo")', false)
end)

test("startsWith with position", function()
  assert_js('"hello".startsWith("ell", 1)', true)
  assert_js('"hello".startsWith("ell", 2)', false)
end)

test("startsWith with UTF-8", function()
  assert_js('"caf\\u00e9".startsWith("\\u00e9", 3)', true)
end)

-- String.prototype.endsWith
test("endsWith basic", function()
  assert_js('"hello".endsWith("lo")', true)
  assert_js('"hello".endsWith("he")', false)
end)

test("endsWith with endPosition", function()
  assert_js('"hello".endsWith("ell", 4)', true)
  assert_js('"hello".endsWith("ell", 3)', false)
end)

test("endsWith with UTF-8", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".endsWith("\\u8a9e")', true)
end)

-- String.prototype.includes
test("includes basic", function()
  assert_js('"hello".includes("ell")', true)
  assert_js('"hello".includes("world")', false)
end)

test("includes with position", function()
  assert_js('"hello".includes("ell", 1)', true)
  assert_js('"hello".includes("ell", 2)', false)
end)

-- String.prototype.concat
test("concat basic", function()
  assert_js('"a".concat("b", "c")', "abc")
end)

test("concat no args", function()
  assert_js('"a".concat()', "a")
end)

test("concat with non-strings", function()
  assert_js('"a".concat(1, true, null)', "a1truenull")
end)
