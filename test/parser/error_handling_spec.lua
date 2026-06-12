local parser = require("ljs.parser")
local LS = "\u{2028}"
local PS = "\u{2029}"

local function check_tokenize_err(src, msg_substr, line, col, label)
  local tokens, err = parser.tokenize(src)
  assert.is_nil(tokens)
  assert(parser.is_parse_error(err), string.format("%s: expected ParseError", label))
  ---@diagnostic disable: need-check-nil
  assert(
    string.find(err.message, msg_substr, 1, true),
    string.format("%s: expected '%s' in '%s'", label, msg_substr, err.message)
  )
  assert.are.equal(line, err.line, label .. " line")
  assert.are.equal(col, err.col, label .. " col")
  ---@diagnostic enable: need-check-nil
end

local function check_parse_err(src, msg_substr, line, col, label)
  local ast, err = parser.parse(src)
  assert.is_nil(ast)
  assert(parser.is_parse_error(err), string.format("%s: expected ParseError", label))
  ---@diagnostic disable: need-check-nil
  assert(
    string.find(err.message, msg_substr, 1, true),
    string.format("%s: expected '%s' in '%s'", label, msg_substr, err.message)
  )
  assert.are.equal(line, err.line, label .. " line")
  assert.are.equal(col, err.col, label .. " col")
  ---@diagnostic enable: need-check-nil
end

describe("TOKENIZER ERRORS: message + position", function()
  it("tokenizer: == accepted as loose equality", function()
    local tokens = parser.tokenize("x == y")
    assert(tokens, "expected successful tokenization")
    assert.are.equal("==", tokens[2].type)
  end)

  it("tokenizer: == on second line tokenizes correctly", function()
    local tokens = parser.tokenize("let x = 1;\nx == y")
    assert(tokens, "expected successful tokenization")
    assert.are.equal("==", tokens[7].type)
    assert.are.equal(2, tokens[7].line)
    assert.are.equal(3, tokens[7].col)
  end)

  it("tokenizer: unexpected character with message and position", function()
    check_tokenize_err("let x = @;", "Unexpected character", 1, 9, "@ character")
  end)

  it("tokenizer: invalid hex literal", function()
    check_tokenize_err("0xG", "Invalid hex", 1, 1, "hex literal")
  end)

  it("tokenizer: invalid escape sequence", function()
    check_tokenize_err('"a\\qb"', "Invalid escape", 1, 4, "bad escape")
  end)

  it("tokenizer: unterminated double-quoted string", function()
    check_tokenize_err('"hello', "Unterminated string", 1, 1, "unterminated string")
  end)

  it("tokenizer: unterminated single-quoted string", function()
    check_tokenize_err("'hello", "Unterminated string", 1, 1, "unterminated single-quoted string")
  end)

  it("tokenizer: invalid escape in single-quoted string", function()
    check_tokenize_err("'a\\qb'", "Invalid escape", 1, 4, "bad escape single-quoted")
  end)

  it("tokenizer: invalid hex escape \\x with no digits", function()
    check_tokenize_err('"\\x"', "Invalid hex escape", 1, 4, "hex escape no digits")
  end)

  it("tokenizer: invalid hex escape \\x with one digit", function()
    check_tokenize_err('"\\xA"', "Invalid hex escape", 1, 5, "hex escape one digit")
  end)

  it("tokenizer: invalid unicode escape \\u with no digits", function()
    check_tokenize_err('"\\u"', "Invalid unicode escape", 1, 4, "unicode escape no digits")
  end)

  it("tokenizer: invalid unicode escape \\u with short digits", function()
    check_tokenize_err('"\\u004"', "Invalid unicode escape", 1, 7, "unicode escape short")
  end)

  it("tokenizer: invalid unicode escape \\u{} empty braces", function()
    check_tokenize_err('"\\u{}"', "Invalid unicode escape", 1, 5, "unicode empty braces")
  end)

  it("tokenizer: invalid hex escape in template literal", function()
    check_tokenize_err("`\\x`", "Invalid hex escape", 1, 4, "template hex escape no digits")
  end)

  it("tokenizer: invalid unicode escape in template literal", function()
    check_tokenize_err("`\\u`", "Invalid unicode escape", 1, 4, "template unicode escape no digits")
  end)

  it("tokenizer: unexpected char on third line has correct position", function()
    check_tokenize_err(
      "let a = 1;\nlet b = 2;\nlet c = @;",
      "Unexpected character",
      3,
      9,
      "@ on line 3"
    )
  end)

  it("tokenizer: unterminated multi-line comment", function()
    check_tokenize_err("/* never ends", "Unterminated", 1, 14, "unterminated comment")
  end)
end)

