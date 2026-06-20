local R = require("test.helpers.runtime")
local eval_js, exec_js, assert_js = R.eval_js, R.exec_js, R.assert_js

it("string .length returns correct length", function()
  assert_js('"hello".length', 5)
end)

it("empty string .length is 0", function()
  assert_js('"".length', 0)
end)

it("string bracket indexing returns character", function()
  assert_js('"hello"[0]', "h")
end)

it("string bracket indexing last character", function()
  assert_js('"hello"[4]', "o")
end)

it("string bracket indexing with string numeric key", function()
  assert.are.equal("h", exec_js('var s = "hello"; return s["0"];'))
end)

it("string bracket indexing string numeric key mid-string", function()
  assert.are.equal("l", exec_js('var s = "hello"; return s["2"];'))
end)

it("string bracket indexing string numeric key OOB returns undefined", function()
  assert.are.equal(true, exec_js('var s = "hello"; return s["5"] === undefined;'))
end)

it("string bracket indexing string numeric key negative returns undefined", function()
  assert.are.equal(true, exec_js('var s = "hello"; return s["-1"] === undefined;'))
end)

it("string bracket indexing OOB returns undefined", function()
  assert.are.equal(true, exec_js('return "hello"[5] === undefined;'))
end)

it("string bracket indexing negative returns undefined", function()
  assert.are.equal(true, exec_js('return "hello"[-1] === undefined;'))
end)

it("string bracket indexing ASCII returns character", function()
  assert_js('"hello"[1]', "e")
end)

it("string bracket indexing returns code point for 2-byte UTF-8 char", function()
  assert_js('"caf\\u00e9"[3]', "\xc3\xa9")
end)

it("string bracket indexing returns code point for 3-byte UTF-8 char", function()
  assert_js('"\\u65e5\\u672c\\u8a9e"[0]', "\xe6\x97\xa5")
end)

it("string bracket indexing returns code point for second 3-byte char", function()
  assert_js('"\\u65e5\\u672c\\u8a9e"[1]', "\xe6\x9c\xac")
end)

it("string bracket indexing OOB with multi-byte returns undefined", function()
  assert_js('"\\u65e5\\u672c"[10] === undefined', true)
end)

it("string bracket indexing single char returns itself", function()
  assert_js('"a"[0]', "a")
end)

it("string bracket indexing with string key returns UTF-8 code point", function()
  assert.are.equal("\xc3\xa9", exec_js('var s = "caf\\u00e9"; return s["3"];'))
end)

it("string toString still works", function()
  assert_js('"hello".toString()', "hello")
end)

it("string valueOf still works", function()
  assert_js('"hello".valueOf()', "hello")
end)

it("string length via variable", function()
  assert.are.equal(5, exec_js('var s = "hello"; return s.length;'))
end)

it("string bracket access via variable", function()
  assert.are.equal("h", exec_js('var s = "hello"; return s[0];'))
end)

it("string .length via bracket notation", function()
  assert_js('"hello"["length"]', 5)
end)

it("string charCodeAt returns code at index", function()
  assert_js('"A".charCodeAt(0)', 65)
end)

it("string charCodeAt mid-string", function()
  assert_js('"ABC".charCodeAt(2)', 67)
end)

it("string charCodeAt last char", function()
  assert_js('"hello".charCodeAt(4)', 111)
end)

it("string charCodeAt out of range returns NaN", function()
  local result = exec_js('return "hello".charCodeAt(10);')
  assert.are.equal(true, result ~= result)
end)

it("string charCodeAt negative index returns NaN", function()
  local result = exec_js('return "hello".charCodeAt(-1);')
  assert.are.equal(true, result ~= result)
end)

it("String.fromCharCode single char", function()
  assert_js("String.fromCharCode(65)", "A")
end)

it("String.fromCharCode multiple chars", function()
  assert_js("String.fromCharCode(72, 101, 108, 108, 111)", "Hello")
end)

it("String.fromCharCode no args returns empty string", function()
  assert_js("String.fromCharCode()", "")
end)

it("string charCodeAt 2-byte UTF-8 char returns code point", function()
  assert_js('"caf\\u00e9".charCodeAt(3)', 233)
end)

it("string charCodeAt 3-byte UTF-8 char returns code point", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".charCodeAt(0)', 26085)
end)

