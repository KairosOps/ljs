local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, expr_code, run_js, run_lua_source =
  H.transpile_ok, H.expr_code, H.run_js, H.run_lua_source

-- ============================================================================
-- Unit tests — ternary operator
-- ============================================================================

it("ternary basic", function()
  assert.are.equal("(function() if _ljs_to_boolean(x) then return 1 else return 0 end end)()", expr_code("x ? 1 : 0"))
end)

it("ternary falsy consequent correctness", function()
  assert.are.equal("(function() if _ljs_to_boolean(true) then return false else return 0 end end)()", expr_code("true ? false : 0"))
end)

it("ternary in variable init", function()
  assert.are.equal("local x = (function() if _ljs_to_boolean(a) then return 1 else return 0 end end)()", expr_code("let x = a ? 1 : 0;"))
end)

it("ternary nested", function()
  local code = expr_code("a ? b ? 1 : 2 : 3")
  assert(code:find("function%("), "expected IIFE in nested ternary")
end)

it("ternary in function return", function()
  local code = transpile_ok("function f(x) { return x ? 1 : 0; }")
  assert(code:find("return %(function%("), "expected IIFE in return")
end)

it("ternary integration: truthy branch", function()
  local output = run_lua_source(
    "local a = true\nlocal x = (function() if a then return 1 else return 0 end end)()\nprint(x)\n"
  )
  assert.are.equal("1", output:gsub("%s+", ""))
end)

it("ternary integration: falsy branch", function()
  local output = run_lua_source(
    "local a = false\nlocal x = (function() if a then return 1 else return 0 end end)()\nprint(x)\n"
  )
  assert.are.equal("0", output:gsub("%s+", ""))
end)

it("ternary integration: falsy consequent is not or'd away", function()
  local output = run_lua_source(
    "local x = (function() if true then return false else return 0 end end)()\nprint(tostring(x))\n"
  )
  assert.are.equal("false", output:gsub("%s+", ""))
end)

it("ternary integration: end-to-end via transpile", function()
  local output = run_js("let a = true; let x = a ? 42 : 0; console.log(x);")
  assert.are.equal("42", output:gsub("%s+", ""))
end)

it("ternary integration: end-to-end falsy", function()
  local output = run_js("let a = false; let x = a ? 42 : 99; console.log(x);")
  assert.are.equal("99", output:gsub("%s+", ""))
end)

it("ternary integration: side effects in untaken branch don't execute", function()
  local output = run_js(
    "let count = 0;"
      .. "function inc() { count = count + 1; return count; }"
      .. "let result = true ? 42 : inc();"
      .. "console.log(count);"
  )
  assert.are.equal("0", output:gsub("%s+", ""))
end)

it("ternary integration: side effects in taken branch do execute", function()
  local output = run_js(
    "let count = 0;"
      .. "function inc() { count = count + 1; return count; }"
      .. "let result = false ? 42 : inc();"
      .. "console.log(count);"
  )
  assert.are.equal("1", output:gsub("%s+", ""))
end)