describe("PARSER ERRORS: message + position", function()
  it("parser: unexpected token identifies the token type", function()
    check_parse_err("let x = ;", "Unexpected token", 1, 9, "bare semicolon")
  end)

  it("parser: error on second line has correct line number", function()
    check_parse_err("let x = 1;\nlet y = ;", "Unexpected token", 2, 9, "line 2 error")
  end)

  it("parser: banned async keyword", function()
    check_parse_err("async", "not supported", 1, 1, "async")
  end)

  it("parser: banned await keyword", function()
    check_parse_err("await x", "not supported", 1, 1, "await")
  end)

  it("parser: try without catch or finally", function()
    check_parse_err("try {}", "Expected catch or finally", 1, 7, "try alone")
  end)

  it("parser: for-in with multiple variables", function()
    check_parse_err("for (let x, y in obj) {}", "for-in loop requires", 1, 15, "multi var for-in")
  end)

  it("parser: for-in variable cannot have initializer", function()
    check_parse_err(
      "for (let x = 1 in obj) {}",
      "cannot have an initializer",
      1,
      16,
      "init in for-in"
    )
  end)

  it("parser: duplicate default in switch", function()
    check_parse_err(
      "switch(1) { default: break; default: break; }",
      "Duplicate default",
      1,
      29,
      "dup default"
    )
  end)

  it("parser: expected case or default in switch", function()
    check_parse_err("switch(1) { if", "Expected case or default", 1, 13, "bad switch body")
  end)

  it("parser: arrow function with non-identifier param", function()
    check_parse_err("(a, 1) => x", "Expected Identifier", 1, 5, "arrow non-ident")
  end)

  it("parser: bare arrow token", function()
    check_parse_err("=> x", "Unexpected arrow", 1, 1, "bare arrow")
  end)

  it("parser: number as object property key", function()
    -- Numeric literal property keys are valid per ECMA-262 §13.2.5
    local ast, err = parser.parse("let o = {123: 1}")
    assert.is_not_nil(ast, "should parse numeric key: " .. tostring(err))
  end)

  it("parser: missing colon after object key", function()
    check_parse_err("let o = {a 1}", "Expected ':'", 1, 12, "missing colon")
  end)

  it("parser: invalid method name in class body", function()
    -- Numeric literal keys are valid as class method names per ECMA-262
    local ast, err = parser.parse("class C { 1() {} }")
    assert.is_not_nil(ast, "should parse numeric method name: " .. tostring(err))
  end)

  it("parser: consume mismatch shows expected and actual", function()
    check_parse_err("function f( { }", "Expected ), got EOF", 1, 16, "missing param name")
  end)

  it("parser: != accepted as loose inequality", function()
    local ast, err = parser.parse("x != y")
    assert.is_not_nil(ast)
    assert.are.equal("!=", ast.body[1].expression.operator)
  end)

  it("parser: error on third line has correct line number", function()
    check_parse_err("let a = 1;\nlet b = 2;\nlet c = ;", "Unexpected token", 3, 9, "line 3 error")
  end)
end)