it("string charCodeAt 3-byte UTF-8 char second position", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".charCodeAt(1)', 26412)
end)

it("string charCodeAt OOB on multibyte returns NaN", function()
  local result = exec_js('return "caf\\u00e9".charCodeAt(4);')
  assert.are.equal(true, result ~= result)
end)

it("string charCodeAt ASCII before multibyte char", function()
  assert_js('"caf\\u00e9".charCodeAt(0)', 99)
end)

it("string charCodeAt NaN returns first char", function()
  assert_js('"hello".charCodeAt(NaN)', 104)
end)

it("string charCodeAt negative fraction truncates toward zero", function()
  assert_js('"hello".charCodeAt(-0.5)', 104)
end)

it("string charCodeAt positive fraction truncates toward zero", function()
  assert_js('"hello".charCodeAt(0.9)', 104)
end)

it("String.fromCharCode NaN returns null char", function()
  assert_js("String.fromCharCode(NaN)", "\0")
end)

it("String.fromCharCode negative fraction truncates toward zero", function()
  assert_js("String.fromCharCode(-0.5)", "\0")
end)

it("String.fromCharCode(128) produces UTF-8 two-byte encoding", function()
  assert_js("String.fromCharCode(128)", "\xc2\x80")
end)

it("String.fromCharCode(256) produces correct UTF-8", function()
  assert_js("String.fromCharCode(256)", "\xc4\x80")
end)

it("String.fromCharCode(0x4E16) produces three-byte UTF-8", function()
  assert_js("String.fromCharCode(0x4E16)", "\xe4\xb8\x96")
end)

it("String.fromCharCode(65535) produces correct UTF-8", function()
  assert_js("String.fromCharCode(65535)", "\xef\xbf\xbf")
end)

it("String.fromCharCode(-1) wraps via modulo 65536", function()
  assert_js("String.fromCharCode(-1)", "\xef\xbf\xbf")
end)

it("String.fromCharCode(65536) wraps to 0", function()
  assert_js("String.fromCharCode(65536)", "\0")
end)

it("String.fromCharCode(Infinity) returns null char", function()
  assert_js("String.fromCharCode(Infinity)", "\0")
end)

it("String.fromCharCode(-Infinity) returns null char", function()
  assert_js("String.fromCharCode(-Infinity)", "\0")
end)

it("string bracket rejects whitespace-padded index", function()
  assert_js('"hello"[" 1"] === undefined', true)
end)

it("string bracket rejects hex index", function()
  assert_js('"hello"["0x0"] === undefined', true)
end)

it("string bracket rejects exponential index", function()
  assert_js('"hello"["1e0"] === undefined', true)
end)

it("string bracket rejects leading plus index", function()
  assert_js('"hello"["+1"] === undefined', true)
end)

it("string bracket rejects leading zero index", function()
  assert_js('"hello"["01"] === undefined', true)
end)

it("string bracket rejects negative zero index", function()
  assert_js('"hello"["-0"] === undefined', true)
end)

it("string bracket rejects decimal integer index", function()
  assert_js('"hello"["1.0"] === undefined', true)
end)

it("string .length counts UTF-8 code points for 2-byte chars", function()
  assert_js('"caf\\u00e9".length', 4)
end)

it("string .length counts UTF-8 code points for 3-byte chars", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".length', 3)
end)

it("string .length counts mixed ASCII and multibyte", function()
  assert_js('"h\\u00e9llo".length', 5)
end)

it("string .length for empty string is still 0", function()
  assert_js('"".length', 0)
end)

it('"hello world".indexOf("world") returns 6', function()
  assert_js('"hello world".indexOf("world")', 6)
end)

it('"hello world".indexOf("o") returns 4', function()
  assert_js('"hello world".indexOf("o")', 4)
end)

it('"hello world".indexOf("o", 5) returns 7', function()
  assert_js('"hello world".indexOf("o", 5)', 7)
end)

it('"hello".indexOf("x") returns -1', function()
  assert_js('"hello".indexOf("x")', -1)
end)

it('"hello".indexOf("") returns 0', function()
  assert_js('"hello".indexOf("")', 0)
end)

it('"hello".indexOf("", 5) returns 5', function()
  assert_js('"hello".indexOf("", 5)', 5)
end)

it('"hello".indexOf("hello") returns 0', function()
  assert_js('"hello".indexOf("hello")', 0)
end)

