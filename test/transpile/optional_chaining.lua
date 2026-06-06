local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, emit_ok, run_js = H.transpile_ok, H.emit_ok, H.run_js

-- ============================================================================
-- BASIC OPTIONAL MEMBER ACCESS
-- ============================================================================

it("null?.x returns undefined", function()
  local out = run_js("console.log(null?.x);")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("undefined?.foo returns undefined", function()
  local out = run_js("console.log(undefined?.foo);")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("{a:1}?.a returns 1", function()
  local out = run_js("console.log(({a:1})?.a);")
  assert.are.equal("1", out:gsub("%s+", ""))
end)

-- ============================================================================
-- COMPUTED ACCESS
-- ============================================================================

it("null?.[0] returns undefined", function()
  local out = run_js("console.log(null?.[0]);")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("[10,20]?.[1] returns 20", function()
  local out = run_js("console.log([10,20]?.[1]);")
  assert.are.equal("20", out:gsub("%s+", ""))
end)

-- ============================================================================
-- OPTIONAL CALL
-- ============================================================================

it("null?.() returns undefined", function()
  local out = run_js("console.log(null?.());")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("undefined?.() returns undefined", function()
  local out = run_js("console.log(undefined?.());")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("(function(){return 42})?.() returns 42", function()
  local out = run_js("console.log((function(){return 42})?.());")
  assert.are.equal("42", out:gsub("%s+", ""))
end)

-- ============================================================================
-- CHAINING
-- ============================================================================

it("a?.b?.c with a=null returns undefined", function()
  local out = run_js("let a = null; console.log(a?.b?.c);")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("a?.b?.c with a.b=null returns undefined", function()
  local out = run_js("let a = {b:null}; console.log(a?.b?.c);")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("a?.b?.c with a.b.c=5 returns 5", function()
  local out = run_js("let a = {b:{c:5}}; console.log(a?.b?.c);")
  assert.are.equal("5", out:gsub("%s+", ""))
end)

-- ============================================================================
-- MEMBER CALLS
-- ============================================================================

it("null?.toString() returns undefined", function()
  local out = run_js("console.log(null?.toString());")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("(42)?.toString() returns '42'", function()
  local out = run_js("console.log((42)?.toString());")
  assert.are.equal("42", out:gsub("%s+", ""))
end)

it("({f(){return 1}})?.f() returns 1", function()
  local out = run_js("console.log(({f(){return 1}})?.f());")
  assert.are.equal("1", out:gsub("%s+", ""))
end)

-- ============================================================================
-- NON-NULLISH FALSY VALUES DO NOT SHORT-CIRCUIT
-- ============================================================================

it("0?.toString() returns '0'", function()
  local out = run_js("console.log(0?.toString());")
  assert.are.equal("0", out:gsub("%s+", ""))
end)

it('""?.length returns 0', function()
  local out = run_js('console.log(""?.length);')
  assert.are.equal("0", out:gsub("%s+", ""))
end)

it("false?.toString() returns 'false'", function()
  local out = run_js("console.log(false?.toString());")
  assert.are.equal("false", out:gsub("%s+", ""))
end)

-- ============================================================================
-- MIXED CHAINS
-- ============================================================================

it("a?.b.c with a={b:{c:3}} returns 3", function()
  local out = run_js("let a = {b:{c:3}}; console.log(a?.b.c);")
  assert.are.equal("3", out:gsub("%s+", ""))
end)

it("a?.b.c with a=null returns undefined", function()
  local out = run_js("let a = null; console.log(a?.b.c);")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("a?.b.c?.d with a={b:{c:{d:7}}} returns 7", function()
  local out = run_js("let a = {b:{c:{d:7}}}; console.log(a?.b.c?.d);")
  assert.are.equal("7", out:gsub("%s+", ""))
end)

it("a?.b.c?.d with a={b:{c:null}} returns undefined", function()
  local out = run_js("let a = {b:{c:null}}; console.log(a?.b.c?.d);")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

-- ============================================================================
-- CODEGEN OUTPUT VERIFICATION
-- ============================================================================

it("?. emits _ljs_is_nilish IIFE", function()
  local code = emit_ok("x?.y;")
  assert(code:find("_ljs_is_nilish", 1, true), "expected _ljs_is_nilish in output")
end)

it("?. emits _ljs_undefined in IIFE", function()
  local code = emit_ok("x?.y;")
  assert(code:find("_ljs_undefined", 1, true), "expected _ljs_undefined in output")
end)

-- ============================================================================
-- PRECEDENCE / ASSOCIATIVITY
-- ============================================================================

it("a ?? b?.c — nullish coalescing with optional chain", function()
  local out = run_js("let a = null; console.log(a ?? b?.c);")
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("a?.b || c — logical OR with optional chain", function()
  local out = run_js("let a = null; console.log(a?.b || 'fallback');")
  assert.are.equal("fallback", out:gsub("%s+", ""))
end)

-- ============================================================================
-- OPTIONAL MEMBER CALL WITH THIS BINDING
-- ============================================================================

it("a?.b() with correct this binding", function()
  local out = run_js([[
    let a = {b: function() { return this.x; }, x: 42};
    console.log(a?.b());
  ]])
  assert.are.equal("42", out:gsub("%s+", ""))
end)

-- ============================================================================
-- DELETE WITH OPTIONAL CHAINING
-- ============================================================================

it("delete a?.b deletes property when base is non-nilish", function()
  local out = run_js([[
    let a = {b: 1};
    let r = delete a?.b;
    console.log(r, a.b === undefined);
  ]])
  assert.are.equal("truetrue", out:gsub("%s+", ""))
end)

it("delete null?.b returns true without error", function()
  local out = run_js([[
    let r = delete null?.b;
    console.log(r);
  ]])
  assert.are.equal("true", out:gsub("%s+", ""))
end)

-- ============================================================================
-- SIDE EFFECTS / EVALUATION ORDER
-- ============================================================================

it("f()?.x calls f() exactly once", function()
  local out = run_js([[
    let count = 0;
    function f() { count++; return {x: 1}; }
    let v = f()?.x;
    console.log(count);
  ]])
  assert.are.equal("1", out:gsub("%s+", ""))
end)

-- ============================================================================
-- COMPLEX CHAINS
-- ============================================================================

it("a?.b?.() — optional member then optional call", function()
  local out = run_js([[
    let a = {b: function() { return 99; }};
    console.log(a?.b?.());
  ]])
  assert.are.equal("99", out:gsub("%s+", ""))
end)

it("a?.b?.() with a=null returns undefined", function()
  local out = run_js([[
    let a = null;
    console.log(a?.b?.());
  ]])
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("a?.(arg1, arg2) — optional call with arguments", function()
  local out = run_js([[
    let f = function(x, y) { return x + y; };
    console.log(f?.(3, 4));
  ]])
  assert.are.equal("7", out:gsub("%s+", ""))
end)

it("a?.(arg1, arg2) with a=null returns undefined", function()
  local out = run_js([[
    let f = null;
    console.log(f?.(3, 4));
  ]])
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("a?.[0]?.b — computed access then optional member chain", function()
  local out = run_js([[
    let a = [{b: 42}];
    console.log(a?.[0]?.b);
  ]])
  assert.are.equal("42", out:gsub("%s+", ""))
end)

it("a?.[0]?.b with a=null returns undefined", function()
  local out = run_js([[
    let a = null;
    console.log(a?.[0]?.b);
  ]])
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)

it("a?.[0]?.b with a[0]=null returns undefined", function()
  local out = run_js([[
    let a = [null];
    console.log(a?.[0]?.b);
  ]])
  assert.are.equal("undefined", out:gsub("%s+", ""))
end)
