local H = require("test.helpers.transpile")
local transpile_ok, emit_ok, run_js = H.transpile_ok, H.emit_ok, H.run_js

describe("Semicolon tests", function()
  it("semicolon before spread IIFE after function declaration", function()
    local code = emit_ok("function f(){}\nf(...args)")
    assert(code:find(";\n%(function%("), "expected semicolon before spread IIFE, got:\n" .. code)
  end)

  it("semicolon before spread IIFE after assignment ending in paren", function()
    local code = emit_ok("let x = foo()\nf(...args)")
    assert(
      code:find(";\n%(function%("),
      "expected semicolon before spread IIFE after call-ending assignment"
    )
  end)

  it("no semicolon when not needed", function()
    local code = emit_ok("let x = 1; let y = 2;")
    assert(not code:find(";\n;"), "should not have double semicolons when not ambiguous")
  end)

  it("no semicolon before non-paren statement", function()
    local code = emit_ok("function f(){} f(1)")
    assert(not code:find(";\n_ljs_call"), "no semicolon needed before _ljs_call (not paren)")
  end)

  it("spread call after function declaration runs correctly", function()
    local output = run_js("function f(a){ console.log(a) }\nlet args = [1]\nf(...args)")
    assert.are.equal("1", output:match("^[^\n]*"))
  end)

  it("semicolon in nested block", function()
    local code = emit_ok("if (true) { function f(){} f(...args) }")
    assert(code:find(";\n  %(function%("), "expected semicolon before IIFE in nested block")
  end)

  it("semicolon before ternary IIFE after function declaration", function()
    local code = emit_ok("function f(){}\ntrue ? 1 : 2")
    assert(code:find(";\n%(function%("), "expected semicolon before ternary IIFE, got:\n" .. code)
  end)

  it("no semicolon between non-ambiguous statements", function()
    local code = emit_ok("function f(){}\nfunction g(){}")
    assert(not code:find(";\nlocal"), "no semicolon between function declarations")
  end)
end)