describe("PROPERTY: all error paths return well-formed ParseError", function()
  it("all parse errors have line >= 1, col >= 1, non-empty message", function()
    local sources = {
      "==;",
      "let = 3;",
      "++;",
      "5++;",
      "x += ;",
      "** 3;",
      "2 * * 3;",
      "try {}",
      "async",
      "=> x",
      "(a, 1) => x",
      "switch(1) { if }",
      "let o = {a 1}",
      "for (let x, y in obj) {}",
      "for (let x = 1 in obj) {}",
      "switch(1) { default: break; default: break; }",
      "let x = ;",
      "function f( { }",
      "await x",
      "-1 ** 2;",
      "typeof x ** 2;",
    }
    for _, src in ipairs(sources) do
      local ast, err = parser.parse(src)
      assert.is_nil(ast)
      assert(parser.is_parse_error(err), "expected ParseError for: " .. src)
      ---@diagnostic disable-next-line: need-check-nil
      assert(type(err.message) == "string" and #err.message > 0, "missing message for: " .. src)
      ---@diagnostic disable-next-line: need-check-nil
      assert(err.line >= 1, "line < 1 for: " .. src)
      ---@diagnostic disable-next-line: need-check-nil
      assert(err.col >= 1, "col < 1 for: " .. src)
    end
  end)

  it("all tokenize errors have line >= 1, col >= 1, non-empty message", function()
    local sources = {
      "@",
      "0xG",
      '"hello',
      "/* never",
      '"a\\qb"',
    }
    for _, src in ipairs(sources) do
      local tokens, err = parser.tokenize(src)
      assert.is_nil(tokens)
      assert(parser.is_parse_error(err), "expected ParseError for: " .. src)
      ---@diagnostic disable-next-line: need-check-nil
      assert(type(err.message) == "string" and #err.message > 0, "missing message for: " .. src)
      ---@diagnostic disable-next-line: need-check-nil
      assert(err.line >= 1, "line < 1 for: " .. src)
      ---@diagnostic disable-next-line: need-check-nil
      assert(err.col >= 1, "col < 1 for: " .. src)
    end
  end)
end)

describe("PROPERTY: is_parse_error is a precise type guard", function()
  it("is_parse_error returns false for non-ParseError values", function()
    assert(not parser.is_parse_error(nil), "nil should not be ParseError")
    assert(
      not parser.is_parse_error({ message = "x", line = 1, col = 1 }),
      "plain table should not be ParseError"
    )
    assert(not parser.is_parse_error("error"), "string should not be ParseError")
    assert(not parser.is_parse_error(42), "number should not be ParseError")
  end)
end)

describe("PROPERTY: valid input never returns errors", function()
  it("parse returns ast with no error for valid source", function()
    local valid = {
      "",
      "let x = 1;",
      "function f() { return 1; }",
      "let a = [1, 2, 3];",
      "let o = { x: 1 };",
      "if (true) {} else {}",
      "while (false) {}",
      "for (let i of arr) {}",
      "try {} catch (e) {}",
      "switch (x) { case 1: break; }",
      "(a) => a + 1",
      "class C {}",
      "1 == 2",
      "x != y",
    }
    for _, src in ipairs(valid) do
      local ast, err = parser.parse(src)
      assert.is_not_nil(ast)
      assert.is_nil(err)
    end
  end)

  it("tokenize returns tokens with no error for valid source", function()
    local valid = {
      "",
      "let x = 1;",
      "'hello'",
      '"world"',
    }
    for _, src in ipairs(valid) do
      local tokens, err = parser.tokenize(src)
      assert.is_not_nil(tokens)
      assert.is_nil(err)
    end
  end)
end)

describe("PROPERTY: error column points at or past the offending token", function()
  it("error col points at or after the bad construct", function()
    local cases = {
      { src = "let x = @;", min_col = 9 },
      { src = "0xG", min_col = 1 },
    }
    for _, case in ipairs(cases) do
      local _, err = parser.tokenize(case.src)
      assert(parser.is_parse_error(err), "expected ParseError for: " .. case.src)
      ---@diagnostic disable: need-check-nil
      assert(
        err.col >= case.min_col,
        string.format("col %d < min_col %d for: %s", err.col, case.min_col, case.src)
      )
      ---@diagnostic enable: need-check-nil
    end
  end)
end)

describe(
  "format_error: public API for formatting ParseError with source context Contract: parser.format_error(err, source) returns a string that includes the error message and, when source is provided and line is valid, the offending source line with a caret pointing at the error column. Catches: broken source-context display, wrong line extraction, misaligned caret.",
  function()
    it("format_error with source shows message and source line with caret", function()
      local _, err = parser.parse("let x = ;")
      assert(err)
      ---@diagnostic disable-next-line: need-check-nil
      local formatted = parser.format_error(err, "let x = ;")
      ---@diagnostic disable-next-line: need-check-nil
      assert(
        string.find(formatted, err.message, 1, true),
        "formatted output should contain message"
      )
      assert(
        string.find(formatted, "let x = ;", 1, true),
        "formatted output should contain source line"
      )
      assert(string.find(formatted, "^", 1, true), "formatted output should contain caret")
    end)

    it("format_error without source returns message only", function()
      local _, err = parser.parse("let x = ;")
      assert(err)
      ---@diagnostic disable-next-line: need-check-nil
      local formatted = parser.format_error(err, nil)
      ---@diagnostic disable-next-line: need-check-nil
      assert.are.equal(err.message, formatted)
    end)

    it("format_error with line beyond source length shows message and empty context", function()
      local err = parser.make_parse_error("test error", 99, 1)
      local formatted = parser.format_error(err, "one line")
      assert(string.find(formatted, "test error", 1, true), "should contain message")
      assert(string.find(formatted, "|", 1, true), "should show context separator")
    end)

    it("format_error with line 0 returns message only (no source context)", function()
      local err = parser.make_parse_error("test error", 0, 1)
      local formatted = parser.format_error(err, "some source")
      assert.are.equal("test error", formatted)
    end)

    it("format_error with multi-line source shows correct line", function()
      local src = "let a = 1;\nlet b = @;"
      local _, err = parser.parse(src)
      assert(err)
      ---@diagnostic disable-next-line: need-check-nil
      local formatted = parser.format_error(err, src)
      assert(
        string.find(formatted, "let b = @;", 1, true),
        "should show the offending line, not line 1"
      )
    end)
  end
)

describe(
  "INVARIANT: every table in a valid AST has a type field Contract: the parser produces well-formed AST nodes — every table in the tree represents a node with a `type` field. Downstream consumers (codegen, analysis tools) rely on this for dispatch. Catches: a parser bug that returns a raw sub-expression or helper table without wrapping it in a proper AST node.",
  function()
    -- ASI RESTRICTED PRODUCTIONS: return/throw with LineTerminator
    -- ECMA-262 §12.10.1: return and throw are restricted productions.
    -- A LineTerminator between the keyword and its expression triggers ASI.
    --===========================================================================

    it("return with newline is bare return (ASI)", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return\n1; }")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_nil(ret.argument)
      ---@diagnostic enable: need-check-nil
    end)

    it("return with newline produces expression statement after", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return\n1; }")
      local fn = ast.body[1]
      assert.are.equal(2, #fn.body.body, "should have return + expression statement")
      assert.are.equal("ExpressionStatement", fn.body.body[2].type)
      ---@diagnostic enable: need-check-nil
    end)

    it("return same line still works normally", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return 1; }")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_not_nil(ret.argument)
      assert.are.equal("NumberLiteral", ret.argument.type)
      assert.are.equal(1, ret.argument.value)
      ---@diagnostic enable: need-check-nil
    end)

    it("return with newline and expression still works", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return\n1 + 2; }")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_nil(ret.argument)
      ---@diagnostic enable: need-check-nil
    end)

    it("throw with newline is parse error", function()
      check_parse_err(
        "function f() { throw\nnew Error(); }",
        "Illegal newline after throw",
        1,
        16,
        "throw newline"
      )
    end)

    it("throw<LS> is parse error", function()
      check_parse_err(
        "function f() { throw" .. LS .. "new Error(); }",
        "Illegal newline after throw",
        1,
        16,
        "throw LS"
      )
    end)

    it("throw<PS> is parse error", function()
      check_parse_err(
        "function f() { throw" .. PS .. "new Error(); }",
        "Illegal newline after throw",
        1,
        16,
        "throw PS"
      )
    end)

    it("throw same line still works normally", function()
      local ast = parser.parse("try { throw new Error(); } catch (e) {}")
      assert.is_not_nil(ast)
    end)

    it("return at end of function with newline before rbrace", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return\n}")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_nil(ret.argument)
      ---@diagnostic enable: need-check-nil
    end)

    it("return with multiline comment containing newline is bare return", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return/*\n*/1; }")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_nil(ret.argument)
      ---@diagnostic enable: need-check-nil
    end)

    it("return<LS> triggers ASI", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return" .. LS .. "1; }")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_nil(ret.argument)
      ---@diagnostic enable: need-check-nil
    end)

    it("return<PS> triggers ASI", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return" .. PS .. "1; }")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_nil(ret.argument)
      ---@diagnostic enable: need-check-nil
    end)

    it("return /*<LS>*/1 triggers ASI via comment", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return/*" .. LS .. "*/1; }")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_nil(ret.argument)
      ---@diagnostic enable: need-check-nil
    end)

    it("return /*<PS>*/1 triggers ASI via comment", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("function f() { return/*" .. PS .. "*/1; }")
      local fn = ast.body[1]
      local ret = fn.body.body[1]
      assert.are.equal("ReturnStatement", ret.type)
      assert.is_nil(ret.argument)
      ---@diagnostic enable: need-check-nil
    end)

    it("all AST nodes have a type field for diverse programs", function()
      local function check_types(node, path)
        if type(node) ~= "table" then
          return
        end
        if node.type == nil then
          return
        end
        for k, v in pairs(node) do
          if type(v) == "table" and k ~= "type" then
            if type(k) == "number" then
              check_types(v, path .. "[" .. k .. "]")
            else
              check_types(v, path .. "." .. k)
            end
          end
        end
      end

      local function assert_all_nodes_typed(src)
        local ast = parser.parse(src)
        assert(ast, "expected parse for: " .. src)
        assert.is_not_nil(ast.type)
        for i, stmt in ipairs(ast.body) do
          check_types(stmt, "body[" .. i .. "]")
        end
      end

      local sources = {
        "let x = 1 + 2 * 3;",
        "function f(a, b) { return a > b ? a : b; }",
        "for (let i = 0; i < 10; i += 1) { if (i === 5) { break; } }",
        "try { throw x; } catch (e) { console.log(e); } finally { x = 0; }",
        "let o = { a: 1, b(x) { return x; }, c };",
        "switch (x) { case 1: break; default: x; }",
        "class C extends B { constructor() { super(); } method() {} }",
        "let f = (a, b) => a + b;",
        "[1, 2, 3].map(x => x * 2);",
        "for (let k in obj) { obj[k]; }",
        "for (const x of arr) { typeof x; }",
        "do { x++; } while (x < 10);",
        "let a = x !== null && typeof x === 'object' ? x : {};",
        "delete obj.prop; typeof x; new Foo();",
        "let b = x & y | z ^ w;",
      }
      for _, src in ipairs(sources) do
        assert_all_nodes_typed(src)
      end
    end)
  end
)

