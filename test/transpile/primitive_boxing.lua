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
  assert_eq(out, "42\n")
end)

it("(0).toString() returns '0'", function()
  local out = run_js([[
    console.log((0).toString());
  ]])
  assert_eq(out, "0\n")
end)

it("(-1).toString() returns '-1'", function()
  local out = run_js([[
    console.log((-1).toString());
  ]])
  assert_eq(out, "-1\n")
end)

it("(NaN).toString() returns 'NaN'", function()
  local out = run_js([[
    console.log((NaN).toString());
  ]])
  assert_eq(out, "NaN\n")
end)

it("Number(42).toString() via explicit constructor call", function()
  local out = run_js([[
    console.log(Number(42).toString());
  ]])
  assert_eq(out, "42\n")
end)

-- ============================================================================
-- Integration tests — String.prototype.toString
-- ============================================================================

it("'hello'.toString() returns 'hello'", function()
  local out = run_js([[
    console.log("hello".toString());
  ]])
  assert_eq(out, "hello\n")
end)

it("empty string toString returns empty string", function()
  local out = run_js([[
    console.log("".toString() === "");
  ]])
  assert_eq(out, "true\n")
end)

it("String('abc').toString() via explicit constructor call", function()
  local out = run_js([[
    console.log(String("abc").toString());
  ]])
  assert_eq(out, "abc\n")
end)

-- ============================================================================
-- Integration tests — Boolean.prototype.toString
-- ============================================================================

it("true.toString() returns 'true'", function()
  local out = run_js([[
    console.log(true.toString());
  ]])
  assert_eq(out, "true\n")
end)

it("false.toString() returns 'false'", function()
  local out = run_js([[
    console.log(false.toString());
  ]])
  assert_eq(out, "false\n")
end)

it("Boolean(true).toString() via explicit constructor call", function()
  local out = run_js([[
    console.log(Boolean(true).toString());
  ]])
  assert_eq(out, "true\n")
end)

-- ============================================================================
-- Integration tests — valueOf
-- ============================================================================

it("(42).valueOf() returns 42", function()
  local out = run_js([[
    console.log((42).valueOf());
  ]])
  assert_eq(out, "42\n")
end)

it("'hello'.valueOf() returns 'hello'", function()
  local out = run_js([[
    console.log("hello".valueOf());
  ]])
  assert_eq(out, "hello\n")
end)

it("true.valueOf() returns true", function()
  local out = run_js([[
    console.log(true.valueOf());
  ]])
  assert_eq(out, "true\n")
end)

-- ============================================================================
-- Integration tests — constructor call vs new (typeof)
-- ============================================================================

it("typeof Number(42) is 'number'", function()
  local out = run_js([[
    console.log(typeof Number(42));
  ]])
  assert_eq(out, "number\n")
end)

it("typeof new Number(42) is 'object'", function()
  local out = run_js([[
    console.log(typeof new Number(42));
  ]])
  assert_eq(out, "object\n")
end)

it("new Number(42).valueOf() returns 42", function()
  local out = run_js([[
    console.log(new Number(42).valueOf());
  ]])
  assert_eq(out, "42\n")
end)

it("new Number(42).toString() returns '42'", function()
  local out = run_js([[
    console.log(new Number(42).toString());
  ]])
  assert_eq(out, "42\n")
end)

it("typeof String('a') is 'string'", function()
  local out = run_js([[
    console.log(typeof String("a"));
  ]])
  assert_eq(out, "string\n")
end)

it("typeof new String('a') is 'object'", function()
  local out = run_js([[
    console.log(typeof new String("a"));
  ]])
  assert_eq(out, "object\n")
end)

it("new String('a').valueOf() returns 'a'", function()
  local out = run_js([[
    console.log(new String("a").valueOf());
  ]])
  assert_eq(out, "a\n")
end)

it("new String('a').toString() returns 'a'", function()
  local out = run_js([[
    console.log(new String("a").toString());
  ]])
  assert_eq(out, "a\n")
end)

it("typeof Boolean(true) is 'boolean'", function()
  local out = run_js([[
    console.log(typeof Boolean(true));
  ]])
  assert_eq(out, "boolean\n")
end)

it("typeof new Boolean(true) is 'object'", function()
  local out = run_js([[
    console.log(typeof new Boolean(true));
  ]])
  assert_eq(out, "object\n")
end)

it("new Boolean(true).valueOf() returns true", function()
  local out = run_js([[
    console.log(new Boolean(true).valueOf());
  ]])
  assert_eq(out, "true\n")
end)

it("new Boolean(false).valueOf() returns false", function()
  local out = run_js([[
    console.log(new Boolean(false).valueOf());
  ]])
  assert_eq(out, "false\n")
end)

