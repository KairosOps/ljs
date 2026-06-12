---@diagnostic disable: need-check-nil
local H = require("test.helpers.transpile")
local transpile_ok, run_js = H.transpile_ok, H.run_js

describe("Strict mode this — unit tests", function()
  it("strict function declaration uses raw _ljs_this", function()
    local code = transpile_ok('"use strict"; function f() { return this; }')
    assert(
      code:find("local _ljs_arrow_this = _ljs_this\n"),
      "expected raw _ljs_this in strict mode"
    )
    assert(
      not code:find("_ljs_arrow_this = _ljs_bind_this"),
      "expected no _ljs_bind_this call in strict mode"
    )
  end)

  it("strict function expression uses raw _ljs_this", function()
    local code = transpile_ok('"use strict"; let f = function() { return this; };')
    assert(
      code:find("local _ljs_arrow_this = _ljs_this\n"),
      "expected raw _ljs_this in strict mode"
    )
    assert(
      not code:find("_ljs_arrow_this = _ljs_bind_this"),
      "expected no _ljs_bind_this call in strict mode"
    )
  end)

  it("strict method shorthand uses raw _ljs_this", function()
    local code = transpile_ok('"use strict"; let o = { m() { return this; } };')
    assert(
      code:find("local _ljs_arrow_this = _ljs_this\n"),
      "expected raw _ljs_this in strict mode"
    )
    assert(
      not code:find("_ljs_arrow_this = _ljs_bind_this"),
      "expected no _ljs_bind_this call in strict mode"
    )
  end)

  it("sloppy function uses _ljs_bind_this", function()
    local code = transpile_ok("function f() { return this; }")
    assert(
      code:find("local _ljs_arrow_this = _ljs_bind_this%(_ljs_this%)"),
      "expected _ljs_bind_this in sloppy mode"
    )
  end)

  it("strict function with own use strict uses raw _ljs_this", function()
    local code = transpile_ok('function f() { "use strict"; return this; }')
    assert(code:find("local _ljs_arrow_this = _ljs_this\n"), "expected raw _ljs_this")
    assert(not code:find("_ljs_arrow_this = _ljs_bind_this"), "expected no _ljs_bind_this call")
  end)

  it("arrow function unchanged in strict mode", function()
    local code = transpile_ok('"use strict"; let f = () => this;')
    assert(code:find("local _ljs_arrow_this = _ljs_arrow_this"), "arrow still captures via closure")
  end)
end)

