local R = require("test.helpers.runtime")
local eval_js, exec_js, assert_js = R.eval_js, R.exec_js, R.assert_js

-- String.prototype.charAt
it("charAt basic", function()
  assert_js('"abc".charAt(0)', "a")
  assert_js('"abc".charAt(1)', "b")
  assert_js('"abc".charAt(2)', "c")
end)

it("charAt OOB returns empty string", function()
  assert_js('"abc".charAt(3)', "")
  assert_js('"abc".charAt(-1)', "")
end)

it("charAt with UTF-8", function()
  assert_js('"caf\\u00e9".charAt(3)', "\xc3\xa9")
  assert_js('"\\u65e5\\u672c\\u8a9e".charAt(1)', "\xe6\x9c\xac")
end)

-- String.prototype.substring
it("substring basic", function()
  assert_js('"hello".substring(0, 2)', "he")
  assert_js('"hello".substring(2, 4)', "ll")
end)

it("substring swaps if start > end", function()
  assert_js('"hello".substring(4, 2)', "ll")
end)

it("substring with negative or NaN treated as 0", function()
  assert_js('"hello".substring(-1, 2)', "he")
  assert_js('"hello".substring(NaN, 2)', "he")
  assert_js('"hello".substring(2, -1)', "he")
end)

it("substring with OOB clamped to length", function()
  assert_js('"hello".substring(0, 10)', "hello")
  assert_js('"hello".substring(10, 0)', "hello")
end)

it("substring with UTF-8", function()
  assert_js('"caf\\u00e9".substring(1, 4)', "af\xc3\xa9")
  assert_js('"\\u65e5\\u672c\\u8a9e".substring(0, 2)', "\xe6\x97\xa5\xe6\x9c\xac")
end)

-- String.prototype.repeat
it("repeat basic", function()
  assert_js('"abc".repeat(3)', "abcabcabc")
end)

it("repeat 0 returns empty", function()
  assert_js('"abc".repeat(0)', "")
end)

it("repeat empty string", function()
  assert_js('"".repeat(5)', "")
end)

it("repeat count is fractional", function()
  assert_js('"a".repeat(2.9)', "aa")
end)

-- String.prototype.padStart
it("padStart basic", function()
  assert_js('"5".padStart(3, "0")', "005")
end)

it("padStart with default space", function()
  assert_js('"hi".padStart(4)', "  hi")
end)

it("padStart with multiple chars filler", function()
  assert_js('"hi".padStart(6, "abc")', "abcahi")
end)

it("padStart with length <= current length", function()
  assert_js('"hello".padStart(3, "x")', "hello")
end)

it("padStart with UTF-8", function()
  assert_js('"\\u65e5".padStart(3, "\\u672c")', "\xe6\x9c\xac\xe6\x9c\xac\xe6\x97\xa5")
end)

-- String.prototype.padEnd
it("padEnd basic", function()
  assert_js('"5".padEnd(3, "0")', "500")
end)

it("padEnd with default space", function()
  assert_js('"hi".padEnd(4)', "hi  ")
end)

it("padEnd with multiple chars filler", function()
  assert_js('"hi".padEnd(6, "abc")', "hiabca")
end)

-- String.prototype.startsWith
it("startsWith basic", function()
  assert_js('"hello".startsWith("he")', true)
  assert_js('"hello".startsWith("lo")', false)
end)

it("startsWith with position", function()
  assert_js('"hello".startsWith("ell", 1)', true)
  assert_js('"hello".startsWith("ell", 2)', false)
end)

it("startsWith with UTF-8", function()
  assert_js('"caf\\u00e9".startsWith("\\u00e9", 3)', true)
end)

-- String.prototype.endsWith
it("endsWith basic", function()
  assert_js('"hello".endsWith("lo")', true)
  assert_js('"hello".endsWith("he")', false)
end)

it("endsWith with endPosition", function()
  assert_js('"hello".endsWith("ell", 4)', true)
  assert_js('"hello".endsWith("ell", 3)', false)
end)

it("endsWith with UTF-8", function()
  assert_js('"\\u65e5\\u672c\\u8a9e".endsWith("\\u8a9e")', true)
end)

-- String.prototype.includes
it("includes basic", function()
  assert_js('"hello".includes("ell")', true)
  assert_js('"hello".includes("world")', false)
end)

