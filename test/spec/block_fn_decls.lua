local H = require("test.helpers.transpile")
local run_js = H.run_js

describe("Block Fn Decls tests", function()
  it("sloppy: fn decl in if block is accessible outside", function()
    local out = run_js([[
    function outer() {
      if (true) {
        function foo() { return 42; }
      }
      return typeof foo;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("sloppy: fn decl in if(false) block — typeof is undefined outside", function()
    local out = run_js([[
    function outer() {
      if (false) {
        function foo() { return 42; }
      }
      return typeof foo;
    }
    console.log(outer());
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("sloppy: fn decl in for loop body — accessible outside", function()
    local out = run_js([[
    function outer() {
      for (var i = 0; i < 1; i++) {
        function bar() { return "for"; }
      }
      return typeof bar;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("sloppy: fn decl in while loop — accessible outside", function()
    local out = run_js([[
    function outer() {
      var x = 0;
      while (x < 1) {
        function baz() { return "while"; }
        x++;
      }
      return typeof baz;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("sloppy: fn decl in switch case — accessible outside", function()
    local out = run_js([[
    function outer() {
      var x = 1;
      switch(x) {
        case 1: function sw() { return "switch"; } break;
      }
      return typeof sw;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("sloppy: fn decl in try block — accessible outside", function()
    local out = run_js([[
    function outer() {
      try { function tr() { return "try"; } } catch(e) {}
      return typeof tr;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("sloppy: fn decl in catch block — accessible outside", function()
    local out = run_js([[
    function outer() {
      try { throw new Error("x"); } catch(e) { function ch() { return "catch"; } }
      return typeof ch;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("sloppy: fn decl in labeled block — accessible outside", function()
    local out = run_js([[
    function outer() {
      lbl: { function lb() { return "label"; } }
      return typeof lb;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("strict: fn decl in if block — typeof undefined outside", function()
    local out = run_js([[
    function outer() {
      "use strict";
      if (true) {
        function foo() { return 42; }
      }
      return typeof foo;
    }
    console.log(outer());
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("strict: fn decl in if block — accessible inside the block", function()
    local out = run_js([[
    function outer() {
      "use strict";
      var result;
      if (true) {
        function foo() { return 42; }
        result = typeof foo;
      }
      return result;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("sloppy: same fn name in different blocks — last wins", function()
    local out = run_js([[
    function outer() {
      if (true) { function foo() { return 1; } }
      if (true) { function foo() { return 2; } }
      return foo();
    }
    console.log(outer());
  ]])
    assert.are.equal("2\n", out)
  end)

  it("sloppy: var + block fn decl of same name", function()
    local out = run_js([[
    function outer() {
      var foo = "original";
      if (true) { function foo() { return "fn"; } }
      return typeof foo;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("sloppy: fn decl in nested blocks — accessible at function level", function()
    local out = run_js([[
    function outer() {
      if (true) {
        if (true) {
          function nested() { return "deep"; }
        }
      }
      return typeof nested;
    }
    console.log(outer());
  ]])
    assert.are.equal("function\n", out)
  end)
end)
