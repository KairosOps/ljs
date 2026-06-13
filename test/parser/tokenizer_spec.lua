local P = require("test.helpers.parser")
local parser = require("ljs.parser")
local assert_tok, assert_tokenize_fail = P.assert_tok, P.assert_tokenize_fail

local LS = "\u{2028}"
local PS = "\u{2029}"

describe("LINE TERMINATORS: U+2028 (LS) and U+2029 (PS)", function()
  it("U+2028 (LS) increments line number", function()
    local tokens = parser.tokenize("1" .. LS .. "2")
    assert.are.equal(1, tokens[1].line)
    assert.are.equal(2, tokens[2].line)
  end)

  it("U+2029 (PS) increments line number", function()
    local tokens = parser.tokenize("1" .. PS .. "2")
    assert.are.equal(1, tokens[1].line)
    assert.are.equal(2, tokens[2].line)
  end)

  it("LS/PS between tokens does not error", function()
    local tokens = parser.tokenize("1" .. LS .. "+" .. PS .. "2")
    assert(tokens)
    assert.are.equal("Number", tokens[1].type)
    assert.are.equal("+", tokens[2].type)
    assert.are.equal("Number", tokens[3].type)
  end)

  it("LS/PS in string literals is allowed", function()
    local tokens = parser.tokenize('"a' .. LS .. 'b"')
    assert(tokens)
    assert.are.equal("String", tokens[1].type)
    local tokens2 = parser.tokenize("'a" .. PS .. "b'")
    assert(tokens2)
    assert.are.equal("String", tokens2[1].type)
  end)

  it("single-line comment stops at LS", function()
    local tokens = parser.tokenize("// comment" .. LS .. "42")
    assert(tokens)
    assert.are.equal("Number", tokens[1].type)
    assert.are.equal(42, tokens[1].value)
  end)

  it("single-line comment stops at PS", function()
    local tokens = parser.tokenize("// comment" .. PS .. "42")
    assert(tokens)
    assert.are.equal("Number", tokens[1].type)
    assert.are.equal(42, tokens[1].value)
  end)

  it("single-line comment stops at CR", function()
    local tokens = parser.tokenize("// comment\r42")
    assert(tokens)
    assert.are.equal("Number", tokens[1].type)
    assert.are.equal(42, tokens[1].value)
  end)

  it("multi-line comment containing LS increments line", function()
    local tokens = parser.tokenize("/*" .. LS .. "*/42")
    assert(tokens)
    assert.are.equal("Number", tokens[1].type)
    assert.are.equal(42, tokens[1].value)
    assert.are.equal(2, tokens[1].line)
  end)

  it("multi-line comment containing PS increments line", function()
    local tokens = parser.tokenize("/*" .. PS .. "*/42")
    assert(tokens)
    assert.are.equal("Number", tokens[1].type)
    assert.are.equal(42, tokens[1].value)
    assert.are.equal(2, tokens[1].line)
  end)
end)

