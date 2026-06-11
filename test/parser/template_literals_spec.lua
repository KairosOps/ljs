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

  it("rejects legacy octal escape \\1 in template", function()
    P.assert_tokenize_fail("`\\1`", "Invalid escape sequence")
  end)

  it("rejects legacy octal escape \\12 in template", function()
    P.assert_tokenize_fail("`\\12`", "Invalid escape sequence")
  end)

  it("rejects legacy octal escape \\377 in template", function()
    P.assert_tokenize_fail("`\\377`", "Invalid escape sequence")
  end)

  it("rejects NonOctalDecimalEscapeSequence \\8 in template", function()
    P.assert_tokenize_fail("`\\8`", "Invalid escape sequence")
  end)

  it("allows \\0 at end of template", function()
    local tokens, err = parser.tokenize("`\\0`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal(string.char(0), tokens[1].value.quasis[1])
  end)

  it("allows \\0 before interpolation", function()
    local tokens, err = parser.tokenize("`\\0${x}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal(string.char(0), tokens[1].value.quasis[1])
  end)

  it("rejects \\00 in template (\\0 followed by decimal digit)", function()
    P.assert_tokenize_fail("`\\00`", "Invalid escape sequence")
  end)

  it("rejects \\01 in template (\\0 followed by decimal digit)", function()
    P.assert_tokenize_fail("`\\01`", "Invalid escape sequence")
  end)

  it("rejects \\07 in template (\\0 followed by decimal digit)", function()
    P.assert_tokenize_fail("`\\07`", "Invalid escape sequence")
  end)

  it("rejects \\09 in template (\\0 followed by decimal digit)", function()
    P.assert_tokenize_fail("`\\09`", "Invalid escape sequence")
  end)

  it("rejects legacy octal escape \\7 in template", function()
    P.assert_tokenize_fail("`\\7`", "Invalid escape sequence")
  end)

  it("rejects \\9 in template", function()
    P.assert_tokenize_fail("`\\9`", "Invalid escape sequence")
  end)

  it("rejects \\08 in template (\\0 followed by decimal digit)", function()
    P.assert_tokenize_fail("`\\08`", "Invalid escape sequence")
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

  it("tokenize template with object literal expression", function()
    local bt = string.char(96)
    local src = bt .. "${" .. "({a: 1})}" .. bt
    local tokens, err = parser.tokenize(src)
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("TemplateLiteral", tokens[1].type)
    assert.are.equal("({a: 1})", tokens[1].value.expression_sources[1])
  end)

  it("tokenize template with empty object expression", function()
    local bt = string.char(96)
    local src = bt .. "${" .. "({})}" .. bt
    local tokens, err = parser.tokenize(src)
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("TemplateLiteral", tokens[1].type)
    assert.are.equal("({})", tokens[1].value.expression_sources[1])
  end)

  it("tokenize template with nested braces in expression", function()
    local bt = string.char(96)
    local src = bt .. "${" .. "({x: ({y: 1})})}" .. bt
    local tokens, err = parser.tokenize(src)
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("TemplateLiteral", tokens[1].type)
    assert.are.equal("({x: ({y: 1})})", tokens[1].value.expression_sources[1])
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

  it("tokenize template with object literal expression", function()
    local tokens, err = parser.tokenize("`result: ${{a: 1}}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("result: ", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("{a: 1}", tokens[1].value.expression_sources[1])
  end)

  it("tokenize template with empty object expression", function()
    local tokens, err = parser.tokenize("`result: ${{}}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("result: ", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("{}", tokens[1].value.expression_sources[1])
  end)

  it("tokenize template with function expression with braces", function()
    local tokens, err = parser.tokenize("`${function() { return 1; }()}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("function() { return 1; }()", tokens[1].value.expression_sources[1])
  end)

  it("tokenize template with nested braces in expression", function()
    local tokens, err = parser.tokenize("`${{x: {y: 1}}}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("{x: {y: 1}}", tokens[1].value.expression_sources[1])
  end)

  it("tokenize template with block in IIFE expression", function()
    local tokens, err = parser.tokenize("`${(() => { let x = 1; return x; })()}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("(() => { let x = 1; return x; })()", tokens[1].value.expression_sources[1])
  end)

  it("tokenize template with arrow function containing braces", function()
    local tokens, err = parser.tokenize("`${() => { return 1; }}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("() => { return 1; }", tokens[1].value.expression_sources[1])
  end)

  it("skips block comment with closing brace in template expression", function()
    local tokens, err = parser.tokenize("`${1 + /* } */ 2}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("", tokens[1].value.quasis[1])
    assert.are.equal("", tokens[1].value.quasis[2])
    assert.are.equal("1 + /* } */ 2", tokens[1].value.expression_sources[1])
  end)

  it("skips block comment with opening brace in template expression", function()
    local tokens, err = parser.tokenize("`${1 + /* { */ 2}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("1 + /* { */ 2", tokens[1].value.expression_sources[1])
  end)

  it("skips line comment with closing brace in template expression", function()
    local src = "`${1 + // }\n2}`"
    local tokens, err = parser.tokenize(src)
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("1 + // }\n2", tokens[1].value.expression_sources[1])
  end)

  it("skips block comment without braces in template expression", function()
    local tokens, err = parser.tokenize("`${1 + /* comment */ 2}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("1 + /* comment */ 2", tokens[1].value.expression_sources[1])
  end)

  it("skips multiple comments in one template expression", function()
    local tokens, err = parser.tokenize("`${1 + /* a */ 2 + /* b */ 3}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("1 + /* a */ 2 + /* b */ 3", tokens[1].value.expression_sources[1])
  end)

  it("handles division operator in template expression", function()
    local tokens, err = parser.tokenize("`${a / b}`")
    if not tokens then
      error("tokenize failed: " .. tostring(err))
    end
    assert.are.equal("a / b", tokens[1].value.expression_sources[1])
  end)

  it("errors on unterminated block comment in template expression", function()
    P.assert_tokenize_fail("`${1 + /* }`", "Unterminated multi-line comment")
  end)
end)