it('"hello".indexOf("Hello") returns -1 (case sensitive)', function()
  assert_js('"hello".indexOf("Hello")', -1)
end)

it('"abc".indexOf("abc", 1) returns -1', function()
  assert_js('"abc".indexOf("abc", 1)', -1)
end)

it("indexOf within multibyte string", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".indexOf("\\u672c")', 1)
end)

it("indexOf with position offset into multibyte string", function()
  assert_js('"a\\u00e9b\\u00e9c".indexOf("\\u00e9", 2)', 3)
end)

it("indexOf with no arguments coerces undefined to string", function()
  assert_js('"undefined".indexOf()', 0)
end)

it("indexOf negative position clamped to 0", function()
  assert_js('"hello".indexOf("h", -5)', 0)
end)

it("indexOf NaN position treated as 0", function()
  assert_js('"hello".indexOf("h", NaN)', 0)
end)

it("indexOf Infinity position clamped to length", function()
  assert_js('"hello".indexOf("o", Infinity)', -1)
end)

it("indexOf -Infinity position clamped to 0", function()
  assert_js('"hello".indexOf("h", -Infinity)', 0)
end)

it("indexOf fractional position truncated toward zero", function()
  assert_js('"hello".indexOf("o", 3.9)', 4)
end)

-- String.prototype.slice
it("slice basic", function()
  assert_js('"hello world".slice(0, 5)', "hello")
end)

it("slice no end", function()
  assert_js('"hello world".slice(6)', "world")
end)

it("slice negative start", function()
  assert_js('"hello world".slice(-5)', "world")
end)

it("slice negative end", function()
  assert_js('"hello world".slice(0, -6)', "hello")
end)

it("slice both negative", function()
  assert_js('"hello world".slice(-5, -1)', "worl")
end)

it("slice from >= to returns empty", function()
  assert_js('"hello".slice(3, 1)', "")
end)

it("slice no args returns whole string", function()
  assert_js('"hello".slice()', "hello")
end)

it("slice with undefined end", function()
  assert_js('"hello".slice(1, undefined)', "ello")
end)

it("slice NaN start treated as 0", function()
  assert_js('"hello".slice(NaN)', "hello")
end)

it("slice -Infinity start treated as 0", function()
  assert_js('"hello".slice(-Infinity)', "hello")
end)

it("slice Infinity start clamped to length", function()
  assert_js('"hello".slice(Infinity)', "")
end)

-- String.prototype.trim
it("trim both sides", function()
  assert_js('"  hi  ".trim()', "hi")
end)

it("trim leading only", function()
  assert_js('"  hi".trim()', "hi")
end)

it("trim trailing only", function()
  assert_js('"hi  ".trim()', "hi")
end)

it("trim tabs and newlines", function()
  assert_js('"\\thi\\n".trim()', "hi")
end)

it("trim empty after trim", function()
  assert_js('"   ".trim()', "")
end)

it("trim no whitespace", function()
  assert_js('"hello".trim()', "hello")
end)

it("trim empty string", function()
  assert_js('"".trim()', "")
end)

-- String.prototype.toUpperCase
it("toUpperCase basic", function()
  assert_js('"hello".toUpperCase()', "HELLO")
end)

it("toUpperCase already upper", function()
  assert_js('"HELLO".toUpperCase()', "HELLO")
end)

it("toUpperCase mixed", function()
  assert_js('"Hello World".toUpperCase()', "HELLO WORLD")
end)

it("toUpperCase with numbers", function()
  assert_js('"abc123".toUpperCase()', "ABC123")
end)

it("toUpperCase empty string", function()
  assert_js('"".toUpperCase()', "")
end)

-- String.prototype.toLowerCase
it("toLowerCase basic", function()
  assert_js('"HELLO".toLowerCase()', "hello")
end)

it("toLowerCase already lower", function()
  assert_js('"hello".toLowerCase()', "hello")
end)

it("toLowerCase mixed", function()
  assert_js('"Hello World".toLowerCase()', "hello world")
end)

it("toLowerCase with numbers", function()
  assert_js('"ABC123".toLowerCase()', "abc123")
end)

it("toLowerCase empty string", function()
  assert_js('"".toLowerCase()', "")
end)