it("includes with position", function()
  assert_js('"hello".includes("ell", 1)', true)
  assert_js('"hello".includes("ell", 2)', false)
end)

-- String.prototype.concat
it("concat basic", function()
  assert_js('"a".concat("b", "c")', "abc")
end)

it("concat no args", function()
  assert_js('"a".concat()', "a")
end)

it("concat with non-strings", function()
  assert_js('"a".concat(1, true, null)', "a1truenull")
end)

-- String.prototype.substr
it("substr basic", function()
  assert_js('"hello".substr(1, 3)', "ell")
end)

it("substr with no length returns to end", function()
  assert_js('"hello".substr(2)', "llo")
end)

it("substr with negative start counts from end", function()
  assert_js('"hello".substr(-3, 2)', "ll")
end)

it("substr with negative length returns empty", function()
  assert_js('"hello".substr(1, -1)', "")
end)

it("substr with start beyond length returns empty", function()
  assert_js('"hello".substr(10)', "")
end)

it("substr with start 0 returns from beginning", function()
  assert_js('"hello".substr(0, 2)', "he")
end)

it("substr with NaN start treated as 0", function()
  assert_js('"hello".substr(NaN, 2)', "he")
end)

it("substr with NaN length treated as 0", function()
  assert_js('"hello".substr(1, NaN)', "")
end)

it("substr with Infinity start clamped to length", function()
  assert_js('"hello".substr(Infinity)', "")
end)

it("substr with -Infinity start treated as 0", function()
  assert_js('"hello".substr(-Infinity)', "hello")
end)

it("substr with undefined length returns to end", function()
  assert_js('"hello".substr(1, undefined)', "ello")
end)

it("substr no args returns full string", function()
  assert_js('"hello".substr()', "hello")
end)

-- String.prototype.anchor
it("anchor basic", function()
  assert_js('"foo".anchor("bar")', '<a name="bar">foo</a>')
end)

it("anchor with no arg", function()
  assert_js('"foo".anchor()', '<a name="undefined">foo</a>')
end)

it("anchor escapes quotes in argument", function()
  assert_js('"foo".anchor(\'a"b\')', '<a name="a&quot;b">foo</a>')
end)

it("anchor with number argument", function()
  assert_js('"foo".anchor(42)', '<a name="42">foo</a>')
end)

it("anchor with non-string this", function()
  assert_js('String.prototype.anchor.call(42, "x")', '<a name="x">42</a>')
end)

-- String.prototype.big
it("big basic", function()
  assert_js('"foo".big()', "<big>foo</big>")
end)

it("big with non-string this", function()
  assert_js("String.prototype.big.call(42)", "<big>42</big>")
end)

it("big throws on null this", function()
  local ok, _ = pcall(R.eval_js, "String.prototype.big.call(null)")
  assert.is.False(ok)
end)

-- String.prototype.blink
it("blink basic", function()
  assert_js('"foo".blink()', "<blink>foo</blink>")
end)

-- String.prototype.bold
it("bold basic", function()
  assert_js('"foo".bold()', "<b>foo</b>")
end)

-- String.prototype.fixed
it("fixed basic", function()
  assert_js('"foo".fixed()', "<tt>foo</tt>")
end)

-- String.prototype.fontcolor
it("fontcolor basic", function()
  assert_js('"foo".fontcolor("red")', '<font color="red">foo</font>')
end)

it("fontcolor escapes quotes", function()
  assert_js('"foo".fontcolor(\'a"b\')', '<font color="a&quot;b">foo</font>')
end)

it("fontcolor with number argument", function()
  assert_js('"foo".fontcolor(0x2A)', '<font color="42">foo</font>')
end)

-- String.prototype.fontsize
it("fontsize basic", function()
  assert_js('"foo".fontsize(3)', '<font size="3">foo</font>')
end)

it("fontsize escapes quotes", function()
  assert_js('"foo".fontsize(\'a"b\')', '<font size="a&quot;b">foo</font>')
end)

-- String.prototype.italics
it("italics basic", function()
  assert_js('"foo".italics()', "<i>foo</i>")
end)

-- String.prototype.link
it("link basic", function()
  assert_js('"foo".link("http://example.com")', '<a href="http://example.com">foo</a>')
end)

