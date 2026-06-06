---@diagnostic disable: need-check-nil
local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, run_js = H.transpile_ok, H.run_js

-- ============================================================================
-- Strict mode this — unit tests
-- ============================================================================

it("strict function declaration uses raw _ljs_this", function()
  local code = transpile_ok('"use strict"; function f() { return this; }')
  assert(code:find("local _ljs_arrow_this = _ljs_this\n"), "expected raw _ljs_this in strict mode")
  assert(
    not code:find("_ljs_arrow_this = _ljs_bind_this"),
    "expected no _ljs_bind_this call in strict mode"
  )
end)

it("strict function expression uses raw _ljs_this", function()
  local code = transpile_ok('"use strict"; let f = function() { return this; };')
  assert(code:find("local _ljs_arrow_this = _ljs_this\n"), "expected raw _ljs_this in strict mode")
  assert(
    not code:find("_ljs_arrow_this = _ljs_bind_this"),
    "expected no _ljs_bind_this call in strict mode"
  )
end)

it("strict method shorthand uses raw _ljs_this", function()
  local code = transpile_ok('"use strict"; let o = { m() { return this; } };')
  assert(code:find("local _ljs_arrow_this = _ljs_this\n"), "expected raw _ljs_this in strict mode")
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

-- ============================================================================
-- Strict mode this — integration tests
-- ============================================================================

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

-- ============================================================================
-- Strict mode undeclared assignment — tests
-- ============================================================================

it("strict mode assignment to undeclared throws ReferenceError", function()
  local ok, err = pcall(run_js, '"use strict"; x = 1;')
  assert(not ok, "expected error")
  assert(tostring(err):find("ReferenceError"), "expected ReferenceError, got: " .. tostring(err))
  assert(tostring(err):find("x"), "expected error to mention 'x', got: " .. tostring(err))
end)

it("strict function assignment to undeclared throws ReferenceError", function()
  local ok, err = pcall(
    run_js,
    [[
    function f() {
      "use strict";
      y = 1;
    }
    f();
  ]]
  )
  assert(not ok, "expected error")
  assert(tostring(err):find("ReferenceError"), "expected ReferenceError, got: " .. tostring(err))
end)

it("strict mode nested function assignment to undeclared throws ReferenceError", function()
  local ok, err = pcall(
    run_js,
    [[
    "use strict";
    function f() {
      function g() {
        z = 1;
      }
      g();
    }
    f();
  ]]
  )
  assert(not ok, "expected error")
  assert(tostring(err):find("ReferenceError"), "expected ReferenceError, got: " .. tostring(err))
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

it("strict mode function inside function: var+fn collision is SyntaxError", function()
  local ok, err = pcall(run_js, '"use strict"; function outer() { var y; function y() {} }')
  assert(not ok, "expected SyntaxError for var+fn collision in nested function")
  assert(
    tostring(err):find("already been declared"),
    "expected redeclaration error, got: " .. tostring(err)
  )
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
  local ok, err = pcall(run_js, '"use strict"; for (x in {a: 1}) {}')
  assert(not ok, "expected error")
  assert(tostring(err):find("ReferenceError"), "expected ReferenceError, got: " .. tostring(err))
  assert(tostring(err):find("x"), "expected error to mention 'x', got: " .. tostring(err))
end)

it("strict mode: for-of with undeclared target throws ReferenceError (#744)", function()
  local ok, err = pcall(run_js, '"use strict"; for (x of [1]) {}')
  assert(not ok, "expected error")
  assert(tostring(err):find("ReferenceError"), "expected ReferenceError, got: " .. tostring(err))
  assert(tostring(err):find("x"), "expected error to mention 'x', got: " .. tostring(err))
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
