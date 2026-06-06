local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, emit_ok, run_js, run_lua_source =
  H.transpile_ok, H.emit_ok, H.run_js, H.run_lua_source

-- ============================================================================
-- Unit tests — _ljs_to_boolean wrapping in codegen
-- ============================================================================

it("if statement wraps test in _ljs_to_boolean", function()
  local code = emit_ok("if (x) { y; }")
  assert(code:find("if _ljs_to_boolean(x) then", 1, true), "expected _ljs_to_boolean(x) in if")
end)

it("if/else wraps test in _ljs_to_boolean", function()
  local code = emit_ok("if (x) { a; } else { b; }")
  assert(code:find("if _ljs_to_boolean(x) then", 1, true), "expected _ljs_to_boolean(x) in if/else")
end)

it("else-if chain wraps each test in _ljs_to_boolean", function()
  local code = emit_ok("if (x) { a; } else if (y) { b; }")
  assert(
    code:find(
      "if _ljs_to_boolean(x) then\n  local _ = a\nelseif _ljs_to_boolean(y) then\n  local _ = b\nend\n",
      1,
      true
    ),
    "expected _ljs_to_boolean in elseif chain"
  )
end)

it("while loop wraps test in _ljs_to_boolean", function()
  local code = emit_ok("while (x) { y; }")
  assert(code:find("while _ljs_to_boolean(x) do", 1, true), "expected _ljs_to_boolean(x) in while")
end)

it("do-while wraps test in _ljs_to_boolean", function()
  local code = emit_ok("do { x; } while (done);")
  assert(
    code:find("until not _ljs_to_boolean(done)", 1, true),
    "expected not _ljs_to_boolean(done) in do-while"
  )
end)

it("for(;;) wraps test in _ljs_to_boolean", function()
  local code = emit_ok("for (let i = 0; i < 10; i = i + 1) { x; }")
  assert(
    code:find("while _ljs_to_boolean(_ljs_lt(i, 10)) do", 1, true),
    "expected _ljs_to_boolean in for test"
  )
end)

it("!x emits not _ljs_to_boolean(x)", function()
  local code = emit_ok("!x;")
  assert(code:find("not _ljs_to_boolean(x)", 1, true), "expected not _ljs_to_boolean(x)")
end)

it("ternary wraps test in _ljs_to_boolean", function()
  local code = emit_ok("x ? 1 : 0")
  assert(
    code:find("if _ljs_to_boolean(x) then", 1, true),
    "expected _ljs_to_boolean(x) in ternary IIFE"
  )
end)

-- ============================================================================
-- Integration tests — ToBoolean falsy values in conditions
-- ============================================================================

it("if(0) skips block", function()
  local out = run_js('if (0) { console.log("BUG"); }')
  assert.are.equal("", out:gsub("%s+", ""))
end)

it('if("") skips block', function()
  local out = run_js('if ("") { console.log("BUG"); }')
  assert.are.equal("", out:gsub("%s+", ""))
end)

it("if(null) skips block", function()
  local out = run_js('if (null) { console.log("BUG"); }')
  assert.are.equal("", out:gsub("%s+", ""))
end)

it("if(NaN) skips block", function()
  local out = run_js('if (NaN) { console.log("BUG"); }')
  assert.are.equal("", out:gsub("%s+", ""))
end)

it("if(false) skips block", function()
  local out = run_js('if (false) { console.log("BUG"); }')
  assert.are.equal("", out:gsub("%s+", ""))
end)

it("if(undefined) skips block", function()
  local out = run_js('if (undefined) { console.log("BUG"); }')
  assert.are.equal("", out:gsub("%s+", ""))
end)

it("if(1) enters block", function()
  local out = run_js('if (1) { console.log("OK"); }')
  assert.are.equal("OK", out:gsub("%s+", ""))
end)

it('if("hello") enters block', function()
  local out = run_js('if ("hello") { console.log("OK"); }')
  assert.are.equal("OK", out:gsub("%s+", ""))
end)

it("if({}) enters block", function()
  local out = run_js('if ({}) { console.log("OK"); }')
  assert.are.equal("OK", out:gsub("%s+", ""))
end)

-- ============================================================================
-- Integration tests — ! operator with falsy values
-- ============================================================================

it("!0 is true", function()
  local out = run_js("console.log(!0);")
  assert.are.equal("true", out:gsub("%s+", ""))
end)

it("!null is true", function()
  local out = run_js("console.log(!null);")
  assert.are.equal("true", out:gsub("%s+", ""))
end)

it('!"" is true', function()
  local out = run_js('console.log(!"");')
  assert.are.equal("true", out:gsub("%s+", ""))
end)

it("!NaN is true", function()
  local out = run_js("console.log(!NaN);")
  assert.are.equal("true", out:gsub("%s+", ""))
end)

it("!false is true", function()
  local out = run_js("console.log(!false);")
  assert.are.equal("true", out:gsub("%s+", ""))
end)

it("!1 is false", function()
  local out = run_js("console.log(!1);")
  assert.are.equal("false", out:gsub("%s+", ""))
end)

it('!"hello" is false', function()
  local out = run_js('console.log(!"hello");')
  assert.are.equal("false", out:gsub("%s+", ""))
end)

-- ============================================================================
-- Integration tests — while/do-while/for with falsy values
-- ============================================================================

it("while(0) never enters loop", function()
  local out = run_js('while (0) { console.log("BUG"); }')
  assert.are.equal("", out:gsub("%s+", ""))
end)

it("do-while(0) exits after one iteration", function()
  local out = run_js("let x = 1; do { x = 0; } while (0); console.log(x);")
  assert.are.equal("0", out:gsub("%s+", ""))
end)

it("for with falsy init test never enters loop", function()
  local out = run_js('for (let i = 0; 0; i = i + 1) { console.log("BUG"); }')
  assert.are.equal("", out:gsub("%s+", ""))
end)

-- ============================================================================
-- Integration tests — ternary with falsy values
-- ============================================================================

it("0 ? 1 : 2 returns 2", function()
  local out = run_js("console.log(0 ? 1 : 2);")
  assert.are.equal("2", out:gsub("%s+", ""))
end)

it("null ? 1 : 2 returns 2", function()
  local out = run_js("console.log(null ? 1 : 2);")
  assert.are.equal("2", out:gsub("%s+", ""))
end)

it('"" ? 1 : 2 returns 2', function()
  local out = run_js('console.log("" ? 1 : 2);')
  assert.are.equal("2", out:gsub("%s+", ""))
end)
