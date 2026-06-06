local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local run_js, expr_code = H.run_js, H.expr_code

-- ============================================================================
-- Unit tests — preamble structure
-- ============================================================================

it("_ljs_number_prototype declared before helpers", function()
  local code = H.transpile_ok("let x = 1;")
  local proto_pos = code:find("local _ljs_number_prototype", 1, true)
  local fn_pos = code:find("local function _ljs_fn", 1, true)
  assert(proto_pos, "expected _ljs_number_prototype declaration")
  assert(fn_pos, "expected _ljs_fn definition")
  assert(proto_pos < fn_pos, "_ljs_number_prototype must come before _ljs_fn")
end)

it("_ljs_string_prototype declared before helpers", function()
  local code = H.transpile_ok("let x = 1;")
  local proto_pos = code:find("local _ljs_string_prototype", 1, true)
  local fn_pos = code:find("local function _ljs_fn", 1, true)
  assert(proto_pos, "expected _ljs_string_prototype declaration")
  assert(fn_pos, "expected _ljs_fn definition")
  assert(proto_pos < fn_pos, "_ljs_string_prototype must come before _ljs_fn")
end)

it("_ljs_boolean_prototype declared before helpers", function()
  local code = H.transpile_ok("let x = 1;")
  local proto_pos = code:find("local _ljs_boolean_prototype", 1, true)
  local fn_pos = code:find("local function _ljs_fn", 1, true)
  assert(proto_pos, "expected _ljs_boolean_prototype declaration")
  assert(fn_pos, "expected _ljs_fn definition")
  assert(proto_pos < fn_pos, "_ljs_boolean_prototype must come before _ljs_fn")
end)

it("_ljs_to_object emitted before _ljs_call_member", function()
  local code = H.transpile_ok("let x = 1;")
  local to_obj_pos = code:find("local function _ljs_to_object", 1, true)
  local call_mem_pos = code:find("local function _ljs_call_member", 1, true)
  assert(to_obj_pos, "expected _ljs_to_object helper")
  assert(call_mem_pos, "expected _ljs_call_member helper")
  assert(to_obj_pos < call_mem_pos, "_ljs_to_object must come before _ljs_call_member")
end)

it("_ljs_number_prototype.toString emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("_ljs_number_prototype.toString", 1, true), "expected number toString method")
end)

it("_ljs_string_prototype.toString emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("_ljs_string_prototype.toString", 1, true), "expected string toString method")
end)

it("_ljs_boolean_prototype.toString emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("_ljs_boolean_prototype.toString", 1, true), "expected boolean toString method")
end)

it("Number.prototype = _ljs_number_prototype", function()
  local code = H.transpile_ok("let x = 1;")
  assert(
    code:find("Number.prototype = _ljs_number_prototype", 1, true),
    "expected Number.prototype assignment"
  )
end)

it("String.prototype = _ljs_string_prototype", function()
  local code = H.transpile_ok("let x = 1;")
  assert(
    code:find("String.prototype = _ljs_string_prototype", 1, true),
    "expected String.prototype assignment"
  )
end)

it("Boolean.prototype = _ljs_boolean_prototype", function()
  local code = H.transpile_ok("let x = 1;")
  assert(
    code:find("Boolean.prototype = _ljs_boolean_prototype", 1, true),
    "expected Boolean.prototype assignment"
  )
end)

-- ============================================================================
-- Integration tests — Number.prototype.toString
-- ============================================================================

it("(42).toString() returns '42'", function()
  local out = run_js([[
    console.log((42).toString());
  ]])
  assert.are.equal("42\n", out)
end)

it("(0).toString() returns '0'", function()
  local out = run_js([[
    console.log((0).toString());
  ]])
  assert.are.equal("0\n", out)
end)

it("(-1).toString() returns '-1'", function()
  local out = run_js([[
    console.log((-1).toString());
  ]])
  assert.are.equal("-1\n", out)
end)

it("(NaN).toString() returns 'NaN'", function()
  local out = run_js([[
    console.log((NaN).toString());
  ]])
  assert.are.equal("NaN\n", out)
end)

it("Number(42).toString() via explicit constructor call", function()
  local out = run_js([[
    console.log(Number(42).toString());
  ]])
  assert.are.equal("42\n", out)
end)

-- ============================================================================
-- Integration tests — String.prototype.toString
-- ============================================================================

it("'hello'.toString() returns 'hello'", function()
  local out = run_js([[
    console.log("hello".toString());
  ]])
  assert.are.equal("hello\n", out)
end)