describe("TOKENIZER TESTS", function()
  it("tokenize integer", function()
    assert_tok("42", 1, "Number", 42)
  end)

  it("tokenize float", function()
    assert_tok("3.14", 1, "Number", 3.14)
  end)

  it("tokenize zero", function()
    assert_tok("0", 1, "Number", 0)
  end)

  it("tokenize double-quoted string", function()
    assert_tok('"hello"', 1, "String", "hello")
  end)

  it("tokenize single-quoted string", function()
    assert_tok("'world'", 1, "String", "world")
  end)

  it("tokenize escape \\n", function()
    assert_tok('"a\\nb"', 1, "String", "a\nb")
  end)

  it("tokenize escape \\t", function()
    assert_tok('"a\\tb"', 1, "String", "a\tb")
  end)

  it("tokenize escape \\\\", function()
    assert_tok('"a\\\\b"', 1, "String", "a\\b")
  end)

  it('tokenize escape \\"', function()
    assert_tok('"a\\"b"', 1, "String", 'a"b')
  end)

  it("tokenize escape \\'", function()
    assert_tok("'a\\'b'", 1, "String", "a'b")
  end)

  it("tokenize escape \\0", function()
    assert_tok('"a\\0b"', 1, "String", "a" .. string.char(0) .. "b")
  end)

  it("tokenize legacy octal escape \\1", function()
    assert_tok('"\\1"', 1, "String", string.char(1))
  end)

  it("tokenize legacy octal escape \\7", function()
    assert_tok('"\\7"', 1, "String", string.char(7))
  end)

  it("tokenize legacy octal escape \\5 in context", function()
    assert_tok('"a\\5b"', 1, "String", "a" .. string.char(5) .. "b")
  end)

  it("tokenize legacy octal escape in single quotes", function()
    assert_tok("'\\1\\7'", 1, "String", string.char(1) .. string.char(7))
  end)

  it("tokenize legacy octal escape \\12 (two-digit)", function()
    assert_tok('"\\12"', 1, "String", string.char(10))
  end)

  it("tokenize legacy octal escape \\77 (two-digit max for 4-7)", function()
    assert_tok('"\\77"', 1, "String", string.char(63))
  end)

  it("tokenize legacy octal escape \\01 (two-digit starting 0)", function()
    assert_tok('"\\01"', 1, "String", string.char(1))
  end)

  it("tokenize legacy octal escape \\07 (two-digit starting 0)", function()
    assert_tok('"\\07"', 1, "String", string.char(7))
  end)

  it("tokenize legacy octal escape \\123 (three-digit)", function()
    assert_tok('"\\123"', 1, "String", string.char(83))
  end)

  it("tokenize legacy octal escape \\377 (max octal value 255)", function()
    assert_tok('"\\377"', 1, "String", string.char(255))
  end)

  it("tokenize legacy octal escape \\100 (three-digit starting 1)", function()
    assert_tok('"\\100"', 1, "String", string.char(64))
  end)

  it("tokenize legacy octal escape \\200 (three-digit starting 2)", function()
    assert_tok('"\\200"', 1, "String", string.char(128))
  end)

  it("tokenize legacy octal: \\0 alone is null", function()
    assert_tok('"\\0"', 1, "String", string.char(0))
  end)

  it("tokenize legacy octal: \\0x is null + literal x", function()
    assert_tok('"\\0x"', 1, "String", string.char(0) .. "x")
  end)

  it("tokenize legacy octal: \\08 is null + literal 8", function()
    assert_tok('"\\08"', 1, "String", string.char(0) .. "8")
  end)

  it("tokenize legacy octal: \\09 is null + literal 9", function()
    assert_tok('"\\09"', 1, "String", string.char(0) .. "9")
  end)

  it("tokenize NonOctalDecimalEscapeSequence \\8", function()
    assert_tok('"\\8"', 1, "String", "8")
  end)

  it("tokenize NonOctalDecimalEscapeSequence \\9", function()
    assert_tok('"\\9"', 1, "String", "9")
  end)

  it("tokenize legacy octal: \\078 is \\07 octal + literal 8", function()
    assert_tok('"\\078"', 1, "String", string.char(7) .. "8")
  end)

  it("tokenize legacy octal: \\400 is \\40 octal + literal 0", function()
    assert_tok('"\\400"', 1, "String", string.char(32) .. "0")
  end)

  it("tokenize legacy octal: \\077 is octal 63", function()
    assert_tok('"\\077"', 1, "String", string.char(63))
  end)

  it("tokenize legacy octal: \\00 is octal 0", function()
    assert_tok('"\\00"', 1, "String", string.char(0))
  end)

  it("tokenize legacy octal: \\000 is octal 0", function()
    assert_tok('"\\000"', 1, "String", string.char(0))
  end)

  it("tokenize escape \\xHH", function()
    assert_tok('"\\x41"', 1, "String", "A")
  end)

  it("tokenize escape \\xFF", function()
    assert_tok('"\\xFF"', 1, "String", string.char(255))
  end)

  it("tokenize escape \\uXXXX", function()
    assert_tok('"\\u0041"', 1, "String", "A")
  end)

  it("tokenize escape \\uXXXX multi-byte", function()
    assert_tok('"\\u00E9"', 1, "String", "\xC3\xA9")
  end)

  it("tokenize escape \\u{X...}", function()
    assert_tok('"\\u{41}"', 1, "String", "A")
  end)

  it("tokenize escape \\u{X...} emoji", function()
    assert_tok('"\\u{1F600}"', 1, "String", "\xF0\x9F\x98\x80")
  end)

  it("line continuation \\ + LF in double-quoted string", function()
    assert_tok('"use str\\\nict"', 1, "String", "use strict")
  end)

  it("line continuation \\ + LF in single-quoted string", function()
    assert_tok("'use str\\\nict'", 1, "String", "use strict")
  end)

  it("line continuation \\ + CR in string", function()
    assert_tok('"abc\\\rdef"', 1, "String", "abcdef")
  end)

  it("line continuation \\ + CRLF in string", function()
    assert_tok('"abc\\\r\ndef"', 1, "String", "abcdef")
  end)

  it("line continuation at start of string", function()
    assert_tok('"\\\nhello"', 1, "String", "hello")
  end)

  it("line continuation at end of string", function()
    assert_tok('"hello\\\n"', 1, "String", "hello")
  end)

  it("multiple line continuations", function()
    assert_tok('"a\\\nb\\\nc"', 1, "String", "abc")
  end)

  it("line continuation does not affect line tracking", function()
    local tokens, err = parser.tokenize('"\\\nx" + y')
    assert.is_not_nil(tokens)
    assert.are.equal("String", tokens[1].type, "first token type")
    assert.are.equal("x", tokens[1].value, "first token value")
    assert.are.equal(1, tokens[1].line, "string token line")
    assert.are.equal("+", tokens[2].type, "plus token type")
    assert.are.equal("Identifier", tokens[3].type, "y token type")
    assert.are.equal(2, tokens[3].line, "y token line after line continuation")
  end)

  it("tokenize true", function()
    assert_tok("true", 1, "Boolean", true)
  end)

  it("tokenize false", function()
    assert_tok("false", 1, "Boolean", false)
  end)

  it("tokenize null", function()
    local t = P.tok("null", 1)
    assert.are.equal("Null", t.type)
  end)

  it("tokenize undefined", function()
    local t = P.tok("undefined", 1)
    assert.are.equal("Undefined", t.type)
  end)

  it("tokenize simple identifier", function()
    assert_tok("x", 1, "Identifier", "x")
  end)

  it("tokenize identifier with underscore", function()
    assert_tok("my_var", 1, "Identifier", "my_var")
  end)

  it("tokenize identifier with numbers", function()
    assert_tok("x1", 1, "Identifier", "x1")
  end)

  it("tokenize $ identifier", function()
    assert_tok("$", 1, "Identifier", "$")
  end)

  it("tokenize $ prefix identifier", function()
    assert_tok("$x", 1, "Identifier", "$x")
  end)

  it("tokenize $ suffix identifier", function()
    assert_tok("x$", 1, "Identifier", "x$")
  end)

  it("tokenize $$ identifier", function()
    assert_tok("$$", 1, "Identifier", "$$")
  end)

  it("tokenize $DONOTEVALUATE identifier", function()
    assert_tok("$DONOTEVALUATE", 1, "Identifier", "$DONOTEVALUATE")
  end)

  it("tokenize keywords", function()
    local src = "let const function if else while do for of throw try catch finally return"
    assert_tok(src, 1, "let", "let")
    assert_tok(src, 2, "const", "const")
    assert_tok(src, 3, "function", "function")
    assert_tok(src, 4, "if", "if")
    assert_tok(src, 5, "else", "else")
    assert_tok(src, 6, "while", "while")
    assert_tok(src, 7, "do", "do")
    assert_tok(src, 8, "for", "for")
    assert_tok(src, 9, "of", "of")
    assert_tok(src, 10, "throw", "throw")
    assert_tok(src, 11, "try", "try")
    assert_tok(src, 12, "catch", "catch")
    assert_tok(src, 13, "finally", "finally")
    assert_tok(src, 14, "return", "return")
  end)

  it("tokenize == (loose equality)", function()
    local tokens = parser.tokenize("a == b")
    assert(tokens)
    assert_tok("a == b", 2, "==")
  end)

  it("tokenize != (loose inequality)", function()
    local tokens = parser.tokenize("a != b")
    assert(tokens)
    assert_tok("a != b", 2, "!=")
  end)

  it("tokenize operators", function()
    local src = "+ - * % === !== == != < > <= >= && || = ! ~ ++ -- += -= *= %= ** **="
    assert_tok(src, 1, "+")
    assert_tok(src, 2, "-")
    assert_tok(src, 3, "*")
    assert_tok(src, 4, "%")
    assert_tok(src, 5, "===")
    assert_tok(src, 6, "!==")
    assert_tok(src, 7, "==")
    assert_tok(src, 8, "!=")
    assert_tok(src, 9, "<")
    assert_tok(src, 10, ">")
    assert_tok(src, 11, "<=")
    assert_tok(src, 12, ">=")
    assert_tok(src, 13, "&&")
    assert_tok(src, 14, "||")
    assert_tok(src, 15, "=")
    assert_tok(src, 16, "!")
    assert_tok(src, 17, "~")
    assert_tok(src, 18, "++")
    assert_tok(src, 19, "--")
    assert_tok(src, 20, "+=")
    assert_tok(src, 21, "-=")
    assert_tok(src, 22, "*=")
    assert_tok(src, 23, "%=")
    assert_tok(src, 24, "**")
    assert_tok(src, 25, "**=")
  end)

  it("tokenize punctuation", function()
    local src = "( ) { } [ ] , ; : ."
    assert_tok(src, 1, "(")
    assert_tok(src, 2, ")")
    assert_tok(src, 3, "{")
    assert_tok(src, 4, "}")
    assert_tok(src, 5, "[")
    assert_tok(src, 6, "]")
    assert_tok(src, 7, ",")
    assert_tok(src, 8, ";")
    assert_tok(src, 9, ":")
    assert_tok(src, 10, ".")
  end)

  it("tokenize arrow operator", function()
    assert_tok("=>", 1, "=>")
  end)

  it("tokenize single-line comment", function()
    local t = P.tok("1 // comment\n2", 1)
    assert.are.equal("Number", t.type)
    assert.are.equal(1, t.value)
    local t2 = P.tok("1 // comment\n2", 2)
    assert.are.equal("Number", t2.type)
    assert.are.equal(2, t2.value)
  end)

  it("tokenize multi-line comment", function()
    local t = P.tok("1 /* comment */ 2", 1)
    assert.are.equal("Number", t.type)
    assert.are.equal(1, t.value)
    local t2 = P.tok("1 /* comment */ 2", 2)
    assert.are.equal("Number", t2.type)
    assert.are.equal(2, t2.value)
  end)

  it("tokenize error: unterminated string", function()
    assert_tokenize_fail('"hello', "Unterminated")
  end)

  it("tokenize error: unexpected character", function()
    assert_tokenize_fail("@", "Unexpected character")
  end)

  it("tokenize +++ maximal munch", function()
    local tokens = parser.tokenize("+++")
    assert(tokens)
    assert.are.equal("++", tokens[1].type)
    assert.are.equal("+", tokens[2].type)
  end)

  it("tokenize --- maximal munch", function()
    local tokens = parser.tokenize("---")
    assert(tokens)
    assert.are.equal("--", tokens[1].type)
    assert.are.equal("-", tokens[2].type)
  end)

  it("tokenize + + with space is not ++", function()
    local tokens = parser.tokenize("+ +")
    assert(tokens)
    assert.are.equal("+", tokens[1].type)
    assert.are.equal("+", tokens[2].type)
  end)

  it("tokenize - - with space is not --", function()
    local tokens = parser.tokenize("- -")
    assert(tokens)
    assert.are.equal("-", tokens[1].type)
    assert.are.equal("-", tokens[2].type)
  end)

  it("tokenize ++++ (two increments)", function()
    local tokens = parser.tokenize("++++")
    assert(tokens)
    assert.are.equal("++", tokens[1].type)
    assert.are.equal("++", tokens[2].type)
  end)

  it("tokenize ++ in context: x++ + y", function()
    assert_tok("x++ + y", 1, "Identifier")
    assert_tok("x++ + y", 2, "++")
    assert_tok("x++ + y", 3, "+")
    assert_tok("x++ + y", 4, "Identifier")
  end)

  it("tokenize += in context: x += 1", function()
    assert_tok("x += 1", 1, "Identifier")
    assert_tok("x += 1", 2, "+=")
    assert_tok("x += 1", 3, "Number")
  end)

  it("tokenize + = with space is not +=", function()
    local tokens = parser.tokenize("+ =")
    assert(tokens)
    assert.are.equal("+", tokens[1].type)
    assert.are.equal("=", tokens[2].type)
  end)

  it("tokenize * = with space is not *=", function()
    local tokens = parser.tokenize("* =")
    assert(tokens)
    assert.are.equal("*", tokens[1].type)
    assert.are.equal("=", tokens[2].type)
  end)

  it("tokenize +++= maximal munch: ++ +=", function()
    local tokens = parser.tokenize("+++=")
    assert(tokens)
    assert.are.equal("++", tokens[1].type)
    assert.are.equal("+=", tokens[2].type)
  end)

  it("tokenize ---= maximal munch: -- -=", function()
    local tokens = parser.tokenize("---=")
    assert(tokens)
    assert.are.equal("--", tokens[1].type)
    assert.are.equal("-=", tokens[2].type)
  end)

  it("tokenize ** (exponentiation)", function()
    local tokens = parser.tokenize("**")
    assert(tokens)
    assert.are.equal("**", tokens[1].type)
  end)

  it("tokenize **= (exponentiation assignment)", function()
    local tokens = parser.tokenize("**=")
    assert(tokens)
    assert.are.equal("**=", tokens[1].type)
  end)

  it("tokenize *** maximal munch: ** *", function()
    local tokens = parser.tokenize("***")
    assert(tokens)
    assert.are.equal("**", tokens[1].type)
    assert.are.equal("*", tokens[2].type)
  end)

  it("tokenize **** maximal munch: ** **", function()
    local tokens = parser.tokenize("****")
    assert(tokens)
    assert.are.equal("**", tokens[1].type)
    assert.are.equal("**", tokens[2].type)
  end)

  it("tokenize ***= maximal munch: ** *=", function()
    local tokens = parser.tokenize("***=")
    assert(tokens)
    assert.are.equal("**", tokens[1].type)
    assert.are.equal("*=", tokens[2].type)
  end)

  it("tokenize * * with space is not **", function()
    local tokens = parser.tokenize("* *")
    assert(tokens)
    assert.are.equal("*", tokens[1].type)
    assert.are.equal("*", tokens[2].type)
  end)

  it("tokenize ** = with space is not **=", function()
    local tokens = parser.tokenize("** =")
    assert(tokens)
    assert.are.equal("**", tokens[1].type)
    assert.are.equal("=", tokens[2].type)
  end)

  it("tokenize * *= maximal munch: * *=", function()
    local tokens = parser.tokenize("* *=")
    assert(tokens)
    assert.are.equal("*", tokens[1].type)
    assert.are.equal("*=", tokens[2].type)
  end)
end)