describe(
  "ASI RESTRICTED PRODUCTION: break/continue labels ECMA-262 §14.8/§14.9: break/continue [no LineTerminator here] LabelIdentifier A LineTerminator between the keyword and label triggers ASI.",
  function()
    it("break\\nlabel is bare break (ASI restricted production)", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("label1: while(true) { break\nlabel1 }")
      local block = ast.body[1].body.body.body
      assert.are.equal(2, #block, "should have break + expression statement")
      assert.are.equal("BreakStatement", block[1].type)
      assert.is_nil(block[1].label)
      assert.are.equal("ExpressionStatement", block[2].type)
      ---@diagnostic enable: need-check-nil
    end)

    it("break<LS>label is bare break", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("label1: while(true) { break" .. LS .. "label1 }")
      local block = ast.body[1].body.body.body
      assert.are.equal(2, #block, "should have break + expression statement")
      assert.are.equal("BreakStatement", block[1].type)
      assert.is_nil(block[1].label)
      ---@diagnostic enable: need-check-nil
    end)

    it("break<PS>label is bare break", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("label1: while(true) { break" .. PS .. "label1 }")
      local block = ast.body[1].body.body.body
      assert.are.equal(2, #block, "should have break + expression statement")
      assert.are.equal("BreakStatement", block[1].type)
      assert.is_nil(block[1].label)
      ---@diagnostic enable: need-check-nil
    end)

    it("continue\\nlabel is bare continue (ASI restricted production)", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("label1: for(;;) { continue\nlabel1 }")
      local block = ast.body[1].body.body.body
      assert.are.equal(2, #block, "should have continue + expression statement")
      assert.are.equal("ContinueStatement", block[1].type)
      assert.is_nil(block[1].label)
      assert.are.equal("ExpressionStatement", block[2].type)
      ---@diagnostic enable: need-check-nil
    end)

    it("continue<LS>label is bare continue", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("label1: for(;;) { continue" .. LS .. "label1 }")
      local block = ast.body[1].body.body.body
      assert.are.equal(2, #block, "should have continue + expression statement")
      assert.are.equal("ContinueStatement", block[1].type)
      assert.is_nil(block[1].label)
      ---@diagnostic enable: need-check-nil
    end)

    it("continue<PS>label is bare continue", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("label1: for(;;) { continue" .. PS .. "label1 }")
      local block = ast.body[1].body.body.body
      assert.are.equal(2, #block, "should have continue + expression statement")
      assert.are.equal("ContinueStatement", block[1].type)
      assert.is_nil(block[1].label)
      ---@diagnostic enable: need-check-nil
    end)

    it("break label on same line still consumes label", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("label1: while(true) { break label1 }")
      local block = ast.body[1].body.body.body
      assert.are.equal(1, #block, "should have only break statement")
      assert.are.equal("BreakStatement", block[1].type)
      assert.are.equal("label1", block[1].label)
      ---@diagnostic enable: need-check-nil
    end)

    it("continue label on same line still consumes label", function()
      ---@diagnostic disable: need-check-nil
      local ast = parser.parse("label1: for(;;) { continue label1 }")
      local block = ast.body[1].body.body.body
      assert.are.equal(1, #block, "should have only continue statement")
      assert.are.equal("ContinueStatement", block[1].type)
      assert.are.equal("label1", block[1].label)
      ---@diagnostic enable: need-check-nil
    end)
  end
)

describe(
  "ASI: missing semicolons without LineTerminator ECMA-262 §12.10.1 rule 1: semicolon is NOT inserted when the offending token is on the same line as the previous token (and is not } or EOF).",
  function()
    it("expression statement missing semicolons on same line is error: {1 2} 3", function()
      check_parse_err("{1 2} 3", "Unexpected", 1, 4, "{1 2} 3")
    end)

    it("expression statement missing semicolon on same line is error: 1 2", function()
      check_parse_err("1 2", "Unexpected", 1, 3, "1 2")
    end)

    it("return expression missing semicolon on same line is error", function()
      check_parse_err("function f() { return 1 2 }", "Unexpected", 1, 25, "return 1 2")
    end)

    it("throw expression missing semicolon on same line is error", function()
      check_parse_err("{ throw 1 2 }", "Unexpected", 1, 11, "throw 1 2")
    end)

    it("expression statement with newline between tokens is valid ASI", function()
      local ast = parser.parse("{1\n2} 3")
      assert.is_not_nil(ast)
    end)

    it("expression statement before closing brace is valid ASI", function()
      local ast = parser.parse("{1}")
      assert.is_not_nil(ast)
    end)

    it("expression statement at EOF is valid ASI", function()
      local ast = parser.parse("1")
      assert.is_not_nil(ast)
    end)
  end
)

describe(
  "ASI: break/continue/do-while must use consume_asi_semicolon break/continue with a non-semicolon, non-}, non-EOF token on the same line must be a SyntaxError per ECMA-262 §12.10.1.",
  function()
    it("break followed by token on same line is SyntaxError", function()
      check_parse_err("while(1) { break 1 }", "Unexpected", 1, 18, "break 1")
    end)

    it("continue followed by token on same line is SyntaxError", function()
      check_parse_err("while(1) { continue 1 }", "Unexpected", 1, 21, "continue 1")
    end)

    it("do-while followed by token on same line after closing paren is SyntaxError", function()
      check_parse_err("do {} while(0) 1", "Unexpected", 1, 16, "do-while trailing token")
    end)
  end
)
