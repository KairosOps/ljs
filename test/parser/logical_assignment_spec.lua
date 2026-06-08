local P = require("test.helpers.parser")
local assert_tok = P.assert_tok
local assert_parse_ok = P.assert_parse_ok
local assert_parse_fail = P.assert_parse_fail

describe("TOKENIZER: logical assignment operators (&&=, ||=, ??=)", function()
  it("tokenize ||=", function()
    local tokens = P.parser.tokenize("||=")
    assert(tokens)
    assert.are.equal("||=", tokens[1].type)
  end)

  it("tokenize &&=", function()
    local tokens = P.parser.tokenize("&&=")
    assert(tokens)
    assert.are.equal("&&=", tokens[1].type)
  end)

  it("tokenize ??=", function()
    local tokens = P.parser.tokenize("??=")
    assert(tokens)
    assert.are.equal("??=", tokens[1].type)
  end)

  it("tokenize x ||= 42 produces OR_ASSIGN token", function()
    assert_tok("x ||= 42", 1, "Identifier", "x")
    assert_tok("x ||= 42", 2, "||=")
    assert_tok("x ||= 42", 3, "Number")
  end)

  it("tokenize x &&= 0 produces AND_ASSIGN token", function()
    assert_tok("x &&= 0", 1, "Identifier", "x")
    assert_tok("x &&= 0", 2, "&&=")
    assert_tok("x &&= 0", 3, "Number")
  end)

  it("tokenize x ??= 99 produces NULLISH_ASSIGN token", function()
    assert_tok("x ??= 99", 1, "Identifier", "x")
    assert_tok("x ??= 99", 2, "??=")
    assert_tok("x ??= 99", 3, "Number")
  end)

  it("regression: && still tokenizes correctly", function()
    local tokens = P.parser.tokenize("a && b")
    assert.are.equal("&&", tokens[2].type)
  end)

  it("regression: || still tokenizes correctly", function()
    local tokens = P.parser.tokenize("a || b")
    assert.are.equal("||", tokens[2].type)
  end)

  it("regression: ?? still tokenizes correctly", function()
    local tokens = P.parser.tokenize("a ?? b")
    assert.are.equal("??", tokens[2].type)
  end)

  it("regression: &= still tokenizes correctly", function()
    local tokens = P.parser.tokenize("a &= b")
    assert.are.equal("&=", tokens[2].type)
  end)

  it("regression: |= still tokenizes correctly", function()
    local tokens = P.parser.tokenize("a |= b")
    assert.are.equal("|=", tokens[2].type)
  end)
end)

describe("PARSER: logical assignment operators (&&=, ||=, ??=)", function()
  it("parses x ||= 42 as BinaryExpression with operator ||=", function()
    assert_parse_ok("x ||= 42", {
      {
        type = "ExpressionStatement",
        expression = {
          type = "BinaryExpression",
          operator = "||=",
          left = { type = "Identifier", name = "x" },
          right = { type = "NumberLiteral", value = 42 },
        },
      },
    })
  end)

  it("parses x &&= 0 as BinaryExpression with operator &&=", function()
    assert_parse_ok("x &&= 0", {
      {
        type = "ExpressionStatement",
        expression = {
          type = "BinaryExpression",
          operator = "&&=",
          left = { type = "Identifier", name = "x" },
          right = { type = "NumberLiteral", value = 0 },
        },
      },
    })
  end)

  it("parses x ??= 99 as BinaryExpression with operator ??=", function()
    assert_parse_ok("x ??= 99", {
      {
        type = "ExpressionStatement",
        expression = {
          type = "BinaryExpression",
          operator = "??=",
          left = { type = "Identifier", name = "x" },
          right = { type = "NumberLiteral", value = 99 },
        },
      },
    })
  end)

  it("parses obj.a ||= 42 (member expression LHS)", function()
    assert_parse_ok("obj.a ||= 42", {
      {
        type = "ExpressionStatement",
        expression = {
          type = "BinaryExpression",
          operator = "||=",
          left = {
            type = "MemberExpression",
            object = { type = "Identifier", name = "obj" },
            property = { type = "Identifier", name = "a" },
          },
          right = { type = "NumberLiteral", value = 42 },
        },
      },
    })
  end)

  it("parses obj[key] ??= 99 (computed member expression)", function()
    assert_parse_ok("obj[key] ??= 99", {
      {
        type = "ExpressionStatement",
        expression = {
          type = "BinaryExpression",
          operator = "??=",
          left = {
            type = "MemberExpression",
            computed = true,
            object = { type = "Identifier", name = "obj" },
            property = { type = "Identifier", name = "key" },
          },
          right = { type = "NumberLiteral", value = 99 },
        },
      },
    })
  end)

  it("rejects foo() ||= 42 (call expression target)", function()
    assert_parse_fail("foo() ||= 42", "assignment")
  end)

  it("rejects foo() &&= 0 (call expression target)", function()
    assert_parse_fail("foo() &&= 0", "assignment")
  end)

  it("rejects foo() ??= 99 (call expression target)", function()
    assert_parse_fail("foo() ??= 99", "assignment")
  end)

  it("parses let y = x ||= 42 in expression context", function()
    assert_parse_ok("let y = x ||= 42", {
      {
        type = "VariableDeclaration",
        declarations = {
          {
            type = "VariableDeclarator",
            name = { type = "Identifier", name = "y" },
            init = {
              type = "BinaryExpression",
              operator = "||=",
              left = { type = "Identifier", name = "x" },
              right = { type = "NumberLiteral", value = 42 },
            },
          },
        },
      },
    })
  end)
end)
