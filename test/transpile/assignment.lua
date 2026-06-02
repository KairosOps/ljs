local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, run_js, emit_ok = H.transpile_ok, H.run_js, H.emit_ok

-- ============================================================================
-- Unit tests — compound assignment operators in expression context (#559)
-- ============================================================================

-- Test: Simple compound assignment in variable initializer
test("var b = a += 2 transpiles without syntax error", function()
  local code = transpile_ok("let a = 1; let b = a += 2;")
  -- Should not throw parse error; code should exist
  assert(code, "transpile should succeed")
  -- The emitted code should use IIFE pattern (contains return or local temp)
  assert(
    code:find("return") or code:find("local _"),
    "should use IIFE or temp var for compound expr"
  )
end)

test("var b = a += 2 executes correctly", function()
  local output = run_js("let a = 1; let b = a += 2; console.log(a, b);")
  assert_eq(output, "3 3\n")
end)

-- Test: Compound assignment with -= operator
test("var b = a -= 1 executes correctly", function()
  local output = run_js("let a = 5; let b = a -= 1; console.log(a, b);")
  assert_eq(output, "4 4\n")
end)

-- Test: Compound assignment with *= operator
test("var b = a *= 2 executes correctly", function()
  local output = run_js("let a = 3; let b = a *= 2; console.log(a, b);")
  assert_eq(output, "6 6\n")
end)

-- Test: Compound assignment with /= operator
test("var b = a /= 2 executes correctly", function()
  local output = run_js("let a = 10; let b = a /= 2; console.log(a, b);")
  assert_eq(output, "5 5\n")
end)

-- Test: Compound assignment with %= operator
test("var b = a %= 3 executes correctly", function()
  local output = run_js("let a = 10; let b = a %= 3; console.log(a, b);")
  assert_eq(output, "1 1\n")
end)

-- Test: Compound assignment with **= operator
test("var b = a **= 2 executes correctly", function()
  local output = run_js("let a = 3; let b = a **= 2; console.log(a, b);")
  assert_eq(output, "9 9\n")
end)

-- Test: Bitwise compound operators
test("var b = a &= 3 executes correctly", function()
  local output = run_js("let a = 7; let b = a &= 3; console.log(a, b);")
  assert_eq(output, "3 3\n")
end)

test("var b = a |= 4 executes correctly", function()
  local output = run_js("let a = 1; let b = a |= 4; console.log(a, b);")
  assert_eq(output, "5 5\n")
end)

test("var b = a ^= 3 executes correctly", function()
  local output = run_js("let a = 1; let b = a ^= 3; console.log(a, b);")
  assert_eq(output, "2 2\n")
end)

test("var b = a <<= 1 executes correctly", function()
  local output = run_js("let a = 4; let b = a <<= 1; console.log(a, b);")
  assert_eq(output, "8 8\n")
end)

test("var b = a >>= 1 executes correctly", function()
  local output = run_js("let a = 8; let b = a >>= 1; console.log(a, b);")
  assert_eq(output, "4 4\n")
end)

test("var b = a >>>= 1 executes correctly", function()
  local output = run_js("let a = 8; let b = a >>>= 1; console.log(a, b);")
  assert_eq(output, "4 4\n")
end)

-- Test: Compound assignment in function argument
test("compound assignment in function argument", function()
  local output = run_js([[
    let x = 5;
    function test(val) { console.log(val); }
    test(x += 3);
    console.log(x);
  ]])
  assert_eq(output, "8\n8\n")
end)

-- Test: Compound assignment in return statement
test("compound assignment in return statement", function()
  local output = run_js([[
    let a = 10;
    function test() { return a += 5; }
    let result = test();
    console.log(result, a);
  ]])
  assert_eq(output, "15 15\n")
end)

-- Test: Nested compound assignments
test("nested compound assignments", function()
  local output = run_js([[
    let a = 1, b = 2;
    let c = (a += 1) + (b += 2);
    console.log(a, b, c);
  ]])
  assert_eq(output, "2 4 6\n")
end)

-- Test: Member expression with compound assignment
test("member expression compound assignment in initializer", function()
  local output = run_js([[
    let obj = { x: 1 };
    let y = obj.x += 5;
    console.log(y, obj.x);
  ]])
  assert_eq(output, "6 6\n")
end)

-- Test: Compound assignment in ternary expression
test("compound assignment in ternary condition branch", function()
  local output = run_js([[
    let x = 10;
    let y = x > 5 ? x += 1 : x -= 1;
    console.log(x, y);
  ]])
  assert_eq(output, "11 11\n")
end)

test("compound assignment in ternary else branch", function()
  local output = run_js([[
    let x = 3;
    let y = x > 5 ? x += 1 : x -= 1;
    console.log(x, y);
  ]])
  assert_eq(output, "2 2\n")
end)

-- Test: Standalone compound assignment (statement context) - should still work
test("standalone compound assignment as statement", function()
  local output = run_js([[
    let a = 1;
    a += 2;
    console.log(a);
  ]])
  assert_eq(output, "3\n")
end)

-- Test: Multiple compound assignments in expression
test("compound assignment in array literal", function()
  local output = run_js([[
    let a = 1, b = 2;
    let arr = [a += 1, b += 2];
    console.log(a, b, arr[0], arr[1]);
  ]])
  assert_eq(output, "2 4 2 4\n")
end)

-- Test: Compound assignment in object literal
test("compound assignment in object literal", function()
  local output = run_js([[
    let x = 5;
    let obj = { val: x += 2 };
    console.log(x, obj.val);
  ]])
  assert_eq(output, "7 7\n")
end)

-- Test: Chained compound assignments
test("chained compound assignments", function()
  local output = run_js([[
    let a = 1;
    let b = (a += 1);
    let c = (a += 1);
    console.log(a, b, c);
  ]])
  assert_eq(output, "3 2 3\n")
end)

-- Test: Plain assignment in expression context (should already work)
test("plain assignment in expression context", function()
  local output = run_js([[
    let a;
    let b = (a = 5);
    console.log(a, b);
  ]])
  assert_eq(output, "5 5\n")
end)

-- Test: Compound assignment mixed with spread args (#559)
test("compound assignment mixed with spread args", function()
  local output = run_js([[
    let x = 5;
    function sum(a, b, c) { console.log(a + b + c); }
    sum(x += 1, ...[2, 3]);
    console.log(x);
  ]])
  assert_eq(output, "11\n6\n")
end)

test("compound assignment as sole arg with spread in same call", function()
  local output = run_js([[
    let x = 10;
    function test(a, b, c) { console.log(a, b, c); }
    test(x *= 2, ...[7, 8]);
    console.log(x);
  ]])
  assert_eq(output, "20 7 8\n20\n")
end)

-- ============================================================================
-- Unit tests — plain assignment in binary expression context (#570)
-- ============================================================================

test("plain assignment inside addition expression", function()
  local output = run_js([[
    var x;
    var y = (x = 5) + 1;
    console.log(x, y);
  ]])
  assert_eq(output, "5 6\n")
end)

test("plain assignment inside division in if-condition", function()
  local output = run_js([[
    var x = 0;
    if ((x = 1) / x !== 1) {
      console.log("fail");
    } else {
      console.log("pass");
    }
  ]])
  assert_eq(output, "pass\n")
end)

test("plain assignment in binary + comparison", function()
  local output = run_js([[
    var x;
    if ((x = 1) + x === 2) {
      console.log("yes");
    }
  ]])
  assert_eq(output, "yes\n")
end)

-- ============================================================================
-- Unit tests — compound assignment member expression LHS in statement context (#571)
-- ============================================================================

test("compound assignment on member expr caches LHS (side-effect count)", function()
  local output = run_js([[
    var calls = 0;
    var obj = {};
    Object.defineProperty(obj, 'x', {
      get: function() { calls++; return 1; },
      set: function(v) { calls++; }
    });
    obj.x += 5;
    console.log(calls);
  ]])
  assert_eq(output, "2\n")
end)

test("compound assignment on computed member caches index (i++ evaluated once)", function()
  local output = run_js([[
    var arr = [{x: 1}, {x: 2}];
    var i = 0;
    arr[i++].x += 10;
    console.log(i, arr[0].x, arr[1].x);
  ]])
  assert_eq(output, "1 11 2\n")
end)

test("compound assignment on nested member expression", function()
  local output = run_js([[
    var a = {b: {c: 1}};
    a.b.c += 5;
    console.log(a.b.c);
  ]])
  assert_eq(output, "6\n")
end)

test("compound assignment *= on member expression statement", function()
  local output = run_js([[
    var obj = {x: 3};
    obj.x *= 4;
    console.log(obj.x);
  ]])
  assert_eq(output, "12\n")
end)

test("%= on member expression caches LHS", function()
  local output = run_js([[
    var arr = [{x: 10}, {x: 20}];
    var i = 0;
    arr[i++].x %= 3;
    console.log(i, arr[0].x, arr[1].x);
  ]])
  assert_eq(output, "1 1 20\n")
end)

test("compound assignment on null base throws before evaluating RHS", function()
  local output = run_js([[
    var base = null;
    var prop = function() { throw new Error("key"); };
    var expr = function() { throw new Error("right"); };
    try { base[prop()] *= expr(); } catch(e) { console.log(e.message); }
  ]])
  assert_eq(output, "key\n")
end)

test("compound assignment member LHS evaluates key expression once", function()
  local output = run_js([[
    var keyCalls = 0;
    var obj = {x: 5};
    function getKey() { keyCalls++; return "x"; }
    obj[getKey()] += 10;
    console.log(keyCalls, obj.x);
  ]])
  assert_eq(output, "1 15\n")
end)
