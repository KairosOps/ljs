---@diagnostic disable: need-check-nil
local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, run_js = H.transpile_ok, H.run_js
local parser = require("ljs.parser")
local transpile = require("ljs.transpile")

local function assert_transpile_error(src, expected_msg)
  local ast, perr = parser.parse(src)
  if not ast then
    error("parse failed: " .. tostring(perr))
  end
  local pok, code, err = pcall(transpile.transpile, ast)
  if pok and code then
    error("expected transpile error for: " .. src .. ", but transpile succeeded")
  end
  local msg
  if not pok then
    msg = tostring(code)
  else
    msg = err and err.message or tostring(err)
  end
  assert(
    msg:find(expected_msg, 1, true),
    "expected error containing '" .. expected_msg .. "', got: " .. msg
  )
end

-- ============================================================================
-- Duplicate params in non-strict mode with simple params — allowed
-- ============================================================================

test("duplicate simple params transpile without error", function()
  transpile_ok("(function(a, a) {})")
end)

test("duplicate simple params in named function transpile without error", function()
  transpile_ok("function f(a, a) {}")
end)

test("duplicate simple params in named function expression transpile without error", function()
  transpile_ok("(function foo(a, a) {})")
end)

test("duplicate simple params — multiple pairs", function()
  transpile_ok("(function(a, a, b, b) {})")
end)

test("duplicate simple params — last binding wins at runtime", function()
  local out = run_js("(function(a, a) { console.log(a); })(1, 2);")
  assert_eq(out, "2\n")
end)

test("duplicate simple params — return value uses last binding", function()
  local out = run_js("console.log((function(a, a) { return a; })(10, 20));")
  assert_eq(out, "20\n")
end)

-- ============================================================================
-- Duplicate params with non-simple param list — still errors
-- ============================================================================

test("duplicate params with default parameter errors", function()
  assert_transpile_error("(function(a = 1, a) {})", "already been declared")
end)

test("duplicate params with rest parameter errors", function()
  assert_transpile_error("(function(a, ...a) {})", "already been declared")
end)

-- ============================================================================
-- Triple duplicate — still allowed for simple params
-- ============================================================================

test("triple duplicate simple param transpiles without error", function()
  transpile_ok("(function(a, a, a) {})")
end)

test("triple duplicate simple param — last binding wins", function()
  local out = run_js("console.log((function(a, a, a) { return a; })(1, 2, 3));")
  assert_eq(out, "3\n")
end)

-- ============================================================================
-- UniqueFormalParameters — always reject duplicates
-- ============================================================================

test("arrow function with duplicate params errors", function()
  assert_transpile_error("((a, a) => {})", "already been declared")
end)

test("arrow function with duplicate params in expression body errors", function()
  assert_transpile_error("((a, a) => a)", "already been declared")
end)

test("method shorthand with duplicate params errors", function()
  assert_transpile_error("({ foo(a, a) {} })", "already been declared")
end)

test("class method with duplicate params errors", function()
  assert_transpile_error("class C { foo(a, a) {} }", "already been declared")
end)

test("class static method with duplicate params errors", function()
  assert_transpile_error("class C { static foo(a, a) {} }", "already been declared")
end)

test("class constructor with duplicate params errors", function()
  assert_transpile_error("class C { constructor(a, a) {} }", "already been declared")
end)

-- ============================================================================
-- Duplicate params in strict mode — rejected
-- ============================================================================

test("strict function declaration with duplicate params errors", function()
  local ast, err = parser.parse('"use strict"; function f(a, a) {}')
  if ast then
    error("expected parse error, but parse succeeded")
  end
  assert(
    err.message:find("Duplicate parameter name", 1, true),
    "expected 'Duplicate parameter name', got: " .. tostring(err.message)
  )
end)

test("strict function expression with duplicate params errors", function()
  local ast, err = parser.parse('"use strict"; (function(a, a) {})')
  if ast then
    error("expected parse error, but parse succeeded")
  end
  assert(
    err.message:find("Duplicate parameter name", 1, true),
    "expected 'Duplicate parameter name', got: " .. tostring(err.message)
  )
end)

test("strict named function expression with duplicate params errors", function()
  local ast, err = parser.parse('"use strict"; (function foo(a, a) {})')
  if ast then
    error("expected parse error, but parse succeeded")
  end
  assert(
    err.message:find("Duplicate parameter name", 1, true),
    "expected 'Duplicate parameter name', got: " .. tostring(err.message)
  )
end)

test("function with use strict directive and duplicate params errors", function()
  local ast, err = parser.parse('function f(a, a) { "use strict"; }')
  if ast then
    error("expected parse error, but parse succeeded")
  end
  assert(
    err.message:find("Duplicate parameter name", 1, true),
    "expected 'Duplicate parameter name', got: " .. tostring(err.message)
  )
end)

test("strict method shorthand with duplicate params errors", function()
  local ast, err = parser.parse('"use strict"; ({ m(a, a) {} })')
  if ast then
    error("expected parse error, but parse succeeded")
  end
  assert(
    err.message:find("Duplicate parameter name", 1, true),
    "expected 'Duplicate parameter name', got: " .. tostring(err.message)
  )
end)

test("method shorthand with use strict and duplicate params errors", function()
  local ast, err = parser.parse('({ m(a, a) { "use strict"; } })')
  if ast then
    error("expected parse error, but parse succeeded")
  end
  assert(
    err.message:find("Duplicate parameter name", 1, true),
    "expected 'Duplicate parameter name', got: " .. tostring(err.message)
  )
end)

test("strict function declaration with triple duplicate params errors", function()
  local ast, err = parser.parse('"use strict"; function f(a, a, a) {}')
  if ast then
    error("expected parse error, but parse succeeded")
  end
  assert(
    err.message:find("Duplicate parameter name", 1, true),
    "expected 'Duplicate parameter name', got: " .. tostring(err.message)
  )
end)