it("empty string toString returns empty string", function()
  local out = run_js([[
    console.log("".toString() === "");
  ]])
  assert.are.equal("true\n", out)
end)

it("String('abc').toString() via explicit constructor call", function()
  local out = run_js([[
    console.log(String("abc").toString());
  ]])
  assert.are.equal("abc\n", out)
end)

-- ============================================================================
-- Integration tests — Boolean.prototype.toString
-- ============================================================================

it("true.toString() returns 'true'", function()
  local out = run_js([[
    console.log(true.toString());
  ]])
  assert.are.equal("true\n", out)
end)

it("false.toString() returns 'false'", function()
  local out = run_js([[
    console.log(false.toString());
  ]])
  assert.are.equal("false\n", out)
end)

it("Boolean(true).toString() via explicit constructor call", function()
  local out = run_js([[
    console.log(Boolean(true).toString());
  ]])
  assert.are.equal("true\n", out)
end)

-- ============================================================================
-- Integration tests — valueOf
-- ============================================================================

it("(42).valueOf() returns 42", function()
  local out = run_js([[
    console.log((42).valueOf());
  ]])
  assert.are.equal("42\n", out)
end)

it("'hello'.valueOf() returns 'hello'", function()
  local out = run_js([[
    console.log("hello".valueOf());
  ]])
  assert.are.equal("hello\n", out)
end)

it("true.valueOf() returns true", function()
  local out = run_js([[
    console.log(true.valueOf());
  ]])
  assert.are.equal("true\n", out)
end)

-- ============================================================================
-- Integration tests — constructor call vs new (typeof)
-- ============================================================================

it("typeof Number(42) is 'number'", function()
  local out = run_js([[
    console.log(typeof Number(42));
  ]])
  assert.are.equal("number\n", out)
end)

it("typeof new Number(42) is 'object'", function()
  local out = run_js([[
    console.log(typeof new Number(42));
  ]])
  assert.are.equal("object\n", out)
end)

it("new Number(42).valueOf() returns 42", function()
  local out = run_js([[
    console.log(new Number(42).valueOf());
  ]])
  assert.are.equal("42\n", out)
end)

it("new Number(42).toString() returns '42'", function()
  local out = run_js([[
    console.log(new Number(42).toString());
  ]])
  assert.are.equal("42\n", out)
end)

it("typeof String('a') is 'string'", function()
  local out = run_js([[
    console.log(typeof String("a"));
  ]])
  assert.are.equal("string\n", out)
end)

it("typeof new String('a') is 'object'", function()
  local out = run_js([[
    console.log(typeof new String("a"));
  ]])
  assert.are.equal("object\n", out)
end)

it("new String('a').valueOf() returns 'a'", function()
  local out = run_js([[
    console.log(new String("a").valueOf());
  ]])
  assert.are.equal("a\n", out)
end)

it("new String('a').toString() returns 'a'", function()
  local out = run_js([[
    console.log(new String("a").toString());
  ]])
  assert.are.equal("a\n", out)
end)

it("typeof Boolean(true) is 'boolean'", function()
  local out = run_js([[
    console.log(typeof Boolean(true));
  ]])
  assert.are.equal("boolean\n", out)
end)

it("typeof new Boolean(true) is 'object'", function()
  local out = run_js([[
    console.log(typeof new Boolean(true));
  ]])
  assert.are.equal("object\n", out)
end)

it("new Boolean(true).valueOf() returns true", function()
  local out = run_js([[
    console.log(new Boolean(true).valueOf());
  ]])
  assert.are.equal("true\n", out)
end)

it("new Boolean(false).valueOf() returns false", function()
  local out = run_js([[
    console.log(new Boolean(false).valueOf());
  ]])
  assert.are.equal("false\n", out)
end)

-- ============================================================================
-- Integration tests — no regression on objects
-- ============================================================================

it("object toString still returns [object Object]", function()
  local out = run_js([[
    let o = {};
    console.log(o.toString());
  ]])
  assert.are.equal("[object Object]\n", out)
end)

it("object hasOwnProperty still works", function()
  local out = run_js([[
    let o = { x: 1 };
    console.log(o.hasOwnProperty("x"));
    console.log(o.hasOwnProperty("y"));
  ]])
  assert.are.equal("true\nfalse\n", out)
end)

-- ============================================================================
-- Integration tests — prototype chain
-- ============================================================================

it("boxed number inherits Object.prototype.hasOwnProperty", function()
  local out = run_js([[
    console.log((42).hasOwnProperty("toString"));
  ]])
  assert.are.equal("false\n", out)
end)

