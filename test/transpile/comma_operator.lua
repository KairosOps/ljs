local H = require("test.helpers.transpile")
local transpile_ok, expr_code, run_js, run_lua_source =
  H.transpile_ok, H.expr_code, H.run_js, H.run_lua_source

describe("Comma Operator tests", function()
  it("sequence expression: IIFE in expression context (variable init)", function()
    local code = expr_code("let x = (1, 2, 3);")
    assert(code:find("function%("), "expected IIFE for sequence expression, got: " .. code)
  end)

  it("sequence expression: returns last value via IIFE", function()
    local code = expr_code("let x = (1, 2, 3);")
    assert(code:find("return 3"), "expected 'return 3' in IIFE, got: " .. code)
  end)

  it("sequence expression: variable init", function()
    local output = run_js("let x = (1, 2, 3); console.log(x);")
    assert.are.equal("3", output:gsub("%s+", ""))
  end)

  it("sequence expression: side effects in earlier expressions", function()
    local output = run_js("let x = 0; let y = (x = 1, x + 1); console.log(y);")
    assert.are.equal("2", output:gsub("%s+", ""))
  end)

  it("sequence expression: for-loop init with comma", function()
    local output = run_js("for (let i = (1, 0); i < 3; i++) { console.log(i); }")
    assert.are.equal("012", output:gsub("%s+", ""))
  end)

  it("sequence expression: bare expression statement", function()
    local output = run_js("let x = 0; (x = 1, x = 2); console.log(x);")
    assert.are.equal("2", output:gsub("%s+", ""))
  end)

  it("sequence expression: comma in if condition", function()
    local output = run_js("let hit = false; if ((0, true)) { hit = true; } console.log(hit);")
    assert.are.equal("true", output:gsub("%s+", ""))
  end)

  it("sequence expression: unparenthesized comma in for-loop init", function()
    local output = run_js("var i, j; for (i = 0, j = 5; i < j; i++) { console.log(i); }")
    assert.are.equal("01234", output:gsub("%s+", ""))
  end)

  it("sequence expression: for-loop update with comma", function()
    local output =
      run_js("let i = 0, j = 5; let s = ''; for (; i < j; i++, j--) { s += i; } console.log(s);")
    assert.are.equal("012", output:gsub("%s+", ""))
  end)

  it("sequence expression: comma in while condition", function()
    local output =
      run_js("let count = 0; while ((count = count + 1, count < 3)) { console.log(count); }")
    assert.are.equal("12", output:gsub("%s+", ""))
  end)

  it("sequence expression: comma in return", function()
    local output = run_js("function f() { return (1, 42); } console.log(f());")
    assert.are.equal("42", output:gsub("%s+", ""))
  end)

  it("sequence expression: nested comma operators", function()
    local output = run_js("let x = (1, (2, 3)); console.log(x);")
    assert.are.equal("3", output:gsub("%s+", ""))
  end)

  it("sequence expression: comma in throw", function()
    local code = transpile_ok("throw (1, 2);")
    assert(code:find("error"), "expected error() in throw transpilation")
  end)
end)