it("link escapes quotes", function()
  assert_js('"foo".link(\'a"b\')', '<a href="a&quot;b">foo</a>')
end)

-- String.prototype.small
it("small basic", function()
  assert_js('"foo".small()', "<small>foo</small>")
end)

-- String.prototype.strike
it("strike basic", function()
  assert_js('"foo".strike()', "<strike>foo</strike>")
end)

-- String.prototype.sub
it("sub basic", function()
  assert_js('"foo".sub()', "<sub>foo</sub>")
end)

-- String.prototype.sup
it("sup basic", function()
  assert_js('"foo".sup()', "<sup>foo</sup>")
end)

-- Property descriptor tests
it("HTML wrapper methods are writable and configurable", function()
  assert_js('Object.getOwnPropertyDescriptor(String.prototype, "big").writable', true)
  assert_js('Object.getOwnPropertyDescriptor(String.prototype, "big").configurable', true)
end)

it("HTML wrapper method names", function()
  assert_js("String.prototype.anchor.name", "anchor")
  assert_js("String.prototype.big.name", "big")
  assert_js("String.prototype.blink.name", "blink")
  assert_js("String.prototype.bold.name", "bold")
  assert_js("String.prototype.fixed.name", "fixed")
  assert_js("String.prototype.fontcolor.name", "fontcolor")
  assert_js("String.prototype.fontsize.name", "fontsize")
  assert_js("String.prototype.italics.name", "italics")
  assert_js("String.prototype.link.name", "link")
  assert_js("String.prototype.small.name", "small")
  assert_js("String.prototype.strike.name", "strike")
  assert_js("String.prototype.sub.name", "sub")
  assert_js("String.prototype.sup.name", "sup")
end)

it("HTML wrapper method lengths", function()
  assert_js("String.prototype.anchor.length", 1)
  assert_js("String.prototype.big.length", 0)
  assert_js("String.prototype.blink.length", 0)
  assert_js("String.prototype.bold.length", 0)
  assert_js("String.prototype.fixed.length", 0)
  assert_js("String.prototype.fontcolor.length", 1)
  assert_js("String.prototype.fontsize.length", 1)
  assert_js("String.prototype.italics.length", 0)
  assert_js("String.prototype.link.length", 1)
  assert_js("String.prototype.small.length", 0)
  assert_js("String.prototype.strike.length", 0)
  assert_js("String.prototype.sub.length", 0)
  assert_js("String.prototype.sup.length", 0)
end)

