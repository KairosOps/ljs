local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, emit_ok, run_js = H.transpile_ok, H.emit_ok, H.run_js

-- ============================================================================
-- BASIC OPTIONAL MEMBER ACCESS
-- ============================================================================

test("null?.x returns undefined", function()
  local out = run_js("console.log(null?.x);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("undefined?.foo returns undefined", function()
  local out = run_js("console.log(undefined?.foo);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("{a:1}?.a returns 1", function()
  local out = run_js("console.log(({a:1})?.a);")
  assert_eq(out:gsub("%s+", ""), "1")
end)

-- ============================================================================
-- COMPUTED ACCESS
-- ============================================================================

test("null?.[0] returns undefined", function()
  local out = run_js("console.log(null?.[0]);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("[10,20]?.[1] returns 20", function()
  local out = run_js("console.log([10,20]?.[1]);")
  assert_eq(out:gsub("%s+", ""), "20")
end)

-- ============================================================================
-- OPTIONAL CALL
-- ============================================================================

test("null?.() returns undefined", function()
  local out = run_js("console.log(null?.());")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("undefined?.() returns undefined", function()
  local out = run_js("console.log(undefined?.());")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("(function(){return 42})?.() returns 42", function()
  local out = run_js("console.log((function(){return 42})?.());")
  assert_eq(out:gsub("%s+", ""), "42")
end)

-- ============================================================================
-- CHAINING
-- ============================================================================

test("a?.b?.c with a=null returns undefined", function()
  local out = run_js("let a = null; console.log(a?.b?.c);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("a?.b?.c with a.b=null returns undefined", function()
  local out = run_js("let a = {b:null}; console.log(a?.b?.c);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("a?.b?.c with a.b.c=5 returns 5", function()
  local out = run_js("let a = {b:{c:5}}; console.log(a?.b?.c);")
  assert_eq(out:gsub("%s+", ""), "5")
end)

-- ============================================================================
-- MEMBER CALLS
-- ============================================================================

test("null?.toString() returns undefined", function()
  local out = run_js("console.log(null?.toString());")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("(42)?.toString() returns '42'", function()
  local out = run_js("console.log((42)?.toString());")
  assert_eq(out:gsub("%s+", ""), "42")
end)

test("({f(){return 1}})?.f() returns 1", function()
  local out = run_js("console.log(({f(){return 1}})?.f());")
  assert_eq(out:gsub("%s+", ""), "1")
end)

-- ============================================================================
-- NON-NULLISH FALSY VALUES DO NOT SHORT-CIRCUIT
-- ============================================================================

test("0?.toString() returns '0'", function()
  local out = run_js("console.log(0?.toString());")
  assert_eq(out:gsub("%s+", ""), "0")
end)

test('""?.length returns 0', function()
  local out = run_js('console.log(""?.length);')
  assert_eq(out:gsub("%s+", ""), "0")
end)

test("false?.toString() returns 'false'", function()
  local out = run_js("console.log(false?.toString());")
  assert_eq(out:gsub("%s+", ""), "false")
end)

-- ============================================================================
-- MIXED CHAINS
-- ============================================================================

test("a?.b.c with a={b:{c:3}} returns 3", function()
  local out = run_js("let a = {b:{c:3}}; console.log(a?.b.c);")
  assert_eq(out:gsub("%s+", ""), "3")
end)

test("a?.b.c with a=null returns undefined", function()
  local out = run_js("let a = null; console.log(a?.b.c);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("a?.b.c?.d with a={b:{c:{d:7}}} returns 7", function()
  local out = run_js("let a = {b:{c:{d:7}}}; console.log(a?.b.c?.d);")
  assert_eq(out:gsub("%s+", ""), "7")
end)

test("a?.b.c?.d with a={b:{c:null}} returns undefined", function()
  local out = run_js("let a = {b:{c:null}}; console.log(a?.b.c?.d);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

-- ============================================================================
-- CODEGEN OUTPUT VERIFICATION
-- ============================================================================

test("?. emits _ljs_is_nilish IIFE", function()
  local code = emit_ok("x?.y;")
  assert(code:find("_ljs_is_nilish", 1, true), "expected _ljs_is_nilish in output")
end)

test("?. emits _ljs_undefined in IIFE", function()
  local code = emit_ok("x?.y;")
  assert(code:find("_ljs_undefined", 1, true), "expected _ljs_undefined in output")
end)

-- ============================================================================
-- PRECEDENCE / ASSOCIATIVITY
-- ============================================================================

test("a ?? b?.c — nullish coalescing with optional chain", function()
  local out = run_js("let a = null; console.log(a ?? b?.c);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

test("a?.b || c — logical OR with optional chain", function()
  local out = run_js("let a = null; console.log(a?.b || 'fallback');")
  assert_eq(out:gsub("%s+", ""), "fallback")
end)

-- ============================================================================
-- OPTIONAL MEMBER CALL WITH THIS BINDING
-- ============================================================================

test("a?.b() with correct this binding", function()
  local out = run_js([[
    let a = {b: function() { return this.x; }, x: 42};
    console.log(a?.b());
  ]])
  assert_eq(out:gsub("%s+", ""), "42")
end)
