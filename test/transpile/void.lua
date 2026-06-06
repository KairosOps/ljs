local H = require("test.helpers.transpile")
local transpile_ok, expr_code, run_js, emit_ok = H.transpile_ok, H.expr_code, H.run_js, H.emit_ok

describe("Void tests", function()
  it("let x = void 0 → _ljs_undefined", function()
    local code = expr_code("let x = void 0")
    assert(code:find("_ljs_undefined"), "expected _ljs_undefined in output")
  end)

  it("console.log(void 0) → undefined (integration)", function()
    local result = run_js("console.log(void 0)")
    assert.are.equal("undefined", result:match("^%S+"))
  end)

  it("console.log(void (1 + 2)) → undefined (integration)", function()
    local result = run_js("console.log(void (1 + 2))")
    assert.are.equal("undefined", result:match("^%S+"))
  end)

  it('typeof void 0 === "undefined" (integration)', function()
    local result = run_js('console.log(typeof void 0 === "undefined")')
    assert.are.equal("true", result:match("^%S+"))
  end)

  it("var x = void 0; x === undefined (integration)", function()
    local result = run_js("var x = void 0; console.log(x === undefined)")
    assert.are.equal("true", result:match("^%S+"))
  end)

  it('console.log(void "hello") → undefined (integration)', function()
    local result = run_js('console.log(void "hello")')
    assert.are.equal("undefined", result:match("^%S+"))
  end)

  it("void as statement evaluates operand", function()
    local code = transpile_ok("var r = 0; void (r = 42); r")
    assert(code:find("r = 42"), "expected side effect preserved")
  end)

  it("void as bare statement emits operand only (emit, no IIFE)", function()
    local code = emit_ok("void 0;")
    assert.are.equal("0", code:match("local _ = (%d+)"))
    assert(code:find("(function()") == nil, "should not produce IIFE in statement context")
  end)
end)