describe(
  "INVARIANT: tokenize() always returns a stream ending with EOF Contract: the parser assumes EOF-terminated streams (stream.eof() checks peek().type == TOKEN.EOF). If tokenize ever returns a stream without a trailing EOF, the parser could read past the array bounds. Catches: accidental removal of the EOF-emission logic at the end of tokenize().",
  function()
    it("invariant: tokenize always ends with EOF", function()
      local sources = {
        "",
        "42",
        "let x = 1;",
        "  \n  \t  ",
        "// comment\n",
        "a + b * c",
        "function f() { return 1; }",
        "1 + 2; 3 - 4;",
        '"hello"',
        "[]",
        "{}",
        "true false null undefined",
      }
      for _, src in ipairs(sources) do
        local tokens = parser.tokenize(src)
        assert(tokens)
        assert(tokens and #tokens > 0, "expected tokens for: " .. src)
        assert.are.equal("EOF", tokens[#tokens].type, "last token must be EOF for: " .. src)
      end
    end)
  end
)

describe(
  "INVARIANT: every token has valid line (>=1) and col (>=1) Contract: error messages in the parser use token.line and token.col. If positions are ever zero or nil, error messages become misleading. Catches: off-by-one bugs in the line/col tracking inside advance().",
  function()
    it("invariant: all tokens have valid positions", function()
      local sources = {
        "let x = 1;\nlet y = 2;",
        "/* comment */\nfoo",
        "  \n  \n  a",
        '"hello\\nworld"',
        "a + b\n* c",
      }
      for _, src in ipairs(sources) do
        local tokens = parser.tokenize(src)
        assert(tokens)
        if tokens then
          for i, t in ipairs(tokens) do
            assert(
              t.line >= 1,
              string.format("token %d has line=%s in: %s", i, tostring(t.line), src)
            )
            assert(t.col >= 1, string.format("token %d has col=%s in: %s", i, tostring(t.col), src))
          end
        end
      end
    end)
  end
)

describe(
  "String escape completeness: \r, \b, \f are defined in the tokenizer switch but never tested. If the escape table entries were removed or mistyped, strings with these chars would silently produce wrong values.",
  function()
    it("tokenize escape \\r", function()
      assert_tok('"a\\rb"', 1, "String", "a\rb")
    end)

    it("tokenize escape \\b", function()
      assert_tok('"a\\bb"', 1, "String", "a\bb")
    end)

    it("tokenize escape \\f", function()
      assert_tok('"a\\fb"', 1, "String", "a\fb")
    end)

    it("tokenize escape \\v", function()
      assert_tok('"a\\vb"', 1, "String", "a\vb")
    end)
  end
)

describe(
  "Unterminated multi-line comment: the tokenizer has a specific error path for /* without */. If this path breaks, the tokenizer might loop forever or silently produce wrong tokens.",
  function()
    it("tokenize error: unterminated multi-line comment", function()
      assert_tokenize_fail("/* never ends", "Unterminated")
    end)
  end
)

describe(
  "INVARIANT: token type determines value type Contract: the docstring says 'value is present for identifiers/keywords (string), numbers (number), booleans (true/false), strings (unescaped string). Absent for punctuation.'  Downstream consumers (parser, error messages) rely on this — a nil value where a string was expected, or a non-nil value where nil was expected, would cascade into obscure bugs. Catches: accidental addition of value to punctuation tokens, or removal of value from literal/identifier tokens.",
  function()
    it("invariant: token value type matches token type", function()
      local punctuation = {
        ["("] = true,
        [")"] = true,
        ["{"] = true,
        ["}"] = true,
        ["["] = true,
        ["]"] = true,
        [","] = true,
        [";"] = true,
        [":"] = true,
        ["."] = true,
        ["?"] = true,
        ["+"] = true,
        ["-"] = true,
        ["*"] = true,
        ["/"] = true,
        ["%"] = true,
        ["==="] = true,
        ["!=="] = true,
        ["=="] = true,
        ["!="] = true,
        ["<"] = true,
        [">"] = true,
        ["<="] = true,
        [">="] = true,
        ["&&"] = true,
        ["||"] = true,
        ["="] = true,
        ["!"] = true,
        ["~"] = true,
        ["=>"] = true,
        ["++"] = true,
        ["--"] = true,
        ["+="] = true,
        ["-="] = true,
        ["*="] = true,
        ["**="] = true,
        ["/="] = true,
        ["%="] = true,
        ["&"] = true,
        ["|"] = true,
        ["^"] = true,
        ["<<"] = true,
        [">>"] = true,
        [">>>"] = true,
        ["&="] = true,
        ["|="] = true,
        ["^="] = true,
        ["<<="] = true,
        [">>="] = true,
        [">>>="] = true,
      }

      local src = "+ - * % === !== == != < > <= >= && || = ! ~ => ++ -- += -= *= **= /= %= & | ^ << >> >>> &= |= ^= <<= >>= >>>="
        .. ' let x = 42; "hello" true false null undefined'
      local tokens = parser.tokenize(src)
      assert(tokens)
      for i, t in ipairs(tokens) do
        if t.type == "EOF" then
          assert.is_nil(t.value)
        elseif punctuation[t.type] then
          assert.is_nil(t.value)
        elseif t.type == "Number" then
          assert(
            type(t.value) == "number",
            string.format("Number token %d should have number value, got %s", i, type(t.value))
          )
        elseif t.type == "String" then
          assert(
            type(t.value) == "string",
            string.format("String token %d should have string value, got %s", i, type(t.value))
          )
        elseif t.type == "Boolean" then
          assert(
            type(t.value) == "boolean",
            string.format("Boolean token %d should have boolean value, got %s", i, type(t.value))
          )
        elseif t.type == "Identifier" then
          assert(
            type(t.value) == "string",
            string.format("Identifier token %d should have string value, got %s", i, type(t.value))
          )
        elseif t.type == "Null" or t.type == "Undefined" then
          assert.is_nil(t.value)
        end
      end
    end)
  end
)

describe(
  "INVARIANT: null and undefined tokens have value=nil but distinct types Contract: null and undefined are distinct token types ('Null' vs 'Undefined') even though both carry nil values. The parser uses the type to build different AST nodes (NullLiteral vs UndefinedLiteral). Catches: accidental unification of Null and Undefined types.",
  function()
    it("invariant: null and undefined produce distinct token types", function()
      local null_t = P.tok("null", 1)
      local undef_t = P.tok("undefined", 1)
      assert.are.equal("Null", null_t.type)
      assert.are.equal("Undefined", undef_t.type)
      assert(null_t.type ~= undef_t.type, "null and undefined must have distinct types")
    end)
  end
)

describe(
  "SCIENTIFIC NOTATION (EXPONENT) NUMBER LITERALS Spec: ES2026 §12.9.3 NumericLiteral → DecimalLiteral → ExponentPart ExponentPart :: ExponentIndicator SignedInteger ExponentIndicator :: one of e E SignedInteger :: [+/-] DecimalDigits",
  function()
    -- Basic exponent forms (lowercase e)
    it("tokenize scientific notation: 1e10", function()
      assert_tok("1e10", 1, "Number", 1e10)
    end)

    it("tokenize scientific notation: 1e0", function()
      assert_tok("1e0", 1, "Number", 1)
    end)

    it("tokenize scientific notation: 1e1", function()
      assert_tok("1e1", 1, "Number", 10)
    end)

    it("tokenize scientific notation: 1e+10", function()
      assert_tok("1e+10", 1, "Number", 1e10)
    end)

    it("tokenize scientific notation: 1e-10", function()
      assert_tok("1e-10", 1, "Number", 1e-10)
    end)

    -- Uppercase E
    it("tokenize scientific notation: 1E10", function()
      assert_tok("1E10", 1, "Number", 1E10)
    end)

    it("tokenize scientific notation: 1E+4", function()
      assert_tok("1E+4", 1, "Number", 1E4)
    end)

    it("tokenize scientific notation: 1E-2", function()
      assert_tok("1E-2", 1, "Number", 1E-2)
    end)

    -- Float with exponent (DecimalIntegerLiteral . DecimalDigits ExponentPart)
    it("tokenize scientific notation: 1.5e2", function()
      assert_tok("1.5e2", 1, "Number", 150)
    end)

    it("tokenize scientific notation: 1.5e-2", function()
      assert_tok("1.5e-2", 1, "Number", 0.015)
    end)

    it("tokenize scientific notation: 3.14e+0", function()
      assert_tok("3.14e+0", 1, "Number", 3.14)
    end)

    it("tokenize scientific notation: 0.5e3", function()
      assert_tok("0.5e3", 1, "Number", 500)
    end)

    it("tokenize scientific notation: 0.1e-1", function()
      assert_tok("0.1e-1", 1, "Number", 0.01)
    end)

    -- Large and small exponents
    it("tokenize scientific notation: 1e308", function()
      assert_tok("1e308", 1, "Number", 1e308)
    end)

    it("tokenize scientific notation: 1e-308", function()
      assert_tok("1e-308", 1, "Number", 1e-308)
    end)

    it("tokenize scientific notation: 9.99e99", function()
      assert_tok("9.99e99", 1, "Number", 9.99e99)
    end)

    -- Zero with exponent
    it("tokenize scientific notation: 0e10", function()
      assert_tok("0e10", 1, "Number", 0)
    end)

    it("tokenize scientific notation: 0e0", function()
      assert_tok("0e0", 1, "Number", 0)
    end)

    it("tokenize scientific notation: 0e+5", function()
      assert_tok("0e+5", 1, "Number", 0)
    end)

    it("tokenize scientific notation: 0e-5", function()
      assert_tok("0e-5", 1, "Number", 0)
    end)

    -- Multi-digit integer base
    it("tokenize scientific notation: 123e4", function()
      assert_tok("123e4", 1, "Number", 123e4)
    end)

    it("tokenize scientific notation: 999e1", function()
      assert_tok("999e1", 1, "Number", 9990)
    end)

    -- Multi-digit exponent
    it("tokenize scientific notation: 1e20", function()
      assert_tok("1e20", 1, "Number", 1e20)
    end)

    it("tokenize scientific notation: 1e+20", function()
      assert_tok("1e+20", 1, "Number", 1e20)
    end)

    it("tokenize scientific notation: 1e-20", function()
      assert_tok("1e-20", 1, "Number", 1e-20)
    end)

    -- Exponent in expression context (token boundary tests)
    it("tokenize scientific notation in expression: x + 1e10", function()
      assert_tok("x + 1e10", 1, "Identifier", "x")
      assert_tok("x + 1e10", 2, "+")
      assert_tok("x + 1e10", 3, "Number", 1e10)
    end)

    it("tokenize scientific notation in expression: 1e10 + 2e5", function()
      assert_tok("1e10 + 2e5", 1, "Number", 1e10)
      assert_tok("1e10 + 2e5", 2, "+")
      assert_tok("1e10 + 2e5", 3, "Number", 2e5)
    end)

    it("tokenize scientific notation followed by semicolon: 1e10;", function()
      assert_tok("1e10;", 1, "Number", 1e10)
      assert_tok("1e10;", 2, ";")
    end)

    it("tokenize scientific notation in parens: (1e10)", function()
      assert_tok("(1e10)", 1, "(")
      assert_tok("(1e10)", 2, "Number", 1e10)
      assert_tok("(1e10)", 3, ")")
    end)

    it("tokenize scientific notation as function arg: f(1e10)", function()
      assert_tok("f(1e10)", 1, "Identifier", "f")
      assert_tok("f(1e10)", 2, "(")
      assert_tok("f(1e10)", 3, "Number", 1e10)
      assert_tok("f(1e10)", 4, ")")
    end)

    -- NOT scientific notation: e/E as identifier or part of identifier
    it("tokenize: e10 is identifier, not exponent", function()
      assert_tok("e10", 1, "Identifier", "e10")
    end)

    it("tokenize: E10 is identifier, not exponent", function()
      assert_tok("E10", 1, "Identifier", "E10")
    end)

    it("tokenize: xe10 is identifier", function()
      assert_tok("xe10", 1, "Identifier", "xe10")
    end)

    it("tokenize: 1e is not a valid number (no exponent digits)", function()
      assert_tokenize_fail("1e", "number")
    end)

    it("tokenize: 1E is not a valid number (no exponent digits)", function()
      assert_tokenize_fail("1E", "number")
    end)

    it("tokenize: 1e+ is not a valid number (no exponent digits)", function()
      assert_tokenize_fail("1e+", "number")
    end)

    it("tokenize: 1e- is not a valid number (no exponent digits)", function()
      assert_tokenize_fail("1e-", "number")
    end)

    it("tokenize: 1e+x is not a valid number", function()
      assert_tokenize_fail("1e+x", "number")
    end)

    it("tokenize: 1.5e is not a valid number", function()
      assert_tokenize_fail("1.5e", "number")
    end)

    it("tokenize: 1.5e- is not a valid number", function()
      assert_tokenize_fail("1.5e-", "number")
    end)

    -- Exponent must have digits after e/E, even with sign
    -- Exponent must have digits after e/E (V8 rejects "1e;" as Invalid or unexpected token)
    it("tokenize: 1e; should fail (e with no exponent digits)", function()
      assert_tokenize_fail("1e;", "number")
    end)

    it("tokenize: 1e+; should fail (sign but no digits)", function()
      assert_tokenize_fail("1e+;", "number")
    end)

    it("tokenize: 1e-; should fail (sign but no digits)", function()
      assert_tokenize_fail("1e-;", "number")
    end)

    -- Exponent with decimal in exponent is NOT valid (e.g. 1e1.5)
    -- .5 as a standalone number literal is not supported (numbers must start
    -- with a digit), so the dot becomes a punctuation token.
    it("tokenize: 1e1.5 should parse as 1e1 number then .5 decimal-leading number", function()
      assert_tok("1e1.5", 1, "Number", 10)
      assert_tok("1e1.5", 2, "Number", 0.5)
    end)

    -- Multiple exponent indicators is invalid
    it("tokenize: 1e1e2 should parse as 1e1 then identifier e2", function()
      assert_tok("1e1e2", 1, "Number", 1e1)
      assert_tok("1e1e2", 2, "Identifier", "e2")
    end)

    -- Exponent on zero-fraction: "0.0e5"
    it("tokenize scientific notation: 0.0e5", function()
      assert_tok("0.0e5", 1, "Number", 0)
    end)

    -- Negative number is NOT a literal; it's unary minus + number
    -- This tests that the tokenizer doesn't try to handle -e as exponent
    it("tokenize: -1e10 is unary minus then number", function()
      assert_tok("-1e10", 1, "-")
      assert_tok("-1e10", 2, "Number", 1e10)
    end)

    -- Scientific notation value type invariant
    it("invariant: scientific notation token has number value", function()
      local t = P.tok("1e10", 1)
      assert.are.equal("Number", t.type)
      assert.are.equal("number", type(t.value))
    end)

    -- EOF invariant with scientific notation
    it("invariant: scientific notation tokenize ends with EOF", function()
      local tokens = parser.tokenize("1e10")
      assert(tokens)
      assert.are.equal("EOF", tokens[#tokens].type)
    end)

    -- Position tracking: exponent chars should advance column correctly
    it("invariant: scientific notation token has valid position", function()
      local t = P.tok("  1e10", 1)
      assert(t.line >= 1)
      assert(t.col >= 1)
      assert.are.equal(3, t.col)
    end)

    -- Hex literal should NOT get exponent (hex digits include e, so 0xFFe10 is hex 0xFFE10)
    it("tokenize: 0xFFe10 is hex number, not exponent", function()
      assert_tok("0xFFe10", 1, "Number", 1048080)
    end)
  end
)

describe(
  "UNICODE ESCAPE SEQUENCES IN IDENTIFIERS ECMA-262: IdentifierStart ::= IdentifierStartChar |  UnicodeEscapeSequence IdentifierPart ::= IdentifierPartChar |  UnicodeEscapeSequence",
  function()
    it("tokenize: \\u0066 resolves to identifier 'f'", function()
      assert_tok("\\u0066", 1, "Identifier", "f")
    end)

    it("tokenize: escaped identifier has escaped flag", function()
      local t = P.tok("\\u0066", 1)
      assert.are.equal("Identifier", t.type)
      assert.are.equal("f", t.value)
      assert.are.equal(true, t.escaped)
    end)

    it("tokenize: non-escaped identifier has no escaped flag", function()
      local t = P.tok("foo", 1)
      assert.are.equal("Identifier", t.type)
      assert.are.equal("foo", t.value)
      assert.are.equal(nil, t.escaped)
    end)

    it("tokenize: \\u{66} brace form resolves to identifier 'f'", function()
      assert_tok("\\u{66}", 1, "Identifier", "f")
    end)

    it("tokenize: mixed escaped+literal \\u0066oo resolves to 'foo'", function()
      assert_tok("\\u0066oo", 1, "Identifier", "foo")
    end)

    it("tokenize: \\u0069n (escaped 'in') is Identifier not keyword", function()
      local t = P.tok("\\u0069n", 1)
      assert.are.equal("Identifier", t.type)
      assert.are.equal("in", t.value)
      assert.are.equal(true, t.escaped)
    end)

    it("tokenize: fully escaped \\u{69}\\u{6e} resolves to 'in'", function()
      local t = P.tok("\\u{69}\\u{6e}", 1)
      assert.are.equal("Identifier", t.type)
      assert.are.equal("in", t.value)
      assert.are.equal(true, t.escaped)
    end)

    it("tokenize: invalid \\u escape in identifier", function()
      assert_tokenize_fail("var \\u006Z;", "unicode")
    end)

    it("tokenize: incomplete \\u escape in identifier", function()
      assert_tokenize_fail("var \\u00;", "unicode")
    end)
  end
)

describe(
  "UNICODE WHITESPACE (ECMA-262 §12 WhiteSpace) ECMA-262 defines WhiteSpace as: TAB, VT, FF, ZWNBSP (U+FEFF), and any code point in Unicode category Zs (Space_Separator). U+180E (Mongolian Vowel Separator) was reclassified from Cf to Zs in Unicode 6.3.",
  function()
    it("tokenize: U+180E (Mongolian Vowel Separator) as whitespace in comment", function()
      local tokens = parser.tokenize("//\xE1\xA0\x8E\n42")
      assert(tokens)
      assert.are.equal("Number", tokens[1].type)
      assert.are.equal(42, tokens[1].value)
    end)

    it("tokenize: U+180E as whitespace between tokens", function()
      local tokens = parser.tokenize("var\xE1\xA0\x8Ex = 1")
      assert(tokens)
      assert.are.equal("var", tokens[1].type)
      assert.are.equal("Identifier", tokens[2].type)
      assert.are.equal("x", tokens[2].value)
    end)

    it("tokenize: U+00A0 (NO-BREAK SPACE) as whitespace", function()
      local tokens = parser.tokenize("a\xC2\xA0+ b")
      assert(tokens)
      assert.are.equal("Identifier", tokens[1].type)
      assert.are.equal("a", tokens[1].value)
      assert.are.equal("+", tokens[2].type)
    end)

    it("tokenize: U+FEFF (BOM/ZWNBSP) as whitespace", function()
      local tokens = parser.tokenize("\xEF\xBB\xBFvar x = 1")
      assert(tokens)
      assert.are.equal("var", tokens[1].type)
    end)

    it("tokenize: U+3000 (IDEOGRAPHIC SPACE) as whitespace", function()
      local tokens = parser.tokenize("x\xE3\x80\x80= 1")
      assert(tokens)
      assert.are.equal("Identifier", tokens[1].type)
      assert.are.equal("x", tokens[1].value)
      assert.are.equal("=", tokens[2].type)
    end)

    it("tokenize: U+2009 (THIN SPACE) as whitespace", function()
      local tokens = parser.tokenize("1\xE2\x80\x89+ 2")
      assert(tokens)
      assert.are.equal("Number", tokens[1].type)
      assert.are.equal("+", tokens[2].type)
    end)

    it("tokenize: multiple Unicode whitespace characters", function()
      local tokens = parser.tokenize("\xEF\xBB\xBF\xC2\xA0\xE1\xA0\x8E42")
      assert(tokens)
      assert.are.equal("Number", tokens[1].type)
      assert.are.equal(42, tokens[1].value)
    end)
  end
)

describe(
  "OCTAL INTEGER LITERALS (0o/0O) ECMA-262 §12.9 OctalIntegerLiteral :: 0o OctalDigits | 0O OctalDigits",
  function()
    it("tokenize octal: 0o10 -> 8", function()
      assert_tok("0o10", 1, "Number", 8)
    end)

    it("tokenize octal: 0O10 -> 8", function()
      assert_tok("0O10", 1, "Number", 8)
    end)

    it("tokenize octal: 0o0 -> 0", function()
      assert_tok("0o0", 1, "Number", 0)
    end)

    it("tokenize octal: 0o7 -> 7", function()
      assert_tok("0o7", 1, "Number", 7)
    end)

    it("tokenize octal: 0o777 -> 511", function()
      assert_tok("0o777", 1, "Number", 511)
    end)

    it("tokenize octal in expression: x + 0o10", function()
      assert_tok("x + 0o10", 1, "Identifier", "x")
      assert_tok("x + 0o10", 2, "+")
      assert_tok("x + 0o10", 3, "Number", 8)
    end)

    it("tokenize octal error: 0o (no digits)", function()
      assert_tokenize_fail("0o", "octal")
    end)

    it("tokenize octal error: 0o89 (invalid octal digit)", function()
      assert_tokenize_fail("0o89", "octal")
    end)

    it("tokenize octal error: 0o8 (invalid octal digit)", function()
      assert_tokenize_fail("0o8", "octal")
    end)
  end
)

describe(
  "BINARY INTEGER LITERALS (0b/0B) ECMA-262 §12.9 BinaryIntegerLiteral :: 0b BinaryDigits | 0B BinaryDigits",
  function()
    it("tokenize binary: 0b10 -> 2", function()
      assert_tok("0b10", 1, "Number", 2)
    end)

    it("tokenize binary: 0B10 -> 2", function()
      assert_tok("0B10", 1, "Number", 2)
    end)

    it("tokenize binary: 0b0 -> 0", function()
      assert_tok("0b0", 1, "Number", 0)
    end)

    it("tokenize binary: 0b1 -> 1", function()
      assert_tok("0b1", 1, "Number", 1)
    end)

    it("tokenize binary: 0b11111111 -> 255", function()
      assert_tok("0b11111111", 1, "Number", 255)
    end)

    it("tokenize binary in expression: x + 0b10", function()
      assert_tok("x + 0b10", 1, "Identifier", "x")
      assert_tok("x + 0b10", 2, "+")
      assert_tok("x + 0b10", 3, "Number", 2)
    end)

    it("tokenize binary error: 0b (no digits)", function()
      assert_tokenize_fail("0b", "binary")
    end)

    it("tokenize binary error: 0b2 (invalid binary digit)", function()
      assert_tokenize_fail("0b2", "binary")
    end)
  end
)

describe(
  "LEGACY OCTAL INTEGER LITERALS ECMA-262 §12.9 LegacyOctalIntegerLiteral :: 0 OctalDigit | LegacyOctalIntegerLiteral OctalDigit",
  function()
    it("tokenize legacy octal: 010 -> 8", function()
      assert_tok("010", 1, "Number", 8)
    end)

    it("tokenize legacy octal: 07 -> 7", function()
      assert_tok("07", 1, "Number", 7)
    end)

    it("tokenize legacy octal: 0123 -> 83", function()
      assert_tok("0123", 1, "Number", 83)
    end)

    it("tokenize legacy octal: 00 -> 0", function()
      assert_tok("00", 1, "Number", 0)
    end)

    it("tokenize legacy octal: 0007 -> 7", function()
      assert_tok("0007", 1, "Number", 7)
    end)
  end
)

describe(
  "NON-OCTAL DECIMAL (0 followed by 8/9) ECMA-262 §12.9 NonOctalDecimalIntegerLiteral",
  function()
    it("tokenize non-octal decimal: 09 -> 9", function()
      assert_tok("09", 1, "Number", 9)
    end)

    it("tokenize non-octal decimal: 089 -> 89", function()
      assert_tok("089", 1, "Number", 89)
    end)

    it("tokenize non-octal decimal: 08 -> 8", function()
      assert_tok("08", 1, "Number", 8)
    end)
  end
)

describe(
  "NUMERIC LITERAL REGRESSION — existing decimal/hex/scientific still work after octal/binary/legacy changes.",
  function()
    it("regression: 42 still decimal", function()
      assert_tok("42", 1, "Number", 42)
    end)

    it("regression: 3.14 still float", function()
      assert_tok("3.14", 1, "Number", 3.14)
    end)

    it("regression: 0 still zero", function()
      assert_tok("0", 1, "Number", 0)
    end)

    it("regression: 0x10 still hex 16", function()
      assert_tok("0x10", 1, "Number", 16)
    end)

    it("regression: 0XFF still hex 255", function()
      assert_tok("0XFF", 1, "Number", 255)
    end)

    it("regression: 1e10 still scientific", function()
      assert_tok("1e10", 1, "Number", 1e10)
    end)

    it("regression: 0.5 still decimal", function()
      assert_tok("0.5", 1, "Number", 0.5)
    end)

    it("regression: 0e5 still zero", function()
      assert_tok("0e5", 1, "Number", 0)
    end)

    it("legacy octal with fraction: 010.5 is octal 8 then .5 decimal-leading number", function()
      assert_tok("010.5", 1, "Number", 8)
      assert_tok("010.5", 2, "Number", 0.5)
    end)

    it("legacy octal with exponent: 010e5 is octal 8 then identifier e5", function()
      assert_tok("010e5", 1, "Number", 8)
      assert_tok("010e5", 2, "Identifier", "e5")
    end)

    it("zero with exponent after leading 0: 00e5 is 0 then identifier e5", function()
      assert_tok("00e5", 1, "Number", 0)
      assert_tok("00e5", 2, "Identifier", "e5")
    end)

    it("non-octal decimal with fraction: 08.5 is decimal 8.5", function()
      assert_tok("08.5", 1, "Number", 8.5)
    end)

    it("zero with fraction: 0.5 is decimal", function()
      assert_tok("0.5", 1, "Number", 0.5)
    end)
  end
)

describe("REGULAR EXPRESSION LITERALS (ECMA-262 S12.9.5) RegularExpressionLiteral", function()
  it("tokenize simple regex: /./", function()
    local tokens = parser.tokenize("/./")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)
    assert.are.equal(".", tokens[1].value)
    assert.are.equal("", tokens[1].flags)
  end)

  it("tokenize regex with flags: /abc/gi", function()
    local tokens = parser.tokenize("/abc/gi")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)
    assert.are.equal("abc", tokens[1].value)
    assert.are.equal("gi", tokens[1].flags)
  end)

  it("tokenize regex with character class: /[a-z]/", function()
    local tokens = parser.tokenize("/[a-z]/")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)
    assert.are.equal("[a-z]", tokens[1].value)
    assert.are.equal("", tokens[1].flags)
  end)

  it("tokenize regex disambiguation: /x/ is regex, a/b is division", function()
    local tokens = parser.tokenize("/x/")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)

    local tokens2 = parser.tokenize("a/b")
    assert(tokens2)
    assert.are.equal("Identifier", tokens2[1].type)
    assert.are.equal("/", tokens2[2].type)
    assert.are.equal("Identifier", tokens2[3].type)
  end)

  it("tokenize regex after value-producing token is division: 1/x/", function()
    local tokens = parser.tokenize("1/x/")
    assert(tokens)
    assert.are.equal("Number", tokens[1].type)
    assert.are.equal("/", tokens[2].type)
  end)

  it("tokenize regex after operator: +/x/", function()
    local tokens = parser.tokenize("+/x/")
    assert(tokens)
    assert.are.equal("+", tokens[1].type)
    assert.are.equal("Regex", tokens[2].type)
  end)

  it("tokenize regex after semicolon: ;/x/", function()
    local tokens = parser.tokenize(";/x/")
    assert(tokens)
    assert.are.equal(";", tokens[1].type)
    assert.are.equal("Regex", tokens[2].type)
  end)

  it("tokenize regex after return: return /x/", function()
    local tokens = parser.tokenize("return /x/")
    assert(tokens)
    assert.are.equal("return", tokens[1].type)
    assert.are.equal("Regex", tokens[2].type)
  end)

  it("tokenize regex with escaped slash: /\\//", function()
    local tokens = parser.tokenize("/\\//")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)
    assert.are.equal("\\/", tokens[1].value)
  end)

  it("tokenize regex with escaped backslash: /\\\\/", function()
    local tokens = parser.tokenize("/\\\\/")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)
    assert.are.equal("\\\\", tokens[1].value)
  end)

  it("tokenize error: unterminated regex", function()
    assert_tokenize_fail("/abc", "Unterminated")
  end)

  it("tokenize error: unterminated regex with unclosed class", function()
    assert_tokenize_fail("/[abc", "Unterminated")
  end)

  it("tokenize error: invalid regex flags", function()
    assert_tokenize_fail("/abc/xx", "Invalid")
  end)

  it("tokenize regex with newline in pattern is error", function()
    assert_tokenize_fail("/ab\nc/", "Unterminated")
  end)

  it("tokenize regex empty non-capturing group: /(?:)/", function()
    local tokens = parser.tokenize("/(?:)/")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)
    assert.are.equal("(?:)", tokens[1].value)
  end)

  it("tokenize regex after case keyword", function()
    local tokens = parser.tokenize("case /x/:")
    assert(tokens)
    assert.are.equal("case", tokens[1].type)
    assert.are.equal("Regex", tokens[2].type)
    assert.are.equal("x", tokens[2].value)
    assert.are.equal(":", tokens[3].type)
  end)

  it("tokenize regex with multiple character classes: /[a-z][0-9]/", function()
    local tokens = parser.tokenize("/[a-z][0-9]/")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)
    assert.are.equal("[a-z][0-9]", tokens[1].value)
  end)

  it("tokenize regex in object value position", function()
    local tokens = parser.tokenize("({a: /x/})")
    assert(tokens)
    assert.are.equal("(", tokens[1].type)
    assert.are.equal("{", tokens[2].type)
    assert.are.equal("Identifier", tokens[3].type)
    assert.are.equal(":", tokens[4].type)
    assert.are.equal("Regex", tokens[5].type)
    assert.are.equal("x", tokens[5].value)
  end)

  it("tokenize 2/2 produces Number SLASH Number (not regex)", function()
    assert_tok("2/2", 1, "Number", 2)
    assert_tok("2/2", 2, "/")
    assert_tok("2/2", 3, "Number", 2)
  end)

  it('tokenize "a"/x/ produces String SLASH Identifier', function()
    assert_tok('"a"/x/', 1, "String", "a")
    assert_tok('"a"/x/', 2, "/")
    assert_tok('"a"/x/', 3, "Identifier", "x")
  end)

  it("tokenize regex token reports position of opening /", function()
    local tokens = parser.tokenize("  /abc/")
    assert(tokens)
    assert.are.equal("Regex", tokens[1].type)
    assert.are.equal(3, tokens[1].col, "regex col should point to opening /")
    assert.are.equal(1, tokens[1].line)
  end)
