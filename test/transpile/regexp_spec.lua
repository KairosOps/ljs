local H = require("test.helpers.transpile")
local expr_code, transpile_ok, run_js = H.expr_code, H.transpile_ok, H.run_js
local P = require("test.helpers.parser")
local parser = require("ljs.parser")
local assert_tok, assert_tokenize_fail = P.assert_tok, P.assert_tokenize_fail

describe("REGEXP TRANSPILER TESTS", function()
  it("transpile /abc/ produces _ljs_new_regexp", function()
    local code = expr_code("/abc/")
    assert.are.equal('_ljs_new_regexp("abc", "")', code)
  end)

  it("transpile /abc/gi produces _ljs_new_regexp with flags", function()
    local code = expr_code("/abc/gi")
    assert.are.equal('_ljs_new_regexp("abc", "gi")', code)
  end)

  it("transpile /[a-z]/ produces _ljs_new_regexp with char class", function()
    local code = expr_code("/[a-z]/")
    assert.are.equal('_ljs_new_regexp("[a-z]", "")', code)
  end)

  it("transpile /\\\\/ produces _ljs_new_regexp with escaped backslash", function()
    local code = expr_code("/\\\\/")
    assert.are.equal('_ljs_new_regexp("\\\\", "")', code)
  end)

  it("transpile /\\// produces _ljs_new_regexp with escaped slash", function()
    local code = expr_code("/\\//")
    assert.are.equal('_ljs_new_regexp("\\/", "")', code)
  end)

  it("regex in console.log", function()
    local code = transpile_ok("console.log(/abc/);")
    assert(code:find('_ljs_new_regexp%( *"abc"'), "expected _ljs_new_regexp call")
  end)

  it("regex in assignment", function()
    local code = transpile_ok("let r = /abc/g;")
    assert(code:find("local r = _ljs_new_regexp%( *"abc", *"g"%), "expected regex assignment")
  end)

  it("regex in return", function()
    local code = transpile_ok("function f() { return /x/; }")
    assert(code:find("return _ljs_new_regexp"), "expected regex in return")
  end)

  it("regex in ternary condition", function()
    local code = transpile_ok("let x = /x/.test(s) ? 1 : 0;")
    assert(code:find("_ljs_new_regexp"), "expected regex in ternary")
  end)

  it("division context a/b produces division not regex", function()
    local tokens = parser.tokenize("a/b")
    assert(tokens)
    assert.are.equal("Identifier", tokens[1].type)
    assert.are.equal("/", tokens[2].type)
    assert.are.equal("Identifier", tokens[3].type)
  end)
end)
