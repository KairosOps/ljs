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
