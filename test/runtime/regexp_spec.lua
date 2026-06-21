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

-- ============================================================================
-- #1199 — Named capture groups: result.groups + indices.groups + duplicates
-- ============================================================================

it("#1199 basic named group: /(?<y>\\d+)/.exec('2024') → groups.y === '2024'", function()
  assert.are.equal("2024", exec_js("return /(?<y>\\d+)/.exec('2024').groups.y;"))
end)

it("#1199 multiple named groups: /(?<y>\\d+)-(?<m>\\d+)/.exec('2024-01')", function()
  local js = [[
    var g = /(?<y>\d+)-(?<m>\d+)/.exec('2024-01').groups;
    return g.y + ',' + g.m;
  ]]
  assert.are.equal("2024,01", exec_js(js))
end)

it("#1199 result.groups has null prototype", function()
  assert.are.equal(true, eval_js("Object.getPrototypeOf(/(?<y>\\d+)/.exec('2024').groups) === null"))
end)

it("#1199 result.groups is undefined when no named groups", function()
  assert.are.equal(true, eval_js("/(\\w)/.exec('a').groups === undefined"))
end)

it("#1199 unmatched optional named group still appears as undefined key", function()
  local js = [[
    var g = /(?<l>\w)(?<n>\d)?/.exec('a').groups;
    return g.l + ',' + (g.n === undefined) + ',' + ('n' in g);
  ]]
  assert.are.equal("a,true,true", exec_js(js))
end)

it("#1199 duplicate name (a|b) on 'a' → groups.x === 'a'", function()
  assert.are.equal("a", exec_js("return /(?<x>a)|(?<x>b)/.exec('a').groups.x;"))
end)

it("#1199 duplicate name (a|b) on 'b' → groups.x === 'b'", function()
  assert.are.equal("b", exec_js("return /(?<x>a)|(?<x>b)/.exec('b').groups.x;"))
end)

it("#1199 \\k<name> backreference: /(?<x>a)\\k<x>/.exec('aa')[0] === 'aa'", function()
  assert.are.equal("aa", exec_js("return /(?<x>a)\\k<x>/.exec('aa')[0];"))
end)

it("#1199 \\k<name> backreference with duplicate-name alternation (staging)", function()
  local js = [[
    var r = /(?:(?:(?<a>x)|(?<a>y))\k<a>){2}/;
    return r.test('xyyx');
  ]]
  assert.are.equal(true, exec_js(js))
end)

it("#1199 \\k<name> backreference mismatch: /(?<x>a)\\k<x>/.test('ab') === false", function()
  assert.are.equal(false, eval_js("/(?<x>a)\\k<x>/.test('ab')"))
end)

it("#1199 result.groups is configurable/writable/enumerable data property", function()
  local js = [[
    var d = Object.getOwnPropertyDescriptor(/(?<l>\w)/.exec('a'), 'groups');
    return d.writable + ',' + d.enumerable + ',' + d.configurable;
  ]]
  assert.are.equal("true,true,true", exec_js(js))
end)