-- ============================================================================
-- Integration tests — no regression on objects
-- ============================================================================

it("object toString still returns [object Object]", function()
  local out = run_js([[
    let o = {};
    console.log(o.toString());
  ]])
  assert_eq(out, "[object Object]\n")
end)

it("object hasOwnProperty still works", function()
  local out = run_js([[
    let o = { x: 1 };
    console.log(o.hasOwnProperty("x"));
    console.log(o.hasOwnProperty("y"));
  ]])
  assert_eq(out, "true\nfalse\n")
end)

-- ============================================================================
-- Integration tests — prototype chain
-- ============================================================================

it("boxed number inherits Object.prototype.hasOwnProperty", function()
  local out = run_js([[
    console.log((42).hasOwnProperty("toString"));
  ]])
  assert_eq(out, "false\n")
end)

it("boxed string inherits Object.prototype.hasOwnProperty", function()
  local out = run_js([[
    console.log("hello".hasOwnProperty("toString"));
  ]])
  assert_eq(out, "false\n")
end)

it("boxed boolean inherits Object.prototype.hasOwnProperty", function()
  local out = run_js([[
    console.log(true.hasOwnProperty("toString"));
  ]])
  assert_eq(out, "false\n")
end)

it("Number.prototype.constructor === Number", function()
  local out = run_js([[
    console.log(Number.prototype.constructor === Number);
  ]])
  assert_eq(out, "true\n")
end)

it("String.prototype.constructor === String", function()
  local out = run_js([[
    console.log(String.prototype.constructor === String);
  ]])
  assert_eq(out, "true\n")
end)

it("Boolean.prototype.constructor === Boolean", function()
  local out = run_js([[
    console.log(Boolean.prototype.constructor === Boolean);
  ]])
  assert_eq(out, "true\n")
end)

-- ============================================================================
-- Boolean constructor — type coercion (ECMA ToBoolean)
-- ============================================================================

it("Boolean() returns false (no args)", function()
  local out = run_js([[ console.log(Boolean()); ]])
  assert_eq(out, "false\n")
end)

it("Boolean(0) returns false", function()
  local out = run_js([[ console.log(Boolean(0)); ]])
  assert_eq(out, "false\n")
end)

it("Boolean(-1) returns true", function()
  local out = run_js([[ console.log(Boolean(-1)); ]])
  assert_eq(out, "true\n")
end)

it("Boolean(42) returns true", function()
  local out = run_js([[ console.log(Boolean(42)); ]])
  assert_eq(out, "true\n")
end)

it("Boolean('') returns false", function()
  local out = run_js([[ console.log(Boolean("")); ]])
  assert_eq(out, "false\n")
end)

it("Boolean('hello') returns true", function()
  local out = run_js([[ console.log(Boolean("hello")); ]])
  assert_eq(out, "true\n")
end)

it("Boolean(null) returns false", function()
  local out = run_js([[ console.log(Boolean(null)); ]])
  assert_eq(out, "false\n")
end)

it("Boolean(undefined) returns false", function()
  local out = run_js([[ console.log(Boolean(undefined)); ]])
  assert_eq(out, "false\n")
end)

it("Boolean({}) returns true", function()
  local out = run_js([[ console.log(Boolean({})); ]])
  assert_eq(out, "true\n")
end)

it("new Boolean(0).valueOf() returns false", function()
  local out = run_js([[ console.log(new Boolean(0).valueOf()); ]])
  assert_eq(out, "false\n")
end)

it("new Boolean('').valueOf() returns false", function()
  local out = run_js([[ console.log(new Boolean("").valueOf()); ]])
  assert_eq(out, "false\n")
end)

it("new Boolean(0).toString() returns 'false'", function()
  local out = run_js([[ console.log(new Boolean(0).toString()); ]])
  assert_eq(out, "false\n")
end)

-- ============================================================================
-- Number constructor — type coercion (ECMA ToNumber)
-- ============================================================================

it("Number() returns 0 (no args)", function()
  local out = run_js([[ console.log(Number()); ]])
  assert_eq(out, "0\n")
end)

it("Number(true) returns 1", function()
  local out = run_js([[ console.log(Number(true)); ]])
  assert_eq(out, "1\n")
end)

it("Number(false) returns 0", function()
  local out = run_js([[ console.log(Number(false)); ]])
  assert_eq(out, "0\n")
end)

it("Number(null) returns 0", function()
  local out = run_js([[ console.log(Number(null)); ]])
  assert_eq(out, "0\n")
end)

it("Number(undefined) returns NaN", function()
  local out = run_js([[ console.log(isNaN(Number(undefined))); ]])
  assert_eq(out, "true\n")
end)

it("Number('hello') returns NaN", function()
  local out = run_js([[ console.log(isNaN(Number("hello"))); ]])
  assert_eq(out, "true\n")
end)