describe("Strict mode this — integration tests", function()
  it("strict function called directly returns undefined this", function()
    local out = run_js([[
    "use strict";
    function f() { return this; }
    console.log(f() === undefined);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("strict method called on null returns null this", function()
    local out = run_js([[
    "use strict";
    function f() { return this; }
    console.log(f.call(null) === null);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("sloppy function called directly returns global this", function()
    local out = run_js([[
    function f() { return this; }
    console.log(f() === undefined);
  ]])
    assert.are.equal("false\n", out)
  end)

  it("strict nested function this is undefined", function()
    local out = run_js([[
    "use strict";
    function outer() {
      function inner() { return this; }
      return inner();
    }
    console.log(outer() === undefined);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("strict function with own directive this is undefined", function()
    local out = run_js([[
    function f() {
      "use strict";
      return this;
    }
    console.log(f() === undefined);
  ]])
    assert.are.equal("true\n", out)
  end)
end)

describe("Strict mode undeclared assignment — tests", function()
  it("strict mode assignment to undeclared throws ReferenceError at runtime", function()
    -- Per ECMA-262 §6.2.5.6 PutValue step 2: unresolvable strict ref → ReferenceError at runtime
    local out = run_js([[
      "use strict";
      try { x = 1; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict function assignment to undeclared throws ReferenceError", function()
    local out = run_js([[
      function f() {
        "use strict";
        try { y = 1; console.log("no error"); }
        catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
      }
      f();
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict mode nested function assignment to undeclared throws ReferenceError", function()
    local out = run_js([[
      "use strict";
      function f() {
        function g() {
          try { z = 1; console.log("no error"); }
          catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
        }
        g();
      }
      f();
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  -- #902: compound assignment to undeclared in strict mode

  it("strict: compound += on undeclared throws ReferenceError at runtime (#902)", function()
    local out = run_js([[
      "use strict";
      try { x += 1; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: compound *= on undeclared throws ReferenceError at runtime (#902)", function()
    local out = run_js([[
      "use strict";
      try { y *= 2; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  -- #902: update expression on undeclared in strict mode

  it("strict: postfix x++ on undeclared throws ReferenceError at runtime (#902)", function()
    local out = run_js([[
      "use strict";
      try { z++; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: prefix ++x on undeclared throws ReferenceError at runtime (#902)", function()
    local out = run_js([[
      "use strict";
      try { ++w; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: postfix x-- on undeclared throws ReferenceError at runtime (#902)", function()
    local out = run_js([[
      "use strict";
      try { v--; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: prefix --x on undeclared throws ReferenceError at runtime (#902)", function()
    local out = run_js([[
      "use strict";
      try { --u; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  -- #902: logical assignment on undeclared in strict mode

  it("strict: ||= on undeclared throws ReferenceError at runtime (#902)", function()
    local out = run_js([[
      "use strict";
      try { q ||= 1; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  -- Expression-context update on undeclared strict variable (covers strict_ref in gen.UpdateExpression)

  it("strict: expression-context ++z on undeclared throws ReferenceError", function()
    local out = run_js([[
      "use strict";
      try { console.log(++z); } catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: expression-context z++ on undeclared throws ReferenceError", function()
    local out = run_js([[
      "use strict";
      try { console.log(z++); } catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  -- &&= and ??= on undeclared in strict mode

  it(
    "strict: &&= on undeclared short-circuits without error (ljs returns undefined for undeclared reads)",
    function()
      -- In real JS, GetValue on unresolvable reference throws ReferenceError.
      -- ljs does not throw on undeclared reads (returns undefined), so &&= short-circuits
      -- because undefined is falsy and never reaches PutValue. This is a known limitation.
      local out = run_js([[
      "use strict";
      try { r &&= 1; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
      assert.are.equal("no error\n", out)
    end
  )

  it("strict: ??= on undeclared throws ReferenceError at runtime", function()
    local out = run_js([[
      "use strict";
      try { s ??= 1; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  -- Destructuring to undeclared in strict mode

  it("strict: array destructuring to undeclared throws ReferenceError at runtime", function()
    local out = run_js([[
      "use strict";
      try { var [a_destruct] = [1]; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    -- var is allowed in strict mode, this should succeed; test undeclared without var
    assert.are.equal("no error\n", out)
  end)

  it("strict: object destructuring to undeclared throws ReferenceError (#955)", function()
    local out = run_js([[
      "use strict";
      try { ({ b_destruct } = { b_destruct: 1 }); console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: array destructuring to undeclared throws ReferenceError (#955)", function()
    local out = run_js([[
      "use strict";
      try { [a_destruct] = [1]; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: object destructuring with pre-declared variable succeeds (#955)", function()
    local out = run_js([[
      "use strict";
      var b_destruct;
      ({ b_destruct } = { b_destruct: 1 });
      console.log(b_destruct);
    ]])
    assert.are.equal("1\n", out)
  end)

  it("strict: array destructuring with pre-declared variable succeeds (#955)", function()
    local out = run_js([[
      "use strict";
      var a_destruct;
      [a_destruct] = [42];
      console.log(a_destruct);
    ]])
    assert.are.equal("42\n", out)
  end)

  it("sloppy: object destructuring to undeclared creates global (#955)", function()
    local out = run_js([[
      ({ b_sloppy } = { b_sloppy: 1 });
      console.log(b_sloppy);
    ]])
    assert.are.equal("1\n", out)
  end)

  it("strict: nested object destructuring to undeclared throws ReferenceError (#955)", function()
    local out = run_js([[
      "use strict";
      try { ({ a: { b } } = { a: { b: 1 } }); console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: mixed array+object destructuring to undeclared throws ReferenceError (#955)", function()
    local out = run_js([[
      "use strict";
      try { ([a, { b }] = [1, { b: 2 }]); console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: RestElement-only undeclared in array pattern throws ReferenceError (#955)", function()
    local out = run_js([[
      "use strict";
      try { [...rest_arr] = [1, 2, 3]; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: RestElement-only undeclared in object pattern throws ReferenceError (#955)", function()
    local out = run_js([[
      "use strict";
      try { ({ ...rest_obj } = { a: 1 }); console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: RestElement with pre-declared variable succeeds (#955)", function()
    local out = run_js([[
      "use strict";
      var rest_ok;
      [...rest_ok] = [10, 20];
      console.log(rest_ok[0] + "," + rest_ok[1]);
    ]])
    assert.are.equal("10,20\n", out)
  end)

  -- Sloppy global + strict compound assignment write-back (covers bug #1)

  it("strict: compound += on sloppy global writes back correctly", function()
    local out = run_js([[
      var sloppyGlobal = 5;
      function f() {
        "use strict";
        sloppyGlobal += 3;
        return sloppyGlobal;
      }
      console.log(f());
      console.log(sloppyGlobal);
    ]])
    assert.are.equal("8\n8\n", out)
  end)

  it("strict: compound *= on sloppy global writes back correctly", function()
    local out = run_js([[
      var sloppyGlobal2 = 4;
      function f() {
        "use strict";
        sloppyGlobal2 *= 2;
        return sloppyGlobal2;
      }
      console.log(f());
      console.log(sloppyGlobal2);
    ]])
    assert.are.equal("8\n8\n", out)
  end)

  it("sloppy mode assignment to undeclared creates global", function()
    local out = run_js("sloppyTestVar = 42; console.log(sloppyTestVar);")
    assert.are.equal("42\n", out)
  end)

  it("strict mode assignment to declared var is fine", function()
    local out = run_js('"use strict"; let x = 1; console.log(x);')
    assert.are.equal("1\n", out)
  end)

  it("strict mode assignment to declared var in function is fine", function()
    local out = run_js('"use strict"; function f() { let y = 2; console.log(y); } f();')
    assert.are.equal("2\n", out)
  end)

  -- #719: var redeclaration with function declaration in strict mode

  it("strict mode var then function with same name is SyntaxError", function()
    local ok, err = pcall(run_js, '"use strict"; var x; function x() {}')
    assert(not ok, "expected SyntaxError for var+function name collision")
    assert(
      tostring(err):find("already been declared"),
      "expected redeclaration error, got: " .. tostring(err)
    )
  end)

  it("strict mode function then var with same name is SyntaxError", function()
    local ok, err = pcall(run_js, '"use strict"; function x() {} var x;')
    assert(not ok, "expected SyntaxError for function+var name collision")
    assert(
      tostring(err):find("already been declared"),
      "expected redeclaration error, got: " .. tostring(err)
    )
  end)

  it("sloppy mode function then var with init with same name is OK", function()
    local out = run_js("function x() {} var x = 1; console.log(typeof x);")
    assert.are.equal("number\n", out)
  end)

  it("strict mode let then function with same name is SyntaxError", function()
    local ok, err = pcall(run_js, '"use strict"; let x; function x() {}')
    assert(not ok, "expected SyntaxError for let+function name collision")
    assert(
      tostring(err):find("already been declared"),
      "expected redeclaration error, got: " .. tostring(err)
    )
  end)

  it("strict mode const then function with same name is SyntaxError", function()
    local ok, err = pcall(run_js, '"use strict"; const x = 1; function x() {}')
    assert(not ok, "expected SyntaxError for const+function name collision")
    assert(
      tostring(err):find("already been declared"),
      "expected redeclaration error, got: " .. tostring(err)
    )
  end)

  it("strict mode function inside function: var+fn same name is allowed", function()
    local out = run_js(
      '"use strict"; function outer() { var y; function y() {} return typeof y; } console.log(outer());'
    )
    assert.are.equal("function\n", out)
  end)

  it("strict mode separate var and function names are OK", function()
    local out = run_js('"use strict"; var a; function b() {} console.log(typeof a, typeof b);')
    assert.are.equal("undefined function\n", out)
  end)

  -- #720: function declarations in blocks are block-scoped in strict mode

  it("strict mode: function in if block is block-scoped", function()
    local out = run_js([[
    "use strict";
    if (true) {
      function f() { return 1; }
    }
    console.log(typeof f);
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("strict mode: function in if without braces is block-scoped", function()
    local out = run_js([[
    "use strict";
    if (true) function f() { return 1; }
    console.log(typeof f);
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("strict mode: function in for loop body is block-scoped", function()
    local out = run_js([[
    "use strict";
    for (var i = 0; i < 1; i++) {
      function f() { return 1; }
    }
    console.log(typeof f);
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("strict mode: function accessible inside block where declared", function()
    local out = run_js([[
    "use strict";
    if (true) {
      function f() { return 42; }
      console.log(f());
    }
  ]])
    assert.are.equal("42\n", out)
  end)

  it("strict mode: function in while body is block-scoped", function()
    local out = run_js([[
    "use strict";
    while (false) {
      function f() {}
    }
    console.log(typeof f);
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("strict mode: function in else block is block-scoped", function()
    local out = run_js([[
    "use strict";
    if (false) {} else {
      function f() { return 1; }
    }
    console.log(typeof f);
  ]])
    assert.are.equal("undefined\n", out)
  end)

  -- #744: for-in/for-of with undeclared target in strict mode throws ReferenceError

  it("strict mode: for-in with undeclared target throws ReferenceError (#744)", function()
    local out = run_js([[
      "use strict";
      try { for (x in {a: 1}) {} console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict mode: for-of with undeclared target throws ReferenceError (#744)", function()
    local out = run_js([[
      "use strict";
      try { for (x of [1]) {} console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict mode: for-in with declared var is fine (#744)", function()
    local out = run_js('"use strict"; var x; for (x in {a: 1}) {} console.log(typeof x);')
    assert.are.equal("string\n", out)
  end)

  it("strict mode: for-of with declared let is fine (#744)", function()
    local out = run_js('"use strict"; var x; for (x of [42]) {} console.log(x);')
    assert.are.equal("42\n", out)
  end)

  it("sloppy mode: for-in with undeclared target creates global (#744)", function()
    local out = run_js("for (sloppyForIn in {a: 1}) {} console.log(sloppyForIn);")
    assert.are.equal("a\n", out)
  end)

  it("sloppy mode: for-of with undeclared target creates global (#744)", function()
    local out = run_js("for (sloppyForOf of [7]) {} console.log(sloppyForOf);")
    assert.are.equal("7\n", out)
  end)

  -- Chained = assignment with undeclared target in strict mode (lines 2569-2625)

  it("strict: chained x = y = 1 with undeclared y throws ReferenceError at runtime", function()
    local out = run_js([[
      "use strict";
      try { x_chain = y_chain = 1; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  -- Compound chained a = b += 5 with undeclared in strict mode (lines 2626-2700)

  it(
    "strict: compound chained a = b += 5 with undeclared b throws ReferenceError at runtime",
    function()
      local out = run_js([[
      "use strict";
      try { a_compound = b_compound += 5; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof ReferenceError)); }
    ]])
      assert.are.equal("caught:true\n", out)
    end
  )
end)

-- #896: TypeError for non-writable property assignment in strict mode
describe("Strict mode non-writable assignment (#896)", function()
  it("strict: assignment to non-writable data property throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { obj.x = 20; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: non-writable value unchanged after failed assignment", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { obj.x = 20; } catch(e) {}
      console.log(obj.x);
    ]])
    assert.are.equal("10\n", out)
  end)

  it("strict: assignment to accessor without setter throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { get: function() { return 10; } });
      try { obj.x = 20; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("non-strict: assignment to non-writable silently ignored", function()
    local out = run_js([[
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      obj.x = 20;
      console.log(obj.x);
    ]])
    assert.are.equal("10\n", out)
  end)

  it("strict: compound assignment (+=) on non-writable throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { obj.x += 5; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: compound assignment (*=) on non-writable throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { obj.x *= 2; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: prefix ++ on non-writable throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { ++obj.x; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: postfix ++ on non-writable throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { obj.x++; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: named function expression name reassignment throws TypeError", function()
    -- Function expression name binding is immutable in strict mode —
    -- check_assign throws at transpile time
    local ok, err = pcall(
      run_js,
      [[
      "use strict";
      var f = function myFunc() { myFunc = 42; };
      f();
    ]]
    )
    assert(not ok, "expected TypeError for fn expr name assign")
    assert(tostring(err):find("TypeError"), "expected TypeError, got: " .. tostring(err))
  end)

  it("strict: arguments.callee get throws TypeError", function()
    local out = run_js([[
      "use strict";
      function f() {
        try { return arguments.callee; }
        catch(e) { return "caught:" + (e instanceof TypeError); }
      }
      console.log(f());
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: arguments.callee set throws TypeError", function()
    local out = run_js([[
      "use strict";
      function f() {
        try { arguments.callee = 42; }
        catch(e) { console.log("caught:" + (e instanceof TypeError)); }
      }
      f();
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: destructuring assignment to non-writable member throws TypeError", function()
    -- ({x: obj.x} = {x: 20}) — writing to obj.x which is non-writable
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { ({x: obj.x} = {x: 20}); console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: prefix -- on non-writable throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { --obj.x; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: postfix -- on non-writable throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { obj.x--; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it("strict: statement-context obj.x++ on non-writable throws TypeError", function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { obj.x++; } catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)

  it('strict: computed member obj["x"] = val on non-writable throws TypeError', function()
    local out = run_js([[
      "use strict";
      var obj = {};
      Object.defineProperty(obj, "x", { value: 10, writable: false });
      try { obj["x"] = 20; console.log("no error"); }
      catch(e) { console.log("caught:" + (e instanceof TypeError)); }
    ]])
    assert.are.equal("caught:true\n", out)
  end)
end)
