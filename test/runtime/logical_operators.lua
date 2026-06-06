local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- && operator (JS ToBoolean short-circuit)
-- ============================================================================

it("&& returns left when ToBoolean(left) is false (0)", function()
  assert.are.equal(0, eval_js("0 && true"))
end)

it("&& returns left when ToBoolean(left) is false (empty string)", function()
  assert.are.equal("", eval_js('"" && true'))
end)

it("&& returns left when ToBoolean(left) is false (NaN)", function()
  local val = eval_js("NaN && true")
  assert(val ~= val, "expected NaN")
end)

it("&& returns left when ToBoolean(left) is false (null)", function()
  local val = eval_js("null && true")
  assert(type(val) == "table", "expected _ljs_null (table)")
end)

it("&& returns left when ToBoolean(left) is false (false)", function()
  assert.are.equal(false, eval_js("false && true"))
end)

it("&& returns right when ToBoolean(left) is true", function()
  assert.are.equal(42, eval_js("1 && 42"))
end)

it("&& returns right when left is truthy (string)", function()
  assert.are.equal(42, eval_js('"hello" && 42'))
end)

it("&& returns right when left is truthy and right is falsy (false)", function()
  assert.are.equal(false, eval_js("1 && false"))
end)

it("&& returns right when left is truthy and right is falsy (0)", function()
  assert.are.equal(0, eval_js("1 && 0"))
end)

it("&& returns right when left is truthy and right is falsy (undefined)", function()
  assert.are.equal(true, exec_js("return (1 && undefined) === undefined;"))
end)

it("&& short-circuits: right not evaluated when left is falsy", function()
  local code = [[
    var called = false;
    function f() { called = true; return 1; }
    var r = 0 && f();
    return called;
  ]]
  assert.are.equal(false, exec_js(code))
end)

it("&& evaluates right when left is truthy", function()
  local code = [[
    var called = false;
    function f() { called = true; return 42; }
    var r = 1 && f();
    return r;
  ]]
  assert.are.equal(42, exec_js(code))
end)

-- ============================================================================
-- || operator (JS ToBoolean short-circuit)
-- ============================================================================

it("|| returns left when ToBoolean(left) is true", function()
  assert.are.equal(1, eval_js("1 || 42"))
end)

it("|| returns left when ToBoolean(left) is true (string)", function()
  assert.are.equal("hello", eval_js('"hello" || 42'))
end)

it("|| returns left when left is truthy (non-zero number)", function()
  assert.are.equal(42, eval_js("42 || 0"))
end)

it("|| returns right when ToBoolean(left) is false (0)", function()
  assert.are.equal("default", eval_js('0 || "default"'))
end)

it("|| returns right when ToBoolean(left) is false (empty string)", function()
  assert.are.equal("fallback", eval_js('"" || "fallback"'))
end)

it("|| returns right when ToBoolean(left) is false (NaN)", function()
  assert.are.equal(42, eval_js("NaN || 42"))
end)

it("|| returns right when ToBoolean(left) is false (null)", function()
  assert.are.equal(42, eval_js("null || 42"))
end)

it("|| returns right when ToBoolean(left) is false (false)", function()
  assert.are.equal(42, eval_js("false || 42"))
end)

it("|| returns right when ToBoolean(left) is false (undefined)", function()
  assert.are.equal(42, eval_js("undefined || 42"))
end)

it("|| short-circuits: right not evaluated when left is truthy", function()
  local code = [[
    var called = false;
    function f() { called = true; return 1; }
    var r = 1 || f();
    return called;
  ]]
  assert.are.equal(false, exec_js(code))
end)

it("|| evaluates right when left is falsy", function()
  local code = [[
    var called = false;
    function f() { called = true; return 42; }
    var r = 0 || f();
    return r;
  ]]
  assert.are.equal(42, exec_js(code))
end)

-- ============================================================================
-- Chained logical operators
-- ============================================================================

it("chained ||: 0 || 0 || 'found'", function()
  assert.are.equal("found", eval_js('0 || 0 || "found"'))
end)

it("chained &&: 1 && 2 && 3", function()
  assert.are.equal(3, eval_js("1 && 2 && 3"))
end)

it("chained &&: 1 && 0 && 3", function()
  assert.are.equal(0, eval_js("1 && 0 && 3"))
end)

it("mixed && and ||: 0 && true || 'yes'", function()
  assert.are.equal("yes", eval_js('0 && true || "yes"'))
end)

it("mixed && and ||: 1 && 0 || 'fallback'", function()
  assert.are.equal("fallback", eval_js('1 && 0 || "fallback"'))
end)
