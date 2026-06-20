local R = require("test.helpers.runtime")
local eval_js, exec_js, assert_js = R.eval_js, R.exec_js, R.assert_js

-- ============================================================================
-- RegExp global constructor (issue #918)
-- ============================================================================

it("typeof RegExp is function", function()
  assert.are.equal("function", eval_js("typeof RegExp"))
end)

it("new RegExp(pattern) sets source", function()
  assert.are.equal("abc", exec_js("return new RegExp('abc').source;"))
end)

it("new RegExp(pattern, flags) sets flags", function()
  assert.are.equal("i", exec_js("return new RegExp('abc', 'i').flags;"))
end)

it("RegExp(pattern) without new creates a RegExp", function()
  assert.are.equal(true, exec_js("return RegExp('abc').source === 'abc';"))
end)

it("RegExp(pattern) without new .test() works", function()
  assert.are.equal(true, exec_js("return RegExp('abc').test('abc');"))
end)

it("new RegExp(pattern).test() works", function()
  assert.are.equal(true, exec_js("return new RegExp('abc').test('abc');"))
end)

it("new RegExp().source is (?:)", function()
  assert.are.equal("(?:)", exec_js("return new RegExp().source;"))
end)

it("RegExp.prototype is an object", function()
  assert.are.equal("object", eval_js("typeof RegExp.prototype"))
end)

it("RegExp.prototype.constructor is RegExp", function()
  assert.are.equal(true, exec_js("return RegExp.prototype.constructor === RegExp;"))
end)

it("new RegExp('abc').toString() returns /abc/", function()
  assert_js("new RegExp('abc').toString()", "/abc/")
end)

it("new RegExp('abc', 'i').toString() returns /abc/i", function()
  assert_js("new RegExp('abc', 'i').toString()", "/abc/i")
end)

it("RegExp.prototype.exec returns matches", function()
  assert.are.equal("cd", exec_js("return new RegExp('cd').exec('abcdef')[0];"))
end)

it("RegExp.prototype.exec returns null on no match", function()
  assert.are.equal(true, exec_js("return new RegExp('xyz').exec('abcdef') === null;"))
end)

-- ============================================================================
-- Regression: regex literals still work
-- ============================================================================

it("/abc/.test('abc') still works (regex literal)", function()
  assert.are.equal(true, exec_js("return /abc/.test('abc');"))
end)

it("/abc/.test('xyz') returns false (regex literal)", function()
  assert.are.equal(false, exec_js("return /abc/.test('xyz');"))
end)

it("/\\d/.test('1') still works (regex literal with char class escape)", function()
  assert.are.equal(true, exec_js("return /\\d/.test('1');"))
end)

-- ============================================================================
-- RegExp(regexpObj) returns same when no flags
-- ============================================================================

it("RegExp(re) returns same object when no flags", function()
  assert.are.equal(true, exec_js("var r = new RegExp('abc'); return RegExp(r) === r;"))
end)

-- ============================================================================
-- instanceof
-- ============================================================================

it("new RegExp() instanceof RegExp", function()
  assert.are.equal(true, exec_js("return new RegExp('abc') instanceof RegExp;"))
end)

it("RegExp() without new instanceof RegExp", function()
  assert.are.equal(true, exec_js("return RegExp('abc') instanceof RegExp;"))
end)

it("regex literal instanceof RegExp", function()
  assert.are.equal(true, exec_js("return /abc/ instanceof RegExp;"))
end)

-- ============================================================================
-- Issue #1198 acceptance criteria (Node-verified)
-- ============================================================================

-- Returns the exec result's [i] (1-based; ljs maps JS [0] to Lua [1]) or
-- "_null" if undefined. We probe up to a fixed max length per-test rather
-- than rely on .length (the minimal exec result is a plain Lua table).
local function exec_at(js_expr, idx_0based)
  local v = eval_js(("(%s)[%d] === undefined ? '_UNDEF_' : (%s)[%d]"):format(
    js_expr, idx_0based, js_expr, idx_0based))
  return v == "_UNDEF_" and nil or v
end

it("#1198 /a|b/.exec('xb') → ['b'] (alternation)", function()
  assert.are.equal("b", exec_at("/a|b/.exec('xb')", 0))
end)

it("#1198 /(ab)+/.exec('ababab') → ['ababab','ab'] (greedy + capture)", function()
  assert.are.equal("ababab", exec_at("/(ab)+/.exec('ababab')", 0))
  assert.are.equal("ab", exec_at("/(ab)+/.exec('ababab')", 1))
end)

it("#1198 /a{2,3}/.exec('aaaa') → ['aaa'] (bounded quantifier)", function()
  assert.are.equal("aaa", exec_at("/a{2,3}/.exec('aaaa')", 0))
end)

it("#1198 /a.*?b/.exec('axxb') → ['axxb'] (lazy quantifier)", function()
  assert.are.equal("axxb", exec_at("/a.*?b/.exec('axxb')", 0))
end)

it("#1198 /(\\w)\\1/.exec('aa') → ['aa','a'] (backreference)", function()
  assert.are.equal("aa", exec_at("/(\\w)\\1/.exec('aa')", 0))
  assert.are.equal("a", exec_at("/(\\w)\\1/.exec('aa')", 1))
end)

it("#1198 /^\\d/m.exec('5\\n6') → ['5'] (multiline anchor)", function()
  assert.are.equal("5", exec_at("/^\\d/m.exec('5\\n6')", 0))
end)

it("#1198 /\\d+/.exec('abc123def') → ['123'] (bounded + concat + class)", function()
  assert.are.equal("123", exec_at("/\\d+/.exec('abc123def')", 0))
end)

it("#1198 /a{}/.exec('a{}') → ['a{}'] (Annex B invalid-brace)", function()
  assert.are.equal("a{}", exec_at("/a{}/.exec('a{}')", 0))
end)

it("#1198 /\\:/.exec('a:b') → [':'] (Annex B identity escape)", function()
  assert.are.equal(":", exec_at("/\\:/.exec('a:b')", 0))
end)

it("#1198 /[a-]/.exec('-') → ['-'] (Annex B dangling dash)", function()
  assert.are.equal("-", exec_at("/[a-]/.exec('-')", 0))
end)

it("#1198 /(a|b)+/.exec('aba') → ['aba','a'] (alternation + greedy)", function()
  assert.are.equal("aba", exec_at("/(a|b)+/.exec('aba')", 0))
  assert.are.equal("a", exec_at("/(a|b)+/.exec('aba')", 1))
end)

it("#1198 exec returns null on no match", function()
  assert.are.equal(true, eval_js("/xyz/.exec('abc') === null"))
end)