-- RequireObjectCoercible: null/undefined `this` throws TypeError (#1016)
-- Per spec §7.2.1, every String.prototype method calls RequireObjectCoercible
-- as step 2 before touching `this`. test262 asserts err.name == "TypeError".
local require_object_coercible_methods = {
  { name = "charAt", args = "0" },
  { name = "charCodeAt", args = "0" },
  { name = "concat", args = '"x"' },
  { name = "endsWith", args = '"x"' },
  { name = "includes", args = '"x"' },
  { name = "indexOf", args = '"x"' },
  { name = "padEnd", args = "5" },
  { name = "padStart", args = "5" },
  { name = "repeat", args = "2" },
  { name = "replace", args = '"a", "b"' },
  { name = "slice", args = "0" },
  { name = "split", args = '","' },
  { name = "startsWith", args = '"x"' },
  { name = "substring", args = "0" },
  { name = "toLowerCase", args = "" },
  { name = "toUpperCase", args = "" },
  { name = "trim", args = "" },
}
for _, m in ipairs(require_object_coercible_methods) do
  for _, receiver in ipairs({ "null", "undefined" }) do
    it(
      ("String.prototype.%s.call(%s) throws TypeError (#1016)"):format(m.name, receiver),
      function()
        local js = ("return String.prototype.%s.call(%s%s%s);"):format(
          m.name,
          receiver,
          m.args ~= "" and ", " or "",
          m.args
        )
        local ok, err = pcall(exec_js, js)
        assert(not ok, "expected TypeError, got success for: " .. js)
        assert(
          err.name == "TypeError",
          ("expected TypeError for %s.call(%s), got err.name=%s"):format(
            m.name,
            receiver,
            tostring(err.name)
          )
        )
      end
    )
  end
end

-- ToString receiver coercion (#1040).
-- Per §22.1.3.x step 3, every String.prototype method applies ToString to
-- `this` after RequireObjectCoercible. Calling a method via
-- Function.prototype.call on a non-string receiver must therefore yield the
-- same result as calling it on String(receiver).
describe("String.prototype methods coerce non-string this via ToString (#1040)", function()
  local tostring_receivers = {
    { rcv = "42", desc = "number" },
    { rcv = "true", desc = "boolean-true" },
    { rcv = "false", desc = "boolean-false" },
    { rcv = "[1,2,3]", desc = "array" },
    { rcv = "new Number(42)", desc = "boxed-Number" },
    { rcv = "new Object(42)", desc = "new-Object-number" },
    { rcv = "new Boolean", desc = "boxed-Boolean" },
  }

  -- Methods returning primitives — result is comparable via ===.
  local primitive_methods = {
    { name = "charAt", args = "0" },
    { name = "charAt", args = "1" },
    { name = "charCodeAt", args = "0" },
    { name = "indexOf", args = '"2"' },
    { name = "slice", args = "0, 1" },
    { name = "substring", args = "0, 1" },
    { name = "toLowerCase", args = "" },
    { name = "toUpperCase", args = "" },
    { name = "trim", args = "" },
    { name = "repeat", args = "1" },
    { name = "startsWith", args = '"4"' },
    { name = "endsWith", args = '"e"' },
    { name = "includes", args = '"2"' },
    { name = "concat", args = '"x"' },
    { name = "replace", args = '"2", "y"' },
    { name = "padStart", args = '5, "0"' },
    { name = "padEnd", args = '5, "0"' },
    { name = "substr", args = "0, 1" },
  }

  for _, m in ipairs(primitive_methods) do
    for _, r in ipairs(tostring_receivers) do
      it(
        ("String.prototype.%s.call(%s) === String(%s).%s [%s] (#1040)"):format(
          m.name,
          r.rcv,
          r.rcv,
          m.name,
          r.desc
        ),
        function()
          local sep = m.args ~= "" and ", " or ""
          local js = ([[
          return String.prototype.%s.call(%s%s%s) === String(%s).%s(%s);
        ]]):format(m.name, r.rcv, sep, m.args, r.rcv, m.name, m.args)
          assert.is_true(exec_js(js), js)
        end
      )
    end
  end

  -- split returns an Array; compare length + joined contents.
  for _, r in ipairs(tostring_receivers) do
    it(
      ("String.prototype.split.call(%s, ',') matches String(%s).split(',') [%s] (#1040)"):format(
        r.rcv,
        r.rcv,
        r.desc
      ),
      function()
        local js = ([[
        var a = String.prototype.split.call(%s, ",");
        var b = String(%s).split(",");
        return a.length === b.length && a.join("|") === b.join("|");
      ]]):format(r.rcv, r.rcv)
        assert.is_true(exec_js(js), js)
      end
    )
  end
end)

-- Regression test — exact scenario structure from issue #1040, using numeric
-- positions. Exercises the receiver (this) ToString coercion that #1040
-- fixes: `new Object(42)` must coerce to "42" before charAt runs.
it("new Object(42).charAt(0) + .charAt(1) === '42' (#1040 regression)", function()
  local result = exec_js([[
    var __instance = new Object(42);
    __instance.charAt = String.prototype.charAt;
    return __instance.charAt(0) + __instance.charAt(1);
  ]])
  assert.are.equal("42", result)
end)

-- The issue's literal scenario passes boolean positions (false/true) which
-- require charAt to ToNumber-coerce its `pos` argument (ToIntegerOrInfinity,
-- §22.1.3.2 step 4). That argument-coercion bug is tracked separately in
-- #1113 and is out of scope for #1040 (receiver coercion only).
pending("new Object(42).charAt(false) + .charAt(true) === '42' (exact issue scenario, blocked on #1113)", function()
  local result = exec_js([[
    var __instance = new Object(42);
    __instance.charAt = String.prototype.charAt;
    return __instance.charAt(false) + __instance.charAt(true);
  ]])
  assert.are.equal("42", result)
end)

-- Direct call form of the canonical reproduction from the issue.
it("String.prototype.charAt.call(42, 0) === '4' (#1040)", function()
  assert_js("String.prototype.charAt.call(42, 0)", "4")
end)