-- String.prototype.split
it("split by comma", function()
  assert.are.equal(3, exec_js('return "a,b,c".split(",").length;'))
  assert.are.equal("a", exec_js('return "a,b,c".split(",")[0];'))
  assert.are.equal("b", exec_js('return "a,b,c".split(",")[1];'))
  assert.are.equal("c", exec_js('return "a,b,c".split(",")[2];'))
end)

it("split by empty string", function()
  assert.are.equal(3, exec_js('return "abc".split("").length;'))
  assert.are.equal("a", exec_js('return "abc".split("")[0];'))
  assert.are.equal("b", exec_js('return "abc".split("")[1];'))
  assert.are.equal("c", exec_js('return "abc".split("")[2];'))
end)

it("split with limit", function()
  assert.are.equal(2, exec_js('return "a,b,c,d".split(",", 2).length;'))
  assert.are.equal("a", exec_js('return "a,b,c,d".split(",", 2)[0];'))
  assert.are.equal("b", exec_js('return "a,b,c,d".split(",", 2)[1];'))
end)

it("split undefined separator", function()
  assert.are.equal(1, exec_js('return "a,b,c".split(undefined).length;'))
  assert.are.equal("a,b,c", exec_js('return "a,b,c".split(undefined)[0];'))
end)

it("split no match", function()
  assert.are.equal(1, exec_js('return "abc".split("x").length;'))
  assert.are.equal("abc", exec_js('return "abc".split("x")[0];'))
end)

it("split empty string with non-empty separator", function()
  assert.are.equal(1, exec_js('return "".split(",").length;'))
  assert.are.equal("", exec_js('return "".split(",")[0];'))
end)

it("split with empty string separator", function()
  assert.are.equal(0, exec_js('return "".split("").length;'))
end)

it("split limit 0 returns empty array", function()
  assert.are.equal(0, exec_js('return "a,b,c".split(",", 0).length;'))
end)

-- String.prototype.replace
it("replace basic", function()
  assert_js('"hello".replace("l", "r")', "herlo")
end)

it("replace no match", function()
  assert_js('"hello".replace("x", "r")', "hello")
end)

it("replace replaces first occurrence only", function()
  assert_js('"aaa".replace("a", "b")', "baa")
end)

it("replace with empty string", function()
  assert_js('"hello".replace("l", "")', "helo")
end)

it("replace search is empty string", function()
  assert_js('"abc".replace("", "x")', "xabc")
end)

it("replace no arguments returns original", function()
  assert_js('"hello".replace()', "hello")
end)

-- slice edge cases
it("slice(0, NaN) returns empty string", function()
  assert_js('"hello".slice(0, NaN)', "")
end)

it("slice NaN start and NaN end both treated as 0", function()
  assert_js('"hello".slice(NaN, NaN)', "")
end)

it("slice with UTF-8 multibyte", function()
  assert_js('"caf\\u00e9".slice(0, 3)', "caf")
end)

it("slice with UTF-8 multibyte includes code point", function()
  assert_js('"caf\\u00e9".slice(3)', "\xc3\xa9")
end)

it("slice with CJK characters", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".slice(1, 2)', "\xe6\x9c\xac")
end)

-- split ToUint32 limit edge cases
it("split with negative limit returns all elements", function()
  assert.are.equal(3, exec_js('return "a,b,c".split(",", -1).length;'))
  assert.are.equal("a", exec_js('return "a,b,c".split(",", -1)[0];'))
  assert.are.equal("c", exec_js('return "a,b,c".split(",", -1)[2];'))
end)

it("split with Infinity limit returns empty array", function()
  assert.are.equal(0, exec_js('return "a,b,c".split(",", Infinity).length;'))
end)

it("split with -Infinity limit returns empty array", function()
  assert.are.equal(0, exec_js('return "a,b,c".split(",", -Infinity).length;'))
end)

it("split with NaN limit returns empty array", function()
  assert.are.equal(0, exec_js('return "a,b,c".split(",", NaN).length;'))
end)

it("split empty separator on UTF-8 multibyte", function()
  assert.are.equal(4, exec_js('return "caf\\u00e9".split("").length;'))
  assert.are.equal("\xc3\xa9", exec_js('return "caf\\u00e9".split("")[3];'))
end)

it("split by separator on UTF-8 multibyte", function()
  assert.are.equal(2, exec_js('return "a\\u00e9b".split("\\u00e9").length;'))
  assert.are.equal("a", exec_js('return "a\\u00e9b".split("\\u00e9")[0];'))
  assert.are.equal("b", exec_js('return "a\\u00e9b".split("\\u00e9")[1];'))
end)