end)

describe("DECIMAL-LEADING NUMBER LITERALS (.9, .5e2)", function()
  it(".9 produces Number with value 0.9", function()
    assert_tok(".9", 1, "Number", 0.9)
  end)

  it(".0 produces Number with value 0", function()
    assert_tok(".0", 1, "Number", 0)
  end)

  it(".123 produces Number with value 0.123", function()
    assert_tok(".123", 1, "Number", 0.123)
  end)

  it(".5e2 produces Number with value 50", function()
    assert_tok(".5e2", 1, "Number", 50)
  end)

  it(".5e+2 produces Number with value 50", function()
    assert_tok(".5e+2", 1, "Number", 50)
  end)

  it(".9e-2 produces Number with value 0.009", function()
    assert_tok(".9e-2", 1, "Number", 0.009)
  end)

  it(".0e0 produces Number with value 0", function()
    assert_tok(".0e0", 1, "Number", 0)
  end)

  it("reports correct position (col points to leading dot)", function()
    local tokens = parser.tokenize("  .9")
    assert(tokens)
    assert.are.equal("Number", tokens[1].type)
    assert.are.equal(0.9, tokens[1].value)
    assert.are.equal(3, tokens[1].col)
    assert.are.equal(1, tokens[1].line)
  end)

  it(".e9 tokenizes as DOT + Identifier (not a Number)", function()
    local tokens = parser.tokenize(".e9")
    assert(tokens)
    assert.are.equal(".", tokens[1].type)
    assert.are.equal("Identifier", tokens[2].type)
    assert.are.equal("e9", tokens[2].value)
  end)

  it("?.9 produces QUESTION + Number(0.9) (not optional chain)", function()
    local tokens = parser.tokenize("?.9")
    assert(tokens)
    assert.are.equal("?", tokens[1].type)
    assert.are.equal("Number", tokens[2].type)
    assert.are.equal(0.9, tokens[2].value)
  end)

  it("... still tokenizes as ELLIPSIS (not affected)", function()
    local tokens = parser.tokenize("...")
    assert(tokens)
    assert.are.equal("...", tokens[1].type)
  end)
end)

describe(
  "REGEX FLAG VALIDATION (ECMA-262 S22.2.3.3) Flags are case-sensitive per S22.2.3.3 step 5: only lowercase d, g, i, m, s, u, v, y are valid.",
  function()
    it("tokenize error: uppercase flag G is invalid", function()
      assert_tokenize_fail("/abc/G", "Invalid regular expression flags")
    end)

    it("tokenize error: uppercase flag I is invalid", function()
      assert_tokenize_fail("/abc/I", "Invalid regular expression flags")
    end)

    it("tokenize error: mixed valid/invalid flag", function()
      assert_tokenize_fail("/abc/gX", "Invalid regular expression flags")
    end)

    it("tokenize lowercase flags are valid: /abc/gi", function()
      local tokens = parser.tokenize("/abc/gi")
      assert(tokens)
      assert.are.equal("Regex", tokens[1].type)
      assert.are.equal("gi", tokens[1].flags)
    end)
  end
)
