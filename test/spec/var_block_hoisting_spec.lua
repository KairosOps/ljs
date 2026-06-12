local H = require("test.helpers.transpile")
local run_js = H.run_js
local emit_ok = H.emit_ok

describe("Var Block Hoisting tests", function()
  it("var in block is function-scoped (#705)", function()
    local out = run_js([[
    function f() { { var x = 1; } return x; }
    console.log(f());
  ]])
    assert.are.equal("1\n", out)
  end)

  it("var in nested block is function-scoped (#705)", function()
    local out = run_js([[
    function f() { { { var x = 42; } } return x; }
    console.log(f());
  ]])
    assert.are.equal("42\n", out)
  end)

  it("var in block without initializer is undefined (#705)", function()
    local out = run_js([[
    function f() { { var x; } return x; }
    console.log(f());
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("var in if-block is function-scoped (#705)", function()
    local out = run_js([[
    function f() {
      if (true) { var x = "yes"; }
      return x;
    }
    console.log(f());
  ]])
    assert.are.equal("yes\n", out)
  end)

  it("var in while-loop body is function-scoped (#705)", function()
    local out = run_js([[
    function f() {
      var i = 0;
      while (i < 1) { var x = "loop"; i++; }
      return x;
    }
    console.log(f());
  ]])
    assert.are.equal("loop\n", out)
  end)

  it("var in block at global scope is accessible (#705)", function()
    local out = run_js([[
    { var x = 99; }
    console.log(x);
  ]])
    assert.are.equal("99\n", out)
  end)

  it("var re-declaration in block merges with function-level var (#705)", function()
    local out = run_js([[
    function f() {
      var x = 1;
      { var x = 2; }
      return x;
    }
    console.log(f());
  ]])
    assert.are.equal("2\n", out)
  end)

  it("var in block coexists with let in same block (#705)", function()
    local out = run_js([[
    function f() {
      { var x = 1; let y = 2; }
      return x;
    }
    console.log(f());
  ]])
    assert.are.equal("1\n", out)
  end)

  it("var in for-loop body block is function-scoped (#705)", function()
    local out = run_js([[
    function f() {
      for (var i = 0; i < 1; i++) { var x = i; }
      return x;
    }
    console.log(f());
  ]])
    assert.are.equal("0\n", out)
  end)

  it("var in switch case is function-scoped (#705)", function()
    local out = run_js([[
    function f(val) {
      switch (val) {
        case 1: var x = "one"; break;
        default: var x = "other"; break;
      }
      return x;
    }
    console.log(f(1));
  ]])
    assert.are.equal("one\n", out)
  end)

  it("var in try block is function-scoped (#705)", function()
    local out = run_js([[
    function f() {
      try { var x = "tried"; } catch(e) {}
      return x;
    }
    console.log(f());
  ]])
    assert.are.equal("tried\n", out)
  end)

  it("var in catch block is function-scoped (#705)", function()
    local out = run_js([[
    function f() {
      try { throw "err"; } catch(e) { var x = "caught"; }
      return x;
    }
    console.log(f());
  ]])
    assert.are.equal("caught\n", out)
  end)

  it("for-of var at function top level is function-scoped (#730)", function()
    local out = run_js([[
    function f() { for (var x of [10, 20]) {} return x; }
    console.log(f());
  ]])
    assert.are.equal("20\n", out)
  end)

  it("for-in var at function top level is function-scoped (#730)", function()
    local out = run_js([[
    function f() { for (var x in {a:1}) {} return x; }
    console.log(f());
  ]])
    assert.are.equal("a\n", out)
  end)

  it("for-of var inside block is function-scoped (#730)", function()
    local out = run_js([[
    function f() { { for (var x of [5]) {} } return x; }
    console.log(f());
  ]])
    assert.are.equal("5\n", out)
  end)

  it("for-in var inside block is function-scoped (#730)", function()
    local out = run_js([[
    function f() { { for (var x in {a:0}) {} } return x; }
    console.log(f());
  ]])
    assert.are.equal("a\n", out)
  end)

  it("for-of destructuring var inside block is function-scoped (#730)", function()
    local out = run_js([=[
    function f() { { for (var [a, b] of [[1,2],[3,4]]) {} } return a; }
    console.log(f());
  ]=])
    assert.are.equal("3\n", out)
  end)

  it("var x; without initializer does not reset value (#838)", function()
    local out = run_js([[
    function f() { x = 42; var x; return x; }
    console.log(f());
  ]])
    assert.are.equal("42\n", out)
  end)

  it("var x = 42; var x; preserves value (#838)", function()
    local out = run_js([[
    var x = 42;
    var x;
    console.log(x);
  ]])
    assert.are.equal("42\n", out)
  end)

  it("var x; alone is undefined (#838)", function()
    local out = run_js([[
    function f() { var x; return x; }
    console.log(f());
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("let x; still produces undefined (#838)", function()
    local out = run_js([[
    let x;
    console.log(x);
  ]])
    assert.are.equal("undefined\n", out)
  end)

  it("var re-declaration with init overwrites (#838)", function()
    local out = run_js([[
    var x = 1;
    var x = 2;
    console.log(x);
  ]])
    assert.are.equal("2\n", out)
  end)

  it("var in block without init preserves function-level value (#838)", function()
    local out = run_js([[
    function f() { var x = 1; if (true) { var x; } return x; }
    console.log(f());
  ]])
    assert.are.equal("1\n", out)
  end)
end)
