local P = require("test.helpers.parser")
local parser = require("ljs.parser")
local ast = require("ljs.ast")

describe("Template Literals tests", function()
  local function assert_parse_ok(source, expected_body, msg)
    local result, err = parser.parse(source)
    if not result then
      error(string.format("%s: parse failed: %s", msg or source, tostring(err)))
    end
    P.assert_contains(result, { type = "Program", body = expected_body }, msg or source)
  end

  it("tokenize simple template literal", function()
    local tokens, err = parser.tokenize("`hello`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("TemplateLiteral", tokens[1].type)
    assert.are.equal("hello", tokens[1].value.quasis[1])
    assert.are.equal(0, #tokens[1].value.expression_sources)
  end)

  it("tokenize template with one interpolation", function()
    local tokens, err = parser.tokenize("`hello ${name}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("TemplateLiteral", tokens[1].type)
    assert.are.equal("hello ", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("name", tokens[1].value.expression_sources[1])
    assert.are.equal(1, #tokens[1].value.expression_sources)
  end)

  it("tokenize template with multiple interpolations", function()
    local tokens, err = parser.tokenize("`${a} and ${b}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("", tokens[1].value.quasis[1])
    assert.are.equal(" and ", tokens[1].value.quasis[2])
    assert.are.equal("", tokens[1].value.quasis[3])
    assert.are.equal("a", tokens[1].value.expression_sources[1])
    assert.are.equal("b", tokens[1].value.expression_sources[2])
  end)

  it("tokenize template with expression containing braces", function()
    local tokens, err = parser.tokenize("`result: ${obj[key]}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("result: ", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("obj[key]", tokens[1].value.expression_sources[1])
  end)

  it("tokenize multi-line template literal", function()
    local tokens, err = parser.tokenize("`line1\nline2`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("line1\nline2", tokens[1].value.quasis[1])
  end)

  it("parse multi-line template literal", function()
    assert_parse_ok("`line1\nline2`", {
      {
        type = ast.TYPE_EXPRESSION_STATEMENT,
        expression = {
          type = ast.TYPE_TEMPLATE_LITERAL,
          quasis = {
            { type = "TemplateElement", value = "line1\nline2", tail = true },
          },
          expressions = {},
        },
      },
    })
  end)

  it("tokenize template with escape \\n", function()
    local tokens, err = parser.tokenize("`a\\nb`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("a\nb", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escape \\t", function()
    local tokens, err = parser.tokenize("`a\\tb`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("a\tb", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escaped backtick", function()
    local tokens, err = parser.tokenize("`a\\`b`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("a`b", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escaped backslash", function()
    local tokens, err = parser.tokenize("`a\\\\b`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("a\\b", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escaped dollar sign", function()
    local tokens, err = parser.tokenize("`\\$not_expr`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("$not_expr", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escape \\0", function()
    local tokens, err = parser.tokenize("`a\\0b`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("a" .. string.char(0) .. "b", tokens[1].value.quasis[1])
  end)

  it("tokenize template with legacy octal escape \\1", function()
    local tokens, err = parser.tokenize("`\\1`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal(string.char(1), tokens[1].value.quasis[1])
  end)

  it("tokenize template with legacy octal escape \\12", function()
    local tokens, err = parser.tokenize("`\\12`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal(string.char(10), tokens[1].value.quasis[1])
  end)

  it("tokenize template with legacy octal escape \\377", function()
    local tokens, err = parser.tokenize("`\\377`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal(string.char(255), tokens[1].value.quasis[1])
  end)

  it("tokenize template with NonOctalDecimalEscapeSequence \\8", function()
    local tokens, err = parser.tokenize("`\\8`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("8", tokens[1].value.quasis[1])
  end)

  it("tokenize template with \\08 is null + literal 8", function()
    local tokens, err = parser.tokenize("`\\08`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal(string.char(0) .. "8", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escape \\xHH", function()
    local tokens, err = parser.tokenize("`\\x41`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("A", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escape \\uXXXX", function()
    local tokens, err = parser.tokenize("`\\u0041`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("A", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escape \\uXXXX multi-byte", function()
    local tokens, err = parser.tokenize("`\\u00E9`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("\xC3\xA9", tokens[1].value.quasis[1])
  end)

  it("tokenize template with escape \\u{X...}", function()
    local tokens, err = parser.tokenize("`\\u{41}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("A", tokens[1].value.quasis[1])
  end)

  it("parse template with escape", function()
    assert_parse_ok("`a\\nb`", {
      {
        type = ast.TYPE_EXPRESSION_STATEMENT,
        expression = {
          type = ast.TYPE_TEMPLATE_LITERAL,
          quasis = {
            { type = "TemplateElement", value = "a\nb", tail = true },
          },
          expressions = {},
        },
      },
    })
  end)

  it("parse template literal with interpolation", function()
    assert_parse_ok("`hello ${name}`", {
      {
        type = ast.TYPE_EXPRESSION_STATEMENT,
        expression = {
          type = ast.TYPE_TEMPLATE_LITERAL,
          quasis = {
            { type = "TemplateElement", value = "hello ", tail = false },
            { type = "TemplateElement", value = "", tail = true },
          },
          expressions = {
            { type = ast.TYPE_IDENTIFIER, name = "name" },
          },
        },
      },
    })
  end)

  it("unterminated template literal errors", function()
    P.assert_tokenize_fail("`hello", "Unterminated template")
  end)

  it("unterminated template expression errors", function()
    P.assert_tokenize_fail("`${x`", "Unterminated template")
  end)

  it("template with expression containing string", function()
    local tokens, err = parser.tokenize('`a ${"} not end"} b`')
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("a ", tokens[1].value.quasis[1])
    assert.are.equal(" b", tokens[1].value.quasis[2])
    assert.are.equal('"} not end"', tokens[1].value.expression_sources[1])
  end)
end)
