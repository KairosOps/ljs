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

-- ============================================================================
-- #1202 — spec-correct RegExp.prototype.exec / test (RegExpBuiltinExec §22.2.7.2)
-- ============================================================================

it("#1202 exec result is instanceof Array", function()
  assert.are.equal(true, eval_js("/(\\w)(\\d)/.exec('a1') instanceof Array"))
end)

it("#1202 exec result has index/input/groups", function()
  assert.are.equal(0, eval_js("/(\\w)(\\d)/.exec('a1').index"))
  assert.are.equal("a1", eval_js("/(\\w)(\\d)/.exec('a1').input"))
  assert.are.equal(true, eval_js("/(\\w)(\\d)/.exec('a1').groups === undefined"))
end)

it("#1202 exec result captures", function()
  assert.are.equal("a1", eval_js("/(\\w)(\\d)/.exec('a1')[0]"))
  assert.are.equal("a", eval_js("/(\\w)(\\d)/.exec('a1')[1]"))
  assert.are.equal("1", eval_js("/(\\w)(\\d)/.exec('a1')[2]"))
  assert.are.equal(3, eval_js("/(\\w)(\\d)/.exec('a1').length"))
end)

it("#1202 exec result for /a/.exec('xab') has correct index", function()
  assert.are.equal(1, eval_js("/a/.exec('xab').index"))
end)

it("#1202 g-flag advances lastIndex 1→2→3 then null+0", function()
  local js = [[
    var r = /a/g, out = [];
    var m;
    while ((m = r.exec('aaa')) !== null) {
      out.push(m.index + ':' + m[0] + ':' + r.lastIndex);
    }
    out.push('end:' + r.lastIndex);
    return out.join('|');
  ]]
  assert.are.equal("0:a:1|1:a:2|2:a:3|end:0", exec_js(js))
end)

it("#1202 g-flag returns null when lastIndex beyond length", function()
  local js = [[
    var r = /a/g; r.lastIndex = 5;
    var m = r.exec('aaa');
    return m === null && r.lastIndex === 0 ? 'OK' : 'fail:' + r.lastIndex;
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1202 sticky y matches at lastIndex only", function()
  assert.are.equal("a", exec_js("var r=/a/y; r.lastIndex=1; return r.exec('xa')[0];"))
  assert.are.equal(2, exec_js("var r=/a/y; r.lastIndex=1; r.exec('xa'); return r.lastIndex;"))
end)

it("#1202 sticky y returns null+0 on match failure", function()
  local js = [[
    var r = /a/y;
    r.lastIndex = 0;
    var m = r.exec('xa');
    return m === null && r.lastIndex === 0 ? 'OK' : 'fail:' + r.lastIndex;
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1202 non-g/y does not touch lastIndex", function()
  local js = [[
    var r = /a/;
    r.lastIndex = 99;
    var m = r.exec('xab');
    return m.index === 1 && r.lastIndex === 99 ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1202 ToLength coerces lastIndex (negative → 0)", function()
  assert.are.equal(2, exec_js("var r=/(?:ab|cd)\\d?/g; r.lastIndex=-1; return r.exec('aacd22 ').index;"))
  assert.are.equal(5, exec_js("var r=/(?:ab|cd)\\d?/g; r.lastIndex=-1; r.exec('aacd22 '); return r.lastIndex;"))
end)

it("#1202 ToLength coerces lastIndex (NaN → 0)", function()
  assert.are.equal(0, exec_js("var r=/a/g; r.lastIndex=NaN; return r.exec('abc').index;"))
end)

it("#1202 ToLength coerces lastIndex (string → number)", function()
  assert.are.equal(2, exec_js("var r=/a/g; r.lastIndex='1'; return r.exec('aba').index;"))
end)

it("#1202 lastIndex valueOf fires once on Get", function()
  local js = [[
    var reads = 0;
    var r = /a/g;
    r.lastIndex = { valueOf: function() { reads++; return 42; } };
    var m = r.exec('abc');
    return m === null && r.lastIndex === 0 && reads === 1 ? 'OK' : 'fail:' + reads + ':' + r.lastIndex;
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1202 non-writable lastIndex throws TypeError on sticky fail", function()
  local js = [[
    var r = /c/y;
    Object.defineProperty(r, 'lastIndex', { writable: false });
    try { r.exec('abc'); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other:' + e; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1202 non-writable lastIndex throws TypeError on g/y beyond-length", function()
  local js = [[
    var r = /a/g;
    Object.defineProperty(r, 'lastIndex', { value: 5, writable: false });
    try { r.exec('aaaa'); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1202 non-writable lastIndex throws TypeError on success-set", function()
  local js = [[
    var r = /a/y;
    Object.defineProperty(r, 'lastIndex', { value: 0, writable: false });
    try { r.exec('a'); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1202 exec throws TypeError on non-RegExp receiver", function()
  local js = [[
    var o = {};
    o.exec = RegExp.prototype.exec;
    try { o.exec('abc'); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1202 exec.length === 1", function()
  assert.are.equal(1, eval_js("RegExp.prototype.exec.length"))
end)

it("#1202 test.length === 1", function()
  assert.are.equal(1, eval_js("RegExp.prototype.test.length"))
end)

it("#1202 test() returns true/false via RegExpExec dispatch", function()
  assert.are.equal(true, eval_js("/abc/.test('xabcx')"))
  assert.are.equal(false, eval_js("/xyz/.test('abc')"))
end)

it("#1202 test() honors custom exec override", function()
  local js = [[
    var r = /abc/;
    r.exec = function(s) { return s === 'magic' ? ['ok'] : null; };
    return r.test('magic') && !r.test('other') ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1202 test() throws TypeError on non-Object receiver", function()
  local js = [[
    try { RegExp.prototype.test.call(undefined, 'abc'); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1202 d-flag indices array basic shape", function()
  local js = [[
    var m = /(\w)(\d)/d.exec('a1');
    return Array.isArray(m.indices)
      && m.indices.length === 3
      && m.indices[0][0] === 0 && m.indices[0][1] === 2
      && m.indices[1][0] === 0 && m.indices[1][1] === 1
      && m.indices[2][0] === 1 && m.indices[2][1] === 2
      && m.indices.groups === undefined
      ? 'OK' : 'fail:' + JSON.stringify(m.indices);
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1202 d-flag indices elements are Arrays", function()
  assert.are.equal(true, eval_js("Array.isArray(/a/d.exec('a').indices[0])"))
  assert.are.equal(2, eval_js("/a/d.exec('a').indices[0].length"))
end)

it("#1202 d-flag indices for unmatched capture is undefined", function()
  local js = [[
    var m = /(a)|(b)/d.exec('b');
    return m.indices[1] === undefined && Array.isArray(m.indices[2]) ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1202 no d-flag → no indices property", function()
  assert.are.equal(true, eval_js("/a/.exec('a').indices === undefined"))
end)

it("#1202 empty-match pattern does not loop forever", function()
  assert.are.equal(0, eval_js("/(?:)/.exec('ab').index"))
  assert.are.equal("", eval_js("/(?:)/.exec('ab')[0]"))
end)