it("boxed string inherits Object.prototype.hasOwnProperty", function()
  local out = run_js([[
    console.log("hello".hasOwnProperty("toString"));
  ]])
  assert.are.equal("false\n", out)
end)

it("boxed boolean inherits Object.prototype.hasOwnProperty", function()
  local out = run_js([[
    console.log(true.hasOwnProperty("toString"));
  ]])
  assert.are.equal("false\n", out)
end)

it("Number.prototype.constructor === Number", function()
  local out = run_js([[
    console.log(Number.prototype.constructor === Number);
  ]])
  assert.are.equal("true\n", out)
end)

it("String.prototype.constructor === String", function()
  local out = run_js([[
    console.log(String.prototype.constructor === String);
  ]])
  assert.are.equal("true\n", out)
end)

it("Boolean.prototype.constructor === Boolean", function()
  local out = run_js([[
    console.log(Boolean.prototype.constructor === Boolean);
  ]])
  assert.are.equal("true\n", out)
end)

-- ============================================================================
-- Boolean constructor — type coercion (ECMA ToBoolean)
-- ============================================================================

it("Boolean() returns false (no args)", function()
  local out = run_js([[ console.log(Boolean()); ]])
  assert.are.equal("false\n", out)
end)

it("Boolean(0) returns false", function()
  local out = run_js([[ console.log(Boolean(0)); ]])
  assert.are.equal("false\n", out)
end)

it("Boolean(-1) returns true", function()
  local out = run_js([[ console.log(Boolean(-1)); ]])
  assert.are.equal("true\n", out)
end)

it("Boolean(42) returns true", function()
  local out = run_js([[ console.log(Boolean(42)); ]])
  assert.are.equal("true\n", out)
end)

it("Boolean('') returns false", function()
  local out = run_js([[ console.log(Boolean("")); ]])
  assert.are.equal("false\n", out)
end)

it("Boolean('hello') returns true", function()
  local out = run_js([[ console.log(Boolean("hello")); ]])
  assert.are.equal("true\n", out)
end)

it("Boolean(null) returns false", function()
  local out = run_js([[ console.log(Boolean(null)); ]])
  assert.are.equal("false\n", out)
end)

it("Boolean(undefined) returns false", function()
  local out = run_js([[ console.log(Boolean(undefined)); ]])
  assert.are.equal("false\n", out)
end)

it("Boolean({}) returns true", function()
  local out = run_js([[ console.log(Boolean({})); ]])
  assert.are.equal("true\n", out)
end)

it("new Boolean(0).valueOf() returns false", function()
  local out = run_js([[ console.log(new Boolean(0).valueOf()); ]])
  assert.are.equal("false\n", out)
end)

it("new Boolean('').valueOf() returns false", function()
  local out = run_js([[ console.log(new Boolean("").valueOf()); ]])
  assert.are.equal("false\n", out)
end)

it("new Boolean(0).toString() returns 'false'", function()
  local out = run_js([[ console.log(new Boolean(0).toString()); ]])
  assert.are.equal("false\n", out)
end)

-- ============================================================================
-- Number constructor — type coercion (ECMA ToNumber)
-- ============================================================================

it("Number() returns 0 (no args)", function()
  local out = run_js([[ console.log(Number()); ]])
  assert.are.equal("0\n", out)
end)

it("Number(true) returns 1", function()
  local out = run_js([[ console.log(Number(true)); ]])
  assert.are.equal("1\n", out)
end)

it("Number(false) returns 0", function()
  local out = run_js([[ console.log(Number(false)); ]])
  assert.are.equal("0\n", out)
end)

it("Number(null) returns 0", function()
  local out = run_js([[ console.log(Number(null)); ]])
  assert.are.equal("0\n", out)
end)

it("Number(undefined) returns NaN", function()
  local out = run_js([[ console.log(isNaN(Number(undefined))); ]])
  assert.are.equal("true\n", out)
end)

it("Number('hello') returns NaN", function()
  local out = run_js([[ console.log(isNaN(Number("hello"))); ]])
  assert.are.equal("true\n", out)
end)

it("Number('42') returns 42", function()
  local out = run_js([[ console.log(Number("42")); ]])
  assert.are.equal("42\n", out)
end)

it("Number('') returns 0", function()
  local out = run_js([[ console.log(Number("")); ]])
  assert.are.equal("0\n", out)
end)

it("typeof new Number() is 'object'", function()
  local out = run_js([[ console.log(typeof new Number()); ]])
  assert.are.equal("object\n", out)
end)

