local H = require("test.helpers.transpile")
local transpile_ok, run_js, emit_ok = H.transpile_ok, H.run_js, H.emit_ok

describe("Unit tests — compound assignment operators in expression context (#559)", function()
  -- Test: Simple compound assignment in variable initializer
  it("var b = a += 2 transpiles without syntax error", function()
    local code = transpile_ok("let a = 1; let b = a += 2;")
    -- Should not throw parse error; code should exist
    assert(code, "transpile should succeed")
    -- The emitted code should use IIFE pattern (contains return or local temp)
    assert(
      code:find("return") or code:find("local _"),
      "should use IIFE or temp var for compound expr"
    )
  end)

  it("var b = a += 2 executes correctly", function()
    local output = run_js("let a = 1; let b = a += 2; console.log(a, b);")
    assert.are.equal("3 3\n", output)
  end)

  -- Test: Compound assignment with -= operator
  it("var b = a -= 1 executes correctly", function()
    local output = run_js("let a = 5; let b = a -= 1; console.log(a, b);")
    assert.are.equal("4 4\n", output)
  end)

  -- Test: Compound assignment with *= operator
  it("var b = a *= 2 executes correctly", function()
    local output = run_js("let a = 3; let b = a *= 2; console.log(a, b);")
    assert.are.equal("6 6\n", output)
  end)

  -- Test: Compound assignment with /= operator
  it("var b = a /= 2 executes correctly", function()
    local output = run_js("let a = 10; let b = a /= 2; console.log(a, b);")
    assert.are.equal("5 5\n", output)
  end)

  -- Test: Compound assignment with %= operator
  it("var b = a %= 3 executes correctly", function()
    local output = run_js("let a = 10; let b = a %= 3; console.log(a, b);")
    assert.are.equal("1 1\n", output)
  end)

  -- Test: Compound assignment with **= operator
  it("var b = a **= 2 executes correctly", function()
    local output = run_js("let a = 3; let b = a **= 2; console.log(a, b);")
    assert.are.equal("9 9\n", output)
  end)

  -- Test: Bitwise compound operators
  it("var b = a &= 3 executes correctly", function()
    local output = run_js("let a = 7; let b = a &= 3; console.log(a, b);")
    assert.are.equal("3 3\n", output)
  end)

  it("var b = a |= 4 executes correctly", function()
    local output = run_js("let a = 1; let b = a |= 4; console.log(a, b);")
    assert.are.equal("5 5\n", output)
  end)

  it("var b = a ^= 3 executes correctly", function()
    local output = run_js("let a = 1; let b = a ^= 3; console.log(a, b);")
    assert.are.equal("2 2\n", output)
  end)

  it("var b = a <<= 1 executes correctly", function()
    local output = run_js("let a = 4; let b = a <<= 1; console.log(a, b);")
    assert.are.equal("8 8\n", output)
  end)

  it("var b = a >>= 1 executes correctly", function()
    local output = run_js("let a = 8; let b = a >>= 1; console.log(a, b);")
    assert.are.equal("4 4\n", output)
  end)

  it("var b = a >>>= 1 executes correctly", function()
    local output = run_js("let a = 8; let b = a >>>= 1; console.log(a, b);")
    assert.are.equal("4 4\n", output)
  end)

  -- Test: Compound assignment in function argument
  it("compound assignment in function argument", function()
    local output = run_js([[
    let x = 5;
    function test(val) { console.log(val); }
    test(x += 3);
    console.log(x);
  ]])
    assert.are.equal("8\n8\n", output)
  end)

  -- Test: Compound assignment in return statement
  it("compound assignment in return statement", function()
    local output = run_js([[
    let a = 10;
    function test() { return a += 5; }
    let result = test();
    console.log(result, a);
  ]])
    assert.are.equal("15 15\n", output)
  end)

  -- Test: Nested compound assignments
  it("nested compound assignments", function()
    local output = run_js([[
    let a = 1, b = 2;
    let c = (a += 1) + (b += 2);
    console.log(a, b, c);
  ]])
    assert.are.equal("2 4 6\n", output)
  end)

  -- Test: Member expression with compound assignment
  it("member expression compound assignment in initializer", function()
    local output = run_js([[
    let obj = { x: 1 };
    let y = obj.x += 5;
    console.log(y, obj.x);
  ]])
    assert.are.equal("6 6\n", output)
  end)

  -- Test: Compound assignment in ternary expression
  it("compound assignment in ternary condition branch", function()
    local output = run_js([[
    let x = 10;
    let y = x > 5 ? x += 1 : x -= 1;
    console.log(x, y);
  ]])
    assert.are.equal("11 11\n", output)
  end)

  it("compound assignment in ternary else branch", function()
    local output = run_js([[
    let x = 3;
    let y = x > 5 ? x += 1 : x -= 1;
    console.log(x, y);
  ]])
    assert.are.equal("2 2\n", output)
  end)

  -- Test: Standalone compound assignment (statement context) - should still work
  it("standalone compound assignment as statement", function()
    local output = run_js([[
    let a = 1;
    a += 2;
    console.log(a);
  ]])
    assert.are.equal("3\n", output)
  end)

  -- Test: Multiple compound assignments in expression
  it("compound assignment in array literal", function()
    local output = run_js([[
    let a = 1, b = 2;
    let arr = [a += 1, b += 2];
    console.log(a, b, arr[0], arr[1]);
  ]])
    assert.are.equal("2 4 2 4\n", output)
  end)

  -- Test: Compound assignment in object literal
  it("compound assignment in object literal", function()
    local output = run_js([[
    let x = 5;
    let obj = { val: x += 2 };
    console.log(x, obj.val);
  ]])
    assert.are.equal("7 7\n", output)
  end)

  -- Test: Chained compound assignments
  it("chained compound assignments", function()
    local output = run_js([[
    let a = 1;
    let b = (a += 1);
    let c = (a += 1);
    console.log(a, b, c);
  ]])
    assert.are.equal("3 2 3\n", output)
  end)

  -- Test: Plain assignment in expression context (should already work)
  it("plain assignment in expression context", function()
    local output = run_js([[
    let a;
    let b = (a = 5);
    console.log(a, b);
  ]])
    assert.are.equal("5 5\n", output)
  end)

  -- Test: Compound assignment mixed with spread args (#559)
  it("compound assignment mixed with spread args", function()
    local output = run_js([[
    let x = 5;
    function sum(a, b, c) { console.log(a + b + c); }
    sum(x += 1, ...[2, 3]);
    console.log(x);
  ]])
    assert.are.equal("11\n6\n", output)
  end)

  it("compound assignment as sole arg with spread in same call", function()
    local output = run_js([[
    let x = 10;
    function test(a, b, c) { console.log(a, b, c); }
    test(x *= 2, ...[7, 8]);
    console.log(x);
  ]])
    assert.are.equal("20 7 8\n20\n", output)
  end)
end)

describe("Unit tests — plain assignment in binary expression context (#570)", function()
  it("plain assignment inside addition expression", function()
    local output = run_js([[
    var x;
    var y = (x = 5) + 1;
    console.log(x, y);
  ]])
    assert.are.equal("5 6\n", output)
  end)

  it("plain assignment inside division in if-condition", function()
    local output = run_js([[
    var x = 0;
    if ((x = 1) / x !== 1) {
      console.log("fail");
    } else {
      console.log("pass");
    }
  ]])
    assert.are.equal("pass\n", output)
  end)

  it("plain assignment in binary + comparison", function()
    local output = run_js([[
    var x;
    if ((x = 1) + x === 2) {
      console.log("yes");
    }
  ]])
    assert.are.equal("yes\n", output)
  end)
end)

describe(
  "Unit tests — compound assignment member expression LHS in statement context (#571)",
  function()
    it("compound assignment on member expr caches LHS (side-effect count)", function()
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
      assert.are.equal("2\n", output)
    end)

    it("compound assignment on computed member caches index (i++ evaluated once)", function()
      local output = run_js([[
    var arr = [{x: 1}, {x: 2}];
    var i = 0;
    arr[i++].x += 10;
    console.log(i, arr[0].x, arr[1].x);
  ]])
      assert.are.equal("1 11 2\n", output)
    end)

    it("compound assignment on nested member expression", function()
      local output = run_js([[
    var a = {b: {c: 1}};
    a.b.c += 5;
    console.log(a.b.c);
  ]])
      assert.are.equal("6\n", output)
    end)

    it("compound assignment *= on member expression statement", function()
      local output = run_js([[
    var obj = {x: 3};
    obj.x *= 4;
    console.log(obj.x);
  ]])
      assert.are.equal("12\n", output)
    end)

    it("%= on member expression caches LHS", function()
      local output = run_js([[
    var arr = [{x: 10}, {x: 20}];
    var i = 0;
    arr[i++].x %= 3;
    console.log(i, arr[0].x, arr[1].x);
  ]])
      assert.are.equal("1 1 20\n", output)
    end)

    it("compound assignment on null base throws before evaluating RHS", function()
      local output = run_js([[
    var base = null;
    var prop = function() { throw new Error("key"); };
    var expr = function() { throw new Error("right"); };
    try { base[prop()] *= expr(); } catch(e) { console.log(e.message); }
  ]])
      assert.are.equal("key\n", output)
    end)

    it("compound assignment member LHS evaluates key expression once", function()
      local output = run_js([[
    var keyCalls = 0;
    var obj = {x: 5};
    function getKey() { keyCalls++; return "x"; }
    obj[getKey()] += 10;
    console.log(keyCalls, obj.x);
  ]])
      assert.are.equal("1 15\n", output)
    end)
  end
)

describe("Simple assignment evaluates RHS before ToObject (#923)", function()
  it("dot member: base.prop = count += 1 evaluates count+=1 before TypeError", function()
    local output = run_js([[
      let count = 0;
      let base = null;
      try { base.prop = count += 1; } catch(e) {}
      console.log(count);
    ]])
    assert.are.equal("1\n", output)
  end)

  it("computed member: base[key] = count += 1 evaluates count+=1 before TypeError", function()
    local output = run_js([[
      let count = 0;
      let base = null;
      try { base["prop"] = count += 1; } catch(e) {}
      console.log(count);
    ]])
    assert.are.equal("1\n", output)
  end)

  it("undefined base: undefined.prop = count += 1 evaluates RHS before TypeError", function()
    local output = run_js([[
      let count = 0;
      let base = undefined;
      try { base.prop = count += 1; } catch(e) {}
      console.log(count);
    ]])
    assert.are.equal("1\n", output)
  end)

  it(
    "computed non-literal key: base[getKey()] = count += 1 evaluates RHS before TypeError",
    function()
      local output = run_js([[
      let count = 0;
      let base = null;
      function getKey() { return "prop"; }
      try { base[getKey()] = count += 1; } catch(e) {}
      console.log(count);
    ]])
      assert.are.equal("1\n", output)
    end
  )

  it(
    "= chain with null base: a.x = b.y = 5 where b is null evaluates RHS before TypeError",
    function()
      local output = run_js([[
      let a = {};
      let b = null;
      let val = 0;
      try { a.x = b.y = (val = 42); } catch(e) {}
      console.log(val);
    ]])
      assert.are.equal("42\n", output)
    end
  )
end)

describe("ToPropertyKey deferred until after RHS for simple = assignment (#897)", function()
  it("null[key] = expr() where key.toString throws, expr throws → rhs error wins", function()
    local output = run_js([[
      var key = {toString(){ throw new Error("key-err"); }};
      try { null[key] = (function(){ throw new Error("rhs-err"); })(); } catch(e) { console.log(e.message); }
    ]])
    assert.are.equal("rhs-err\n", output)
  end)

  it("obj[key] = expr() where key.toString throws, expr throws → rhs error wins", function()
    local output = run_js([[
      var obj = {};
      var key = {toString(){ throw new Error("key-err"); }};
      try { obj[key] = (function(){ throw new Error("rhs-err"); })(); } catch(e) { console.log(e.message); }
    ]])
    assert.are.equal("rhs-err\n", output)
  end)
end)

describe("ToPropertyKey deferred until after ToObject for compound assignment (#897)", function()
  it(
    "null[key] *= 1 where key.toString throws → TypeError from ToObject, not toString error",
    function()
      local output = run_js([[
      var key = {toString(){ throw new Error("key-err"); }};
      try { null[key] *= 1; } catch(e) { console.log(e.message); }
    ]])
      assert.are.equal("Cannot convert undefined or null to object\n", output)
    end
  )

  it("undefined[key] *= 1 where key.toString throws → TypeError from ToObject", function()
    local output = run_js([[
      var key = {toString(){ throw new Error("key-err"); }};
      try { undefined[key] *= 1; } catch(e) { console.log(e.message); }
    ]])
    assert.are.equal("Cannot convert undefined or null to object\n", output)
  end)
end)
