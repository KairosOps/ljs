local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, run_js, emit_ok = H.transpile_ok, H.run_js, H.emit_ok

-- ============================================================================
-- Unit tests — compound assignment operators in expression context
-- ============================================================================

test("simple compound += in expression context transpiles to IIFE", function()
  local code = transpile_ok("var a = 1; var b = a += 2;")
  assert(code:find("local function"), "expected IIFE wrapper")
  assert(code:find("return"), "expected return statement")
end)

test("compound += in expression context evaluates correctly", function()
  local result = run_js([[
    var a = 1;
    var b = a += 2;
    console.log(a, b);
  ]])
  assert_eq(result, "3 3\n")
end)

test("compound -= in expression context", function()
  local result = run_js([[
    var x = 10;
    var y = x -= 3;
    console.log(x, y);
  ]])
  assert_eq(result, "7 7\n")
end)

test("compound *= in expression context", function()
  local result = run_js([[
    var x = 5;
    var y = x *= 2;
    console.log(x, y);
  ]])
  assert_eq(result, "10 10\n")
end)

test("compound /= in expression context", function()
  local result = run_js([[
    var x = 20;
    var y = x /= 4;
    console.log(x, y);
  ]])
  assert_eq(result, "5 5\n")
end)

test("compound %= in expression context", function()
  local result = run_js([[
    var x = 17;
    var y = x %= 5;
    console.log(x, y);
  ]])
  assert_eq(result, "2 2\n")
end)

test("compound **= in expression context", function()
  local result = run_js([[
    var x = 2;
    var y = x **= 3;
    console.log(x, y);
  ]])
  assert_eq(result, "8 8\n")
end)

test("compound &= in expression context", function()
  local result = run_js([[
    var x = 5;
    var y = x &= 3;
    console.log(x, y);
  ]])
  assert_eq(result, "1 1\n")
end)

test("compound |= in expression context", function()
  local result = run_js([[
    var x = 5;
    var y = x |= 3;
    console.log(x, y);
  ]])
  assert_eq(result, "7 7\n")
end)

test("compound ^= in expression context", function()
  local result = run_js([[
    var x = 5;
    var y = x ^= 3;
    console.log(x, y);
  ]])
  assert_eq(result, "6 6\n")
end)

test("compound <<= in expression context", function()
  local result = run_js([[
    var x = 5;
    var y = x <<= 2;
    console.log(x, y);
  ]])
  assert_eq(result, "20 20\n")
end)

test("compound >>= in expression context", function()
  local result = run_js([[
    var x = 20;
    var y = x >>= 2;
    console.log(x, y);
  ]])
  assert_eq(result, "5 5\n")
end)

test("compound >>>= in expression context", function()
  local result = run_js([[
    var x = 20;
    var y = x >>>= 2;
    console.log(x, y);
  ]])
  assert_eq(result, "5 5\n")
end)

test("compound += in function argument", function()
  local result = run_js([[
    var x = 5;
    console.log(x += 3);
  ]])
  assert_eq(result, "8\n")
end)

test("compound += in ternary", function()
  local result = run_js([[
    var x = 10;
    var y = x > 5 ? x += 1 : x -= 1;
    console.log(x, y);
  ]])
  assert_eq(result, "11 11\n")
end)

test("compound += in return statement", function()
  local result = run_js([[
    function foo() {
      var x = 5;
      return x += 3;
    }
    console.log(foo());
  ]])
  assert_eq(result, "8\n")
end)

test("nested compound assignments", function()
  local result = run_js([[
    var a = 1, b = 2;
    var c = (a += 1) + (b += 2);
    console.log(a, b, c);
  ]])
  assert_eq(result, "2 4 6\n")
end)

test("member expression compound += in expression context", function()
  local result = run_js([[
    var obj = { x: 1 };
    var y = obj.x += 5;
    console.log(obj.x, y);
  ]])
  assert_eq(result, "6 6\n")
end)

test("compound += as standalone statement still works", function()
  local result = run_js([[
    var a = 1;
    a += 2;
    console.log(a);
  ]])
  assert_eq(result, "3\n")
end)