it("new Number().valueOf() returns 0", function()
  local out = run_js([[ console.log(new Number().valueOf()); ]])
  assert.are.equal("0\n", out)
end)

-- ============================================================================
-- String constructor — type coercion (ECMA ToString)
-- ============================================================================

it("String() returns empty string (no args)", function()
  local out = run_js([[ console.log(String() === ""); ]])
  assert.are.equal("true\n", out)
end)

it("String(undefined) returns 'undefined'", function()
  local out = run_js([[ console.log(String(undefined)); ]])
  assert.are.equal("undefined\n", out)
end)

it("String(null) returns 'null'", function()
  local out = run_js([[ console.log(String(null)); ]])
  assert.are.equal("null\n", out)
end)

it("String(0) returns '0'", function()
  local out = run_js([[ console.log(String(0)); ]])
  assert.are.equal("0\n", out)
end)

it("String(42) returns '42'", function()
  local out = run_js([[ console.log(String(42)); ]])
  assert.are.equal("42\n", out)
end)

it("String(true) returns 'true'", function()
  local out = run_js([[ console.log(String(true)); ]])
  assert.are.equal("true\n", out)
end)

it("String(false) returns 'false'", function()
  local out = run_js([[ console.log(String(false)); ]])
  assert.are.equal("false\n", out)
end)

it("typeof new String() is 'object'", function()
  local out = run_js([[ console.log(typeof new String()); ]])
  assert.are.equal("object\n", out)
end)

it("new String().valueOf() returns empty string", function()
  local out = run_js([[ console.log(new String().valueOf() === ""); ]])
  assert.are.equal("true\n", out)
end)

-- ============================================================================
-- Number.prototype.toString — edge cases
-- ============================================================================

it("(3.14).toString() returns '3.14'", function()
  local out = run_js([[ console.log((3.14).toString()); ]])
  assert.are.equal("3.14\n", out)
end)

it("(-3.14).toString() returns '-3.14'", function()
  local out = run_js([[ console.log((-3.14).toString()); ]])
  assert.are.equal("-3.14\n", out)
end)

it("(100).toString() returns '100'", function()
  local out = run_js([[ console.log((100).toString()); ]])
  assert.are.equal("100\n", out)
end)

-- ============================================================================
-- Negative cases — null/undefined property access throws
-- ============================================================================

it("null.toString() throws error", function()
  local out = run_js([[
    try { null.toString(); console.log("no error"); }
    catch(e) { console.log("error"); }
  ]])
  assert.are.equal("error\n", out)
end)

it("undefined.toString() throws error", function()
  local out = run_js([[
    try { undefined.toString(); console.log("no error"); }
    catch(e) { console.log("error"); }
  ]])
  assert.are.equal("error\n", out)
end)

-- ============================================================================
-- Chained / nested boxing
-- ============================================================================

it("Number(42).toString() — constructor returns primitive then re-boxes", function()
  local out = run_js([[ console.log(Number(42).toString()); ]])
  assert.are.equal("42\n", out)
end)

it("String('a').valueOf() — constructor returns primitive then re-boxes", function()
  local out = run_js([[ console.log(String("a").valueOf()); ]])
  assert.are.equal("a\n", out)
end)

it("Boolean(true).valueOf() — constructor returns primitive then re-boxes", function()
  local out = run_js([[ console.log(Boolean(true).valueOf()); ]])
  assert.are.equal("true\n", out)
end)

-- ============================================================================
-- Property set on primitive is silently ignored
-- ============================================================================

it("setting property on number primitive is silently ignored", function()
  local out = run_js([[
    let x = 42;
    x.custom = "nope";
    console.log(x.custom === undefined);
  ]])
  assert.are.equal("true\n", out)
end)

it("setting property on string primitive is silently ignored", function()
  local out = run_js([[
    let s = "hello";
    s.custom = "nope";
    console.log(s.custom === undefined);
  ]])
  assert.are.equal("true\n", out)
end)

-- ============================================================================
-- Constructor identity on boxed objects
-- ============================================================================

it("new Number(1).constructor === Number", function()
  local out = run_js([[ console.log(new Number(1).constructor === Number); ]])
  assert.are.equal("true\n", out)
end)

it("new String('a').constructor === String", function()
  local out = run_js([[ console.log(new String("a").constructor === String); ]])
  assert.are.equal("true\n", out)
end)

it("new Boolean(true).constructor === Boolean", function()
  local out = run_js([[ console.log(new Boolean(true).constructor === Boolean); ]])
  assert.are.equal("true\n", out)
end)
