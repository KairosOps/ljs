local parser = require("ljs.parser")
local P = require("test.helpers.parser")
local assert_parse_fail = P.assert_parse_fail
local assert_parse_ok = P.assert_parse_ok
local A = require("test.helpers.ast")

local function check_parse_err(src, msg_substr, label)
  local ast, err = parser.parse(src)
  assert.is_nil(ast, label .. ": expected parse error for: " .. src)
  assert(parser.is_parse_error(err), label .. ": expected ParseError for: " .. src)
  ---@diagnostic disable: need-check-nil
  assert(
    string.find(err.message, msg_substr, 1, true),
    string.format("%s: expected '%s' in '%s'", label, msg_substr, err.message)
  )
  ---@diagnostic enable: need-check-nil
end

describe("compound assignment: invalid target rejection", function()
  it("number literal += is SyntaxError", function()
    check_parse_err("1 += 1;", "Invalid assignment target", "1+=")
  end)

  it("string literal += is SyntaxError", function()
    check_parse_err('"str" += 1;', "Invalid assignment target", "str+=")
  end)

  it("boolean literal += is SyntaxError", function()
    check_parse_err("true += 1;", "Invalid assignment target", "true+=")
  end)

  it("null literal += is SyntaxError", function()
    check_parse_err("null += 1;", "Invalid assignment target", "null+=")
  end)

  it("this += is SyntaxError", function()
    check_parse_err("this += 1;", "Invalid assignment target", "this+=")
  end)

  it("binary expression += is SyntaxError", function()
    check_parse_err("1 + 2 += 3;", "Invalid assignment target", "1+2+=")
  end)

  it("update expression += is SyntaxError", function()
    check_parse_err("++x += 1;", "Invalid assignment target", "++x+=")
  end)

  it("unary expression -= is SyntaxError", function()
    check_parse_err("-x += 1;", "Invalid assignment target", "-x+=")
  end)

  it("array literal += is SyntaxError", function()
    check_parse_err("[1,2] += 3;", "Invalid assignment target", "[1,2]+=")
  end)

  it("object literal += is SyntaxError", function()
    check_parse_err("({a:1}) += 1;", "Invalid assignment target", "({a:1})+=")
  end)

  it("parenthesized literal += inherits invalid", function()
    check_parse_err("(1) += 1;", "Invalid assignment target", "(1)+=")
  end)
end)

describe("compound assignment: valid targets accepted", function()
  it("identifier += is valid", function()
    assert_parse_ok("x += 1;", { A.expr_stmt(A.bin("+=", A.id("x"), A.num(1))) })
  end)

  it("member expression += is valid", function()
    assert_parse_ok(
      "a.b += 1;",
      { A.expr_stmt(A.bin("+=", A.member(A.id("a"), A.id("b")), A.num(1))) }
    )
  end)

  it("computed member += is valid", function()
    assert_parse_ok("a[b] += 1;", {
      A.expr_stmt(A.bin("+=", A.member_c(A.id("a"), A.id("b")), A.num(1))),
    })
  end)
end)

describe("simple assignment: invalid target rejection", function()
  it("literal = is SyntaxError", function()
    check_parse_err("1 = 2;", "Invalid assignment target", "1=2")
  end)

  it("this = is SyntaxError", function()
    check_parse_err("this = 1;", "Invalid assignment target", "this=")
  end)

  it("binary expression = is SyntaxError", function()
    check_parse_err("1 + 2 = 3;", "Invalid assignment target", "1+2=")
  end)

  it("parenthesized literal = inherits invalid", function()
    check_parse_err("(1) = 2;", "Invalid assignment target", "(1)=")
  end)
end)

describe("simple assignment: destructuring still valid", function()
  it("array destructuring = is valid", function()
    local ast = parser.parse("[a] = [1];")
    assert.is_not_nil(ast, "[a] = [1] should parse")
  end)

  it("object destructuring = is valid", function()
    local ast = parser.parse("({a} = {a:1});")
    assert.is_not_nil(ast, "({a} = {a:1}) should parse")
  end)
end)
