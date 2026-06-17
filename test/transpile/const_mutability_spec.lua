local H = require("test.helpers.transpile")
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

describe("Compile-time errors", function()
  it("const reassignment errors", function()
    assert_transpile_error("const x = 1; x = 2;", "Assignment to constant variable")
  end)

  it("compound assignment to const errors", function()
    assert_transpile_error("const x = 1; x += 1;", "Assignment to constant variable")
  end)

  it("update expression on const errors (postfix)", function()
    assert_transpile_error("const x = 1; x++;", "Assignment to constant variable")
  end)

  it("update expression on const errors (prefix)", function()
    assert_transpile_error("const x = 1; ++x;", "Assignment to constant variable")
  end)

  it("const without initializer errors", function()
    assert_transpile_error("const x;", "Missing initializer in const declaration")
  end)

  it("nested scope const reassignment errors", function()
    assert_transpile_error("const x = 1; { x = 2; }", "Assignment to constant variable")
  end)

  it("destructured const object reassignment errors", function()
    assert_transpile_error("const {a} = {a: 1}; a = 2;", "Assignment to constant variable")
  end)

  it("destructured const array reassignment errors", function()
    assert_transpile_error("const [a] = [1]; a = 2;", "Assignment to constant variable")
  end)

  it("const array destructuring with default errors (#1004)", function()
    assert_transpile_error("const f = 42; [f = 10] = [1];", "Assignment to constant variable")
  end)

  it("const object destructuring with default errors (#1004)", function()
    assert_transpile_error(
      "const g = 1; ({g: g = 10} = {g: 1});",
      "Assignment to constant variable"
    )
  end)

  it("const nested array destructuring with default errors (#1004)", function()
    assert_transpile_error("const h = 1; [[h = 1]] = [[2]];", "Assignment to constant variable")
  end)
end)

describe("Valid code that must still work", function()
  it("const declaration transpiles", function()
    local code = transpile_ok("const x = 1;")
    assert(code:find("local x = 1", 1, true), "expected local x = 1")
  end)

  it("reading const is fine", function()
    local code = transpile_ok("const x = 1; let y = x;")
    assert(code:find("local y = x", 1, true), "expected local y = x")
  end)

  it("const with arrow function", function()
    local code = transpile_ok("const f = () => 1;")
    assert(code:find("local f", 1, true), "expected local f")
  end)

  it("shadowing const in inner scope", function()
    local code = transpile_ok("const x = 1; { const x = 2; }")
    assert(code:find("local x = 1", 1, true), "expected outer local x = 1")
    assert(code:find("local x = 2", 1, true), "expected inner local x = 2")
  end)

  it("const in for-of transpiles", function()
    local code = transpile_ok("for (const x of [1, 2]) { let y = x; }")
    assert(code:find("local x", 1, true), "expected local x")
  end)

  it("const in for-in transpiles", function()
    local code = transpile_ok("for (const k in {a: 1}) { let y = k; }")
    assert(code:find("local k", 1, true), "expected local k")
  end)

  it("const in for-of reassignment errors", function()
    assert_transpile_error("for (const x of [1, 2]) { x = 3; }", "Assignment to constant variable")
  end)

  it("const in for-in reassignment errors", function()
    assert_transpile_error(
      "for (const k in {a: 1}) { k = 'b'; }",
      "Assignment to constant variable"
    )
  end)

  it("let reassignment still works", function()
    local code = transpile_ok("let x = 1; x = 2;")
    assert(code:find("x = 2", 1, true), "expected x = 2")
  end)

  it("let update still works", function()
    local code = transpile_ok("let x = 1; x++;")
    assert(code:find("x = ", 1, true), "expected x assignment")
  end)

  it("const modulo assignment errors", function()
    assert_transpile_error("const x = 10; x %= 3;", "Assignment to constant variable")
  end)

  it("const bitwise assignment errors", function()
    assert_transpile_error("const x = 1; x &= 2;", "Assignment to constant variable")
  end)

  it("duplicate let in same scope errors", function()
    assert_transpile_error("const x = 1; const x = 2;", "already been declared")
  end)

  it("const redeclaration in same scope errors", function()
    assert_transpile_error("let x = 1; const x = 2;", "already been declared")
  end)

  it("var redeclaration in same scope is allowed", function()
    local code = transpile_ok("var x = 1; var x = 2;")
    assert(code:find("x = 1", 1, true), "expected x = 1")
    assert(code:find("x = 2", 1, true), "expected x = 2")
  end)

  it("let redeclaration in same scope errors", function()
    assert_transpile_error("let x = 1; let x = 2;", "already been declared")
  end)

  it("var then let in same scope errors", function()
    assert_transpile_error("var x = 1; let x = 2;", "already been declared")
  end)

  it("let then var in same scope errors", function()
    assert_transpile_error("let x = 1; var x = 2;", "already been declared")
  end)

  it("var then const in same scope errors", function()
    assert_transpile_error("var x = 1; const x = 2;", "already been declared")
  end)

  it("const then var in same scope errors", function()
    assert_transpile_error("const x = 1; var x = 2;", "already been declared")
  end)

  it("const in C-style for update errors", function()
    assert_transpile_error(
      "for (const x = 0; x < 5; x = x + 1) {}",
      "Assignment to constant variable"
    )
  end)

  it("for-variable shadows outer let without duplicate error", function()
    local code = transpile_ok("let x = 1; for (let x = 0; x < 5; x = x + 1) {}")
    assert(code:find("local x = 1", 1, true), "expected outer local x = 1")
    assert(code:find("local x = 0", 1, true), "expected inner local x = 0")
  end)

  it("for-const shadows outer let and errors on reassignment", function()
    assert_transpile_error(
      "let x = 1; for (const x = 0; x < 5; x = x + 1) {}",
      "Assignment to constant variable"
    )
  end)

  it("function then let in same scope errors", function()
    assert_transpile_error("function foo() {} let foo = 1;", "already been declared")
  end)

  it("function then const in same scope errors", function()
    assert_transpile_error("function foo() {} const foo = 1;", "already been declared")
  end)

  it("function then var in same scope is allowed", function()
    local code = transpile_ok("function foo() {} var foo = 1;")
    assert(code:find("foo", 1, true), "expected foo in output")
  end)

  it("function with unrelated let does not false positive (#348)", function()
    local code = transpile_ok("function sum() {} let args = [3, 4];")
    assert(code:find("args", 1, true), "expected args in output")
    assert(code:find("sum", 1, true), "expected sum in output")
  end)

  it("function with multiple unrelated lets (#348)", function()
    local code = transpile_ok("function fn() {} let x = 1; let y = 2;")
    assert(code:find("x", 1, true), "expected x in output")
    assert(code:find("y", 1, true), "expected y in output")
  end)

  it("function with unrelated const and let (#348)", function()
    local code = transpile_ok("function fn() {} const x = 1; let y = 2;")
    assert(code:find("x", 1, true), "expected x in output")
    assert(code:find("y", 1, true), "expected y in output")
  end)

  it("let before function in same scope errors", function()
    assert_transpile_error("let foo = 1; function foo() {}", "already been declared")
  end)
end)