it("Number('42') returns 42", function()
  local out = run_js([[ console.log(Number("42")); ]])
  assert_eq(out, "42\n")
end)

it("Number('') returns 0", function()
  local out = run_js([[ console.log(Number("")); ]])
  assert_eq(out, "0\n")
end)

it("typeof new Number() is 'object'", function()
  local out = run_js([[ console.log(typeof new Number()); ]])
  assert_eq(out, "object\n")
end)

it("new Number().valueOf() returns 0", function()
  local out = run_js([[ console.log(new Number().valueOf()); ]])
  assert_eq(out, "0\n")
end)

-- ============================================================================
-- String constructor — type coercion (ECMA ToString)
-- ============================================================================

it("String() returns empty string (no args)", function()
  local out = run_js([[ console.log(String() === ""); ]])
  assert_eq(out, "true\n")
end)

it("String(undefined) returns 'undefined'", function()
  local out = run_js([[ console.log(String(undefined)); ]])
  assert_eq(out, "undefined\n")
end)

it("String(null) returns 'null'", function()
  local out = run_js([[ console.log(String(null)); ]])
  assert_eq(out, "null\n")
end)

it("String(0) returns '0'", function()
  local out = run_js([[ console.log(String(0)); ]])
  assert_eq(out, "0\n")
end)

it("String(42) returns '42'", function()
  local out = run_js([[ console.log(String(42)); ]])
  assert_eq(out, "42\n")
end)

it("String(true) returns 'true'", function()
  local out = run_js([[ console.log(String(true)); ]])
  assert_eq(out, "true\n")
end)

it("String(false) returns 'false'", function()
  local out = run_js([[ console.log(String(false)); ]])
  assert_eq(out, "false\n")
end)

it("typeof new String() is 'object'", function()
  local out = run_js([[ console.log(typeof new String()); ]])
  assert_eq(out, "object\n")
end)

it("new String().valueOf() returns empty string", function()
  local out = run_js([[ console.log(new String().valueOf() === ""); ]])
  assert_eq(out, "true\n")
end)

-- ============================================================================
-- Number.prototype.toString — edge cases
-- ============================================================================

it("(3.14).toString() returns '3.14'", function()
  local out = run_js([[ console.log((3.14).toString()); ]])
  assert_eq(out, "3.14\n")
end)

it("(-3.14).toString() returns '-3.14'", function()
  local out = run_js([[ console.log((-3.14).toString()); ]])
  assert_eq(out, "-3.14\n")
end)

it("(100).toString() returns '100'", function()
  local out = run_js([[ console.log((100).toString()); ]])
  assert_eq(out, "100\n")
end)

-- ============================================================================
-- Negative cases — null/undefined property access throws
-- ============================================================================

it("null.toString() throws error", function()
  local out = run_js([[
    try { null.toString(); console.log("no error"); }
    catch(e) { console.log("error"); }
  ]])
  assert_eq(out, "error\n")
end)

it("undefined.toString() throws error", function()
  local out = run_js([[
    try { undefined.toString(); console.log("no error"); }
    catch(e) { console.log("error"); }
  ]])
  assert_eq(out, "error\n")
end)

-- ============================================================================
-- Chained / nested boxing
-- ============================================================================

it("Number(42).toString() — constructor returns primitive then re-boxes", function()
  local out = run_js([[ console.log(Number(42).toString()); ]])
  assert_eq(out, "42\n")
end)

it("String('a').valueOf() — constructor returns primitive then re-boxes", function()
  local out = run_js([[ console.log(String("a").valueOf()); ]])
  assert_eq(out, "a\n")
end)

it("Boolean(true).valueOf() — constructor returns primitive then re-boxes", function()
  local out = run_js([[ console.log(Boolean(true).valueOf()); ]])
  assert_eq(out, "true\n")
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
  assert_eq(out, "true\n")
end)

it("setting property on string primitive is silently ignored", function()
  local out = run_js([[
    let s = "hello";
    s.custom = "nope";
    console.log(s.custom === undefined);
  ]])
  assert_eq(out, "true\n")
end)

-- ============================================================================
-- Constructor identity on boxed objects
-- ============================================================================

it("new Number(1).constructor === Number", function()
  local out = run_js([[ console.log(new Number(1).constructor === Number); ]])
  assert_eq(out, "true\n")
end)

it("new String('a').constructor === String", function()
  local out = run_js([[ console.log(new String("a").constructor === String); ]])
  assert_eq(out, "true\n")
end)

it("new Boolean(true).constructor === Boolean", function()
  local out = run_js([[ console.log(new Boolean(true).constructor === Boolean); ]])
  assert_eq(out, "true\n")
end)