-- ============================================================================
-- #1200 — String.prototype.{replace, replaceAll, split} with RegExp / function
-- ============================================================================

it("#1200 'a-b-c'.replace(/-/g, '_') replaces all", function()
  assert_js('"a-b-c".replace(/-/g, "_")', "a_b_c")
end)

it("#1200 'a-b-c'.replace(/-/, '_') replaces first only", function()
  assert_js('"a-b-c".replace(/-/, "_")', "a_b-c")
end)

it("#1200 'a1b2'.replace(/(\\w)(\\d)/g, '$2$1') capture reorder", function()
  assert_js('"a1b2".replace(/(\\w)(\\d)/g, "$2$1")', "1a2b")
end)

it("#1200 'abc'.replace(/(?:)/g, 'X') zero-length matches", function()
  assert_js('"abc".replace(/(?:)/g, "X")', "XaXbXcX")
end)

it("#1200 'aaa'.replace(/a/g, m => m.toUpperCase()) function replacer", function()
  assert_js('"aaa".replace(/a/g, function(m) { return m.toUpperCase(); })', "AAA")
end)

it("#1200 'x'.replace('x', '$$') honours GetSubstitution on string search", function()
  assert_js('"x".replace("x", "$$")', "$")
end)

it("#1200 'abc'.replace('b', '$&')", function()
  assert_js('"abc".replace("b", "$&")', "abc")
end)

it("#1200 'abc'.replace('b', '$`')", function()
  assert_js('"abc".replace("b", "$`")', "aac")
end)

it("#1200 'abc'.replace('b', \"$'\")", function()
  assert_js("\"abc\".replace(\"b\", \"$'\")", "acc")
end)

it("#1200 String.prototype.replace delegates via Symbol.replace when present", function()
  local js = [[
    var o = {};
    o[Symbol.replace] = function(str, repl) { return 'delegated:' + str + ':' + repl; };
    return "anything".replace(o, "X");
  ]]
  assert.are.equal("delegated:anything:X", exec_js(js))
end)

it("#1200 String.prototype.replaceAll exists and is a function", function()
  assert.are.equal("function", eval_js("typeof String.prototype.replaceAll"))
end)

it("#1200 replaceAll.length === 2", function()
  assert.are.equal(2, eval_js("String.prototype.replaceAll.length"))
end)

it("#1200 'aaa'.replaceAll('a', 'b') string search", function()
  assert_js('"aaa".replaceAll("a", "b")', "bbb")
end)

it("#1200 'a-b-a'.replaceAll('-', '_')", function()
  assert_js('"a-b-a".replaceAll("-", "_")', "a_b_a")
end)

it("#1200 'aaa'.replaceAll(/a/g, 'b') regex global", function()
  assert_js('"aaa".replaceAll(/a/g, "b")', "bbb")
end)