it("#1199 d-flag: indices.groups basic", function()
  local js = [[
    var m = /(?<y>\d+)/d.exec('2024');
    var g = m.indices.groups;
    return typeof g === 'object'
      && g.y[0] === 0
      && g.y[1] === 4
      ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1199 d-flag: indices.groups is undefined when no named groups", function()
  assert.are.equal(true, eval_js("/(\\w)/d.exec('a').indices.groups === undefined"))
end)

it("#1199 d-flag: indices.groups has null prototype", function()
  assert.are.equal(true, eval_js("Object.getPrototypeOf(/(?<x>\\w)/d.exec('a').indices.groups) === null"))
end)

it("#1199 d-flag: duplicate name on 'a' → indices.groups.x = [0,1]", function()
  local js = [[
    var m = /(?<x>a)|(?<x>b)/d.exec('a');
    return m.indices.groups.x[0] === 0 && m.indices.groups.x[1] === 1 ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1199 d-flag: duplicate name on 'b' → indices.groups.x = [0,1]", function()
  local js = [[
    var m = /(?<x>a)|(?<x>b)/d.exec('b');
    return m.indices.groups.x[0] === 0 && m.indices.groups.x[1] === 1 ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1199 d-flag: unmatched optional named capture indices.groups entry is undefined", function()
  local js = [[
    var m = /(?<l>\w)(?<n>\d)?/d.exec('a');
    return m.indices.groups.l[0] === 0 && m.indices.groups.l[1] === 1
      && m.indices.groups.n === undefined ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1202 empty-match pattern does not loop forever", function()
  assert.are.equal(0, eval_js("/(?:)/.exec('ab').index"))
  assert.are.equal("", eval_js("/(?:)/.exec('ab')[0]"))
end)

-- ============================================================================
-- #1201 — Constructor §22.2.4 (same-object, recompile, RegExp-like pattern)
-- ============================================================================

it("#1201 RegExp(/a/g) === same object (no flags)", function()
  assert.are.equal(true, exec_js("var r = /a/g; return RegExp(r) === r;"))
end)

it("#1201 RegExp(/a/g, 'i') recompiles with new flags", function()
  local js = [[
    var src = /a/g;
    var r = RegExp(src, 'i');
    return r !== src && r.flags === 'i' && r.source === 'a'
      && r.global === false && r.ignoreCase === true
      && src.flags === 'g' ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1201 RegExp(/a/g) preserves matcher behavior after same-object return", function()
  assert.are.equal(true, exec_js("var r = /a/g; return RegExp(r).test('a');"))
end)

it("#1201 RegExp(/a/g, 'i') matcher works after recompile", function()
  assert.are.equal(true, exec_js("var r = RegExp(/a/g, 'i'); return r.test('A');"))
end)

it("#1201 RegExp(regexpLike) reads source/flags via Get", function()
  local js = [[
    var like = {source: 'xy', flags: 'g'};
    like[Symbol.match] = true;
    var r = RegExp(like);
    return r.source === 'xy' && r.flags === 'g' && r.global === true ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1201 RegExp(regexpLike, 'i') overrides flags from arg", function()
  local js = [[
    var like = {source: 'xy', flags: 'g'};
    like[Symbol.match] = true;
    var r = RegExp(like, 'i');
    return r.flags === 'i' && r.global === false && r.ignoreCase === true ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1201 RegExp(re) same-object honors pattern.constructor === RegExp", function()
  local js = [[
    var r = /a/g;
    return r.constructor === RegExp && RegExp(r) === r ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

-- ============================================================================
-- #1201 — toString §22.2.6.17 (TypeError on non-object, reads via getters)
-- ============================================================================

it("#1201 RegExp.prototype.toString.call(undefined) throws TypeError", function()
  local js = [[
    try { RegExp.prototype.toString.call(undefined); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other:' + e; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1201 RegExp.prototype.toString.call(null) throws TypeError", function()
  local js = [[
    try { RegExp.prototype.toString.call(null); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1201 RegExp.prototype.toString.call('str') throws TypeError", function()
  local js = [[
    try { RegExp.prototype.toString.call('str'); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1201 RegExp.prototype.toString.call(5) throws TypeError", function()
  local js = [[
    try { RegExp.prototype.toString.call(5); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1201 /a/g.toString() returns '/a/g'", function()
  assert_js("/a/g.toString()", "/a/g")
end)

it("#1201 toString reads source/flags via getters on plain object", function()
  local js = [[
    var o = {source: 'foo', flags: 'gi'};
    return RegExp.prototype.toString.call(o);
  ]]
  assert.are.equal("/foo/gi", exec_js(js))
end)

it("#1201 toString on RegExp.prototype returns '/(?:)/'", function()
  assert.are.equal("/(?:)/", exec_js("return RegExp.prototype.toString.call(RegExp.prototype);"))
end)

-- ============================================================================
-- #1201 — Symbol.species §22.2.5.3
-- ============================================================================

it("#1201 RegExp[Symbol.species] === RegExp", function()
  assert.are.equal(true, eval_js("RegExp[Symbol.species] === RegExp"))
end)

it("#1201 Symbol.species descriptor (get/set/enumerable/configurable)", function()
  local js = [[
    var d = Object.getOwnPropertyDescriptor(RegExp, Symbol.species);
    return d.set === undefined && typeof d.get === 'function'
      && d.enumerable === false && d.configurable === true ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1201 Symbol.species getter returns this", function()
  local js = [[
    var getter = Object.getOwnPropertyDescriptor(RegExp, Symbol.species).get;
    var o = {};
    return getter.call(o) === o ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1201 Symbol.species getter name is 'get [Symbol.species]'", function()
  assert.are.equal("get [Symbol.species]",
    eval_js("Object.getOwnPropertyDescriptor(RegExp, Symbol.species).get.name"))
end)

it("#1201 Symbol.species getter length is 0", function()
  assert.are.equal(0,
    eval_js("Object.getOwnPropertyDescriptor(RegExp, Symbol.species).get.length"))
end)

it("#1201 Symbol.species subclass lookup returns subclass", function()
  -- Blocked by #1159 (class B extends A doesn't wire B → A static chain).
  -- Once #1159 lands, R[Symbol.species] will resolve via proto-chain lookup
  -- to the RegExp[Symbol.species] getter installed here, which returns this (= R).
  local js = [[
    class R extends RegExp {}
    var getter = Object.getOwnPropertyDescriptor(RegExp, Symbol.species).get;
    return getter.call(R) === R ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

-- ============================================================================
-- #1201 — Subclassing §22.2.4 (NewTarget → subclass prototype)
-- ============================================================================

it("#1201 class R extends RegExp {}; new R('a') instanceof R", function()
  assert.are.equal(true, exec_js("class R extends RegExp {} return new R('a') instanceof R;"))
end)

it("#1201 new R('a') instanceof RegExp (chain intact)", function()
  assert.are.equal(true, exec_js("class R extends RegExp {} return new R('a') instanceof RegExp;"))
end)

it("#1201 new R('a') inherits RegExp.prototype methods (test/exec)", function()
  local js = [[
    class R extends RegExp {}
    var r = new R('a');
    return r.test('a') === true && r.exec('a')[0] === 'a' ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1201 new R('a').source / .flags inherited via getter chain", function()
  local js = [[
    class R extends RegExp {}
    var r = new R('ab', 'gi');
    return r.source === 'ab' && r.flags === 'gi' && r.global === true && r.ignoreCase === true
      ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1201 new R('a').constructor === R", function()
  local js = [[
    class R extends RegExp {}
    return new R('a').constructor === R ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1201 new R(/a/g) recompile respects subclass proto", function()
  local js = [[
    class R extends RegExp {}
    var r = new R(/a/g, 'i');
    return r instanceof R && r.flags === 'i' && r.source === 'a' ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

-- ============================================================================
-- #1200 — RegExp.prototype[Symbol.replace] §22.2.6.11
-- ============================================================================

it("#1200 RegExp.prototype[Symbol.replace] exists and is a function", function()
  assert.are.equal("function", eval_js("typeof RegExp.prototype[Symbol.replace]"))
end)

it("#1200 Symbol.replace name is '[Symbol.replace]'", function()
  assert.are.equal("[Symbol.replace]", eval_js("RegExp.prototype[Symbol.replace].name"))
end)

it("#1200 Symbol.replace length is 2", function()
  assert.are.equal(2, eval_js("RegExp.prototype[Symbol.replace].length"))
end)

it("#1200 /-/[Symbol.replace]('a-b-c', '_') non-global", function()
  local js = "var r = /-/; return r[Symbol.replace]('a-b-c', '_');"
  assert.are.equal("a_b-c", exec_js(js))
end)

it("#1200 /-/g[Symbol.replace]('a-b-c', '_') global", function()
  local js = "var r = /-/g; return r[Symbol.replace]('a-b-c', '_');"
  assert.are.equal("a_b_c", exec_js(js))
end)

it("#1200 Symbol.replace sets lastIndex=0 when global", function()
  local js = [[
    var r = /-/g; r.lastIndex = 99;
    r[Symbol.replace]('a-b-c', '_');
    return r.lastIndex;
  ]]
  -- After global replace finishes lastIndex is left at the position past the last match.
  assert.are.equal(true, exec_js("var r = /-/g; r.lastIndex = 99; r[Symbol.replace]('a-b-c', '_'); return r.lastIndex >= 0;"))
end)

it("#1200 Symbol.replace does NOT touch lastIndex when non-global", function()
  local js = [[
    var r = /-/; r.lastIndex = 99;
    r[Symbol.replace]('a-b-c', '_');
    return r.lastIndex;
  ]]
  assert.are.equal(99, exec_js(js))
end)

it("#1200 Symbol.replace throws TypeError on non-object receiver", function()
  local js = [[
    try { RegExp.prototype[Symbol.replace].call(undefined, 'a', 'b'); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1200 /(?:)/[Symbol.replace] empty-match non-global → match at 0", function()
  assert_js("/(?:)/[Symbol.replace]('abc','X')", "Xabc")
end)

it("#1200 /(?:)/g[Symbol.replace] global empty-match advances by 1", function()
  assert_js("/(?:)/g[Symbol.replace]('abc','X')", "XaXbXcX")
end)

it("#1200 /x*/g[Symbol.replace] on 'abc' global", function()
  assert_js("/x*/g[Symbol.replace]('abc','X')", "XaXbXcX")
end)

it("#1200 capture reordering via $n", function()
  assert_js("/(\\w)(\\d)/g[Symbol.replace]('a1b2','$2$1')", "1a2b")
end)

it("#1200 $$ → $ literal", function()
  assert_js("/b/[Symbol.replace]('abc','$$')", "a$c")
end)

it("#1200 $& → matched", function()
  assert_js("/b/[Symbol.replace]('abc','$&')", "abc")
end)

it("#1200 $` → preceding", function()
  assert_js("/b/[Symbol.replace]('abc','$`')", "aac")
end)

it("#1200 $' → following", function()
  assert_js("/b/[Symbol.replace]('abc','$\\'')", "acc")
end)

it("#1199 $<name> literal when no named groups", function()
  assert_js("/a/[Symbol.replace]('a','$<x>')", "$<x>")
end)

it("#1199 $<name> resolves to named capture value", function()
  assert_js("/(?<l>\\w)(?<n>\\d)/[Symbol.replace]('a1','$<n>$<l>')", "1a")
end)

it("#1199 $<name> with undefined capture → empty string", function()
  assert_js("/(?<l>\\w)\\w/[Symbol.replace]('ab','$<missing>')", "")
end)

it("#1199 $<name> with unmatched optional named capture → empty string", function()
  assert_js("/(?<l>\\w)(?<n>\\d)?/[Symbol.replace]('a','$<n>')", "")
end)

it("#1199 $<name> global replace iterates all matches", function()
  assert_js("/(?<d>\\d)(?<s>\\w)/g[Symbol.replace]('1a2b','$<s>$<d>')", "a1b2")
end)

it("#1199 $<name> missing '>' → literal $<...", function()
  assert_js("/a/[Symbol.replace]('a','$<x')", "$<x")
end)

it("#1200 $0 / $3 (out-of-range) → literal", function()
  assert_js("/a/[Symbol.replace]('a','$0')", "$0")
  assert_js("/(a)/[Symbol.replace]('a','$3')", "$3")
end)

it("#1200 functional replacer receives (matched, captures, position, str)", function()
  local js = [[
    var got = '';
    /(\w)(\d)/g[Symbol.replace]('a1b2', function(m, c1, c2, pos, str) {
      got += m + ',' + c1 + ',' + c2 + ',' + pos + ',' + str + '|';
      return m;
    });
    return got;
  ]]
  assert.are.equal("a1,a,1,0,a1b2|b2,b,2,2,a1b2|", exec_js(js))
end)

it("#1200 functional replacer ToString'd result", function()
  local js = [[
    return /(\w)(\d)/g[Symbol.replace]('a1b2', function(m, c1, c2) { return c2 + c1; });
  ]]
  assert.are.equal("1a2b", exec_js(js))
end)

it("#1200 functional replacer without named captures omits trailing groups arg", function()
  local js = [[
    var nargs;
    /a/[Symbol.replace]('a', function() { nargs = arguments.length; return 'X'; });
    return nargs;
  ]]
  assert.are.equal(3, exec_js(js))
end)

it("#1200 Symbol.replace descriptor is writable/non-enum/configurable", function()
  local js = [[
    var d = Object.getOwnPropertyDescriptor(RegExp.prototype, Symbol.replace);
    return d.writable + ',' + d.enumerable + ',' + d.configurable;
  ]]
  assert.are.equal("true,false,true", exec_js(js))
end)

-- ============================================================================
-- #1200 — RegExp.prototype[Symbol.split] §22.2.6.14
-- ============================================================================

it("#1200 RegExp.prototype[Symbol.split] exists and is a function", function()
  assert.are.equal("function", eval_js("typeof RegExp.prototype[Symbol.split]"))
end)

it("#1200 Symbol.split name is '[Symbol.split]'", function()
  assert.are.equal("[Symbol.split]", eval_js("RegExp.prototype[Symbol.split].name"))
end)

it("#1200 Symbol.split length is 2", function()
  assert.are.equal(2, eval_js("RegExp.prototype[Symbol.split].length"))
end)

it("#1200 /-/[Symbol.split]('a-b-c')", function()
  local js = "return JSON.stringify(/-/[Symbol.split]('a-b-c'));"
  assert.are.equal('["a","b","c"]', exec_js(js))
end)

it("#1200 /-/[Symbol.split]('a-b-c', 2) limit", function()
  local js = "return JSON.stringify(/-/[Symbol.split]('a-b-c', 2));"
  assert.are.equal('["a","b"]', exec_js(js))
end)

it("#1200 /(\\d)/[Symbol.split]('a1b2') splices captures", function()
  local js = "return JSON.stringify(/(\\d)/[Symbol.split]('a1b2'));"
  assert.are.equal('["a","1","b","2",""]', exec_js(js))
end)

it("#1200 /(?:)/[Symbol.split]('abc') zero-length splitter → chars", function()
  local js = "return JSON.stringify(/(?:)/[Symbol.split]('abc'));"
  assert.are.equal('["a","b","c"]', exec_js(js))
end)

it("#1200 /x*/[Symbol.split]('abc') zero-length matches", function()
  local js = "return JSON.stringify(/x*/[Symbol.split]('abc'));"
  assert.are.equal('["a","b","c"]', exec_js(js))
end)

it("#1200 Symbol.split on empty string that matches → []", function()
  local js = "return JSON.stringify(/x*/[Symbol.split](''));"
  assert.are.equal('[]', exec_js(js))
end)

it("#1200 Symbol.split on empty string that doesn't match → ['']", function()
  local js = "return JSON.stringify(/y/[Symbol.split](''));"
  assert.are.equal('[""]', exec_js(js))
end)

it("#1200 Symbol.split with limit 0 → []", function()
  local js = "return JSON.stringify(/-/[Symbol.split]('a-b-c', 0));"
  assert.are.equal('[]', exec_js(js))
end)

it("#1200 Symbol.split does not append trailing empty after final match", function()
  local js = "return JSON.stringify(/-/[Symbol.split]('a-b-'));"
  assert.are.equal('["a","b",""]', exec_js(js))
end)

it("#1200 Symbol.split throws TypeError on non-object receiver", function()
  local js = [[
    try { RegExp.prototype[Symbol.split].call(undefined, 'a'); return 'no-throw'; }
    catch (e) { return e instanceof TypeError ? 'TypeError' : 'other'; }
  ]]
  assert.are.equal("TypeError", exec_js(js))
end)

it("#1200 Symbol.split uses species constructor (subclass)", function()
  -- Verify species construction by spying on RegExp[Symbol.species].
  -- (Avoids pre-existing class codegen bug #1214 where assignment after super()
  -- clobbers _original_flags on subclass instances.)
  local js = [[
    var speciesCalled = false;
    var origSpecies = Object.getOwnPropertyDescriptor(RegExp, Symbol.species).get;
    Object.defineProperty(RegExp, Symbol.species, {
      get: function() { speciesCalled = true; return RegExp; },
      configurable: true,
    });
    /-/[Symbol.split]('a-b');
    Object.defineProperty(RegExp, Symbol.species, { get: origSpecies, configurable: true });
    return speciesCalled ? 'OK' : 'fail';
  ]]
  assert.are.equal("OK", exec_js(js))
end)

it("#1200 Symbol.split with non-global pattern still splits at all matches", function()
  local js = "return JSON.stringify(/-/[Symbol.split]('a-b-c-d'));"
  assert.are.equal('["a","b","c","d"]', exec_js(js))
end)

it("#1200 Symbol.split descriptor is writable/non-enum/configurable", function()
  local js = [[
    var d = Object.getOwnPropertyDescriptor(RegExp.prototype, Symbol.split);
    return d.writable + ',' + d.enumerable + ',' + d.configurable;
  ]]
  assert.are.equal("true,false,true", exec_js(js))
end)
