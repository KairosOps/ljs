local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local run_js = H.run_js
local emit_ok = H.emit_ok

test("var in block is function-scoped (#705)", function()
  local out = run_js([[
    function f() { { var x = 1; } return x; }
    console.log(f());
  ]])
  assert_eq(out, "1\n")
end)

test("var in nested block is function-scoped (#705)", function()
  local out = run_js([[
    function f() { { { var x = 42; } } return x; }
    console.log(f());
  ]])
  assert_eq(out, "42\n")
end)

test("var in block without initializer is undefined (#705)", function()
  local out = run_js([[
    function f() { { var x; } return x; }
    console.log(f());
  ]])
  assert_eq(out, "undefined\n")
end)

test("var in if-block is function-scoped (#705)", function()
  local out = run_js([[
    function f() {
      if (true) { var x = "yes"; }
      return x;
    }
    console.log(f());
  ]])
  assert_eq(out, "yes\n")
end)

test("var in while-loop body is function-scoped (#705)", function()
  local out = run_js([[
    function f() {
      var i = 0;
      while (i < 1) { var x = "loop"; i++; }
      return x;
    }
    console.log(f());
  ]])
  assert_eq(out, "loop\n")
end)

test("var in block at global scope is accessible (#705)", function()
  local out = run_js([[
    { var x = 99; }
    console.log(x);
  ]])
  assert_eq(out, "99\n")
end)

test("var re-declaration in block merges with function-level var (#705)", function()
  local out = run_js([[
    function f() {
      var x = 1;
      { var x = 2; }
      return x;
    }
    console.log(f());
  ]])
  assert_eq(out, "2\n")
end)

test("var in block coexists with let in same block (#705)", function()
  local out = run_js([[
    function f() {
      { var x = 1; let y = 2; }
      return x;
    }
    console.log(f());
  ]])
  assert_eq(out, "1\n")
end)

test("var in for-loop body block is function-scoped (#705)", function()
  local out = run_js([[
    function f() {
      for (var i = 0; i < 1; i++) { var x = i; }
      return x;
    }
    console.log(f());
  ]])
  assert_eq(out, "0\n")
end)

test("var in switch case is function-scoped (#705)", function()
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
  assert_eq(out, "one\n")
end)

test("var in try block is function-scoped (#705)", function()
  local out = run_js([[
    function f() {
      try { var x = "tried"; } catch(e) {}
      return x;
    }
    console.log(f());
  ]])
  assert_eq(out, "tried\n")
end)

test("var in catch block is function-scoped (#705)", function()
  local out = run_js([[
    function f() {
      try { throw "err"; } catch(e) { var x = "caught"; }
      return x;
    }
    console.log(f());
  ]])
  assert_eq(out, "caught\n")
end)

test("for-of var at function top level is function-scoped (#730)", function()
  local out = run_js([[
    function f() { for (var x of [10, 20]) {} return x; }
    console.log(f());
  ]])
  assert_eq(out, "20\n")
end)

test("for-in var at function top level is function-scoped (#730)", function()
  local out = run_js([[
    function f() { for (var x in {a:1}) {} return x; }
    console.log(f());
  ]])
  assert_eq(out, "a\n")
end)

test("for-of var inside block is function-scoped (#730)", function()
  local out = run_js([[
    function f() { { for (var x of [5]) {} } return x; }
    console.log(f());
  ]])
  assert_eq(out, "5\n")
end)

test("for-in var inside block is function-scoped (#730)", function()
  local out = run_js([[
    function f() { { for (var x in {a:0}) {} } return x; }
    console.log(f());
  ]])
  assert_eq(out, "a\n")
end)

test("for-of destructuring var inside block is function-scoped (#730)", function()
  local out = run_js([=[
    function f() { { for (var [a, b] of [[1,2],[3,4]]) {} } return a; }
    console.log(f());
  ]=])
  assert_eq(out, "3\n")
end)