it("#1200 'aaa'.replaceAll(/a/, 'b') throws TypeError (regex without g)", function()
  local js = [[
    try { "aaa".replaceAll(/a/, "b"); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other:' + e; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1200 ''.replaceAll('', 'X') empty searchString", function()
  assert_js('"".replaceAll("", "X")', "X")
end)

it("#1200 'abc'.replaceAll('', 'X') empty searchString advances by 1", function()
  assert_js('"abc".replaceAll("", "X")', "XaXbXcX")
end)

it("#1200 replaceAll string search honours $$", function()
  assert_js('"aa".replaceAll("a", "$$")', "$$")
end)

it("#1200 replaceAll functional replacer", function()
  local js = [[
    return "a1b2".replaceAll(/(\d)/g, function(m) { return '[' + m + ']'; });
  ]]
  assert.are.equal("a[1]b[2]", exec_js(js))
end)

it("#1200 'a-b-c'.split(/-/) splits via Symbol.split", function()
  local js = 'return JSON.stringify("a-b-c".split(/-/));'
  assert.are.equal('["a","b","c"]', exec_js(js))
end)

it("#1200 'a1b2'.split(/(\\d)/) splices captures", function()
  local js = 'return JSON.stringify("a1b2".split(/(\\d)/));'
  assert.are.equal('["a","1","b","2",""]', exec_js(js))
end)

it("#1200 'a,b,c,d'.split(/,/, 2) honours limit", function()
  local js = 'return JSON.stringify("a,b,c,d".split(/,/, 2));'
  assert.are.equal('["a","b"]', exec_js(js))
end)

it("#1200 'abc'.split(/(?:)/) char-split", function()
  local js = 'return JSON.stringify("abc".split(/(?:)/));'
  assert.are.equal('["a","b","c"]', exec_js(js))
end)

it("#1200 'a-b-'.split(/-/) no trailing empty after final match", function()
  local js = 'return JSON.stringify("a-b-".split(/-/));'
  assert.are.equal('["a","b",""]', exec_js(js))
end)

it("#1200 String.prototype.split delegates via Symbol.split when present", function()
  local js = [[
    var o = {};
    o[Symbol.split] = function(str, lim) { return ['delegated', str, lim]; };
    return JSON.stringify("anything".split(o, 5));
  ]]
  assert.are.equal('["delegated","anything",5]', exec_js(js))
end)

it("#1200 String.prototype.split string separator still works (no delegation)", function()
  local js = 'return JSON.stringify("a,b,c".split(",", 2));'
  assert.are.equal('["a","b"]', exec_js(js))
end)

-- UTF-8 multibyte for indexOf, trim, toUpperCase, toLowerCase
it("indexOf within CJK string", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".indexOf("\\u8a9e")', 2)
end)

it("trim with multibyte whitespace-like content preserved", function()
  assert_js('"  \\u65e5\\u672c  ".trim()', "\xe6\x97\xa5\xe6\x9c\xac")
end)

it("toUpperCase preserves multibyte chars", function()
  assert_js('"h\\u00e9llo".toUpperCase()', "H\xc3\xa9LLO")
end)

-- ============================================================================
-- String.prototype method .length / .name / prop-desc (issue #1038)
-- Per ES spec §22.1.3 + §18 (ECMAScript Standard Built-in Objects):
--   * each method slot: {writable:true, enumerable:false, configurable:true}
--   * method.length/name: {writable:false, enumerable:false, configurable:true}
--   * .length value = number of formal params before first optional/rest
-- ============================================================================

describe("String.prototype method .length/.name/descriptors (#1038)", function()
  local methods = {
    { "anchor", 1 },
    { "big", 0 },
    { "blink", 0 },
    { "bold", 0 },
    { "charAt", 1 },
    { "charCodeAt", 1 },
    { "concat", 1 },
    { "endsWith", 1 },
    { "fixed", 0 },
    { "fontcolor", 1 },
    { "fontsize", 1 },
    { "includes", 1 },
    { "indexOf", 1 },
    { "italics", 0 },
    { "link", 1 },
    { "padEnd", 1 },
    { "padStart", 1 },
    { "repeat", 1 },
    { "replace", 2 },
    { "slice", 2 },
    { "small", 0 },
    { "split", 2 },
    { "strike", 0 },
    { "sub", 0 },
    { "substr", 2 },
    { "substring", 2 },
    { "sup", 0 },
    { "toLowerCase", 0 },
    { "toString", 0 },
    { "toUpperCase", 0 },
    { "trim", 0 },
    { "valueOf", 0 },
    { "startsWith", 1 },
  }
  for _, t in ipairs(methods) do
    local name, len = t[1], t[2]

    it(name .. ".length === " .. len, function()
      assert.are.equal(len, exec_js("return String.prototype." .. name .. ".length;"))
    end)

    it(name .. '.name === "' .. name .. '"', function()
      assert.are.equal(name, exec_js("return String.prototype." .. name .. ".name;"))
    end)

    it("String.prototype." .. name .. " slot is writable/non-enum/configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(String.prototype,'"
        .. name
        .. "');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable;"
      assert.are.equal("true,false,true", exec_js(js))
    end)

    it(name .. ".length descriptor is non-writable/non-enum/configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(String.prototype."
        .. name
        .. ",'length');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
      assert.are.equal("false,false,true," .. len, exec_js(js))
    end)
  end
end)

-- ============================================================================
-- String constructor / String.fromCharCode / String.prototype.{constructor,length}
-- descriptor + name/length values (#1107)
-- Per ES spec §22.1.1, §22.1.2, §22.1.2.1, §22.1.3 + §18:
--   * String.name === "String", String.length === 1
--   * String.prototype.constructor slot: {writable:true, enumerable:false, configurable:true}
--   * String.prototype.length: {value:0, writable:false, enumerable:false, configurable:false}
--     (writable:FALSE — distinct from Array.prototype.length which is writable:true)
--   * String.fromCharCode: name "fromCharCode", length 1,
--     slot {writable:true, enumerable:false, configurable:true}
-- ============================================================================

describe("String constructor name/length descriptors (#1107)", function()
  it("String.name === 'String'", function()
    assert.are.equal("String", exec_js("return String.name;"))
  end)
  it("String.length === 1", function()
    assert.are.equal(1, exec_js("return String.length;"))
  end)
  it("String.length slot is non-writable/non-enum/configurable, value 1", function()
    local js = "var d=Object.getOwnPropertyDescriptor(String,'length');"
      .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
    assert.are.equal("false,false,true,1", exec_js(js))
  end)
end)

describe("String.prototype.constructor descriptor (#1107)", function()
  it("String.prototype.constructor === String", function()
    assert.are.equal(true, exec_js("return String.prototype.constructor === String;"))
  end)
  it("String.prototype.constructor slot is writable/non-enum/configurable", function()
    local js = "var d=Object.getOwnPropertyDescriptor(String.prototype,'constructor');"
      .. "return d.writable + ',' + d.enumerable + ',' + d.configurable;"
    assert.are.equal("true,false,true", exec_js(js))
  end)
end)

describe("String.prototype.length descriptor (#1107)", function()
  it("String.prototype.length === 0", function()
    assert.are.equal(0, exec_js("return String.prototype.length;"))
  end)
  it("String.prototype.length slot is NON-writable/non-enum/NON-configurable, value 0", function()
    local js = "var d=Object.getOwnPropertyDescriptor(String.prototype,'length');"
      .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
    assert.are.equal("false,false,false,0", exec_js(js))
  end)
  -- Regression guard: primitive/call-form length must still come from the
  -- autobox _ljs_string_box_index (intercepts "length" before prototype
  -- fallback), NOT from the prototype's length (which is now 0).
  -- NOTE: `new String("abc").length` (instance own-length) is a SEPARATE
  -- pre-existing bug — String instances lack an own .length — tracked
  -- separately; not in #1107's descriptor scope.
  it("string primitive .length is unaffected by prototype length", function()
    assert.are.equal(5, exec_js('return "hello".length;'))
  end)
  it("String('abc').length (call-form primitive) is unaffected by prototype length", function()
    assert.are.equal(3, exec_js('return String("abc").length;'))
  end)
end)

describe("String.fromCharCode name/length/slot descriptors (#1107)", function()
  it("String.fromCharCode.name === 'fromCharCode'", function()
    assert.are.equal("fromCharCode", exec_js("return String.fromCharCode.name;"))
  end)
  it("String.fromCharCode.length === 1", function()
    assert.are.equal(1, exec_js("return String.fromCharCode.length;"))
  end)
  it("String.fromCharCode slot is writable/non-enum/configurable", function()
    local js = "var d=Object.getOwnPropertyDescriptor(String,'fromCharCode');"
      .. "return d.writable + ',' + d.enumerable + ',' + d.configurable;"
    assert.are.equal("true,false,true", exec_js(js))
  end)
  it("fromCharCode.length slot is non-writable/non-enum/configurable, value 1", function()
    local js = "var d=Object.getOwnPropertyDescriptor(String.fromCharCode,'length');"
      .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
    assert.are.equal("false,false,true,1", exec_js(js))
  end)
end)

-- Integration: after the fix, all String.prototype own props are
-- non-enumerable, and the fromCharCode static is non-enumerable, matching Node.
-- (Object.keys(String) itself is NOT empty: the String.prototype slot is still
-- enumerable — the .prototype-slot class of bug tracked by umbrella #1180,
-- out of scope here. We assert the in-scope static directly instead.)
describe("String enumeration integration (#1107)", function()
  it("Object.keys(String.prototype) is empty", function()
    assert.are.equal(0, exec_js("return Object.keys(String.prototype).length;"))
  end)
  it("fromCharCode is non-enumerable on String (not in Object.keys)", function()
    assert.are.equal(false, exec_js("return Object.keys(String).indexOf('fromCharCode') !== -1;"))
  end)
end)
