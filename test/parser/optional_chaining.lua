local T = require("test.ljs_test")
local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local test, assert_eq, assert_table_eq = T.test, T.assert_eq, T.assert_table_eq
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail
local assert_tok = P.assert_tok

-- ============================================================================
-- TOKENIZER TESTS
-- ============================================================================

test("tokenize ?. as OPTIONAL_CHAIN", function()
  assert_tok("a?.b", 2, "?.")
end)

test("tokenize a?.b produces correct token sequence", function()
  assert_tok("a?.b", 1, "Identifier", "a")
  assert_tok("a?.b", 2, "?.")
  assert_tok("a?.b", 3, "Identifier", "b")
end)

test("tokenize ?? still produces NULLISH (not broken by ?.)", function()
  assert_tok("a ?? b", 2, "??")
end)

test("tokenize ? alone still produces QUESTION", function()
  assert_tok("a ? b : c", 2, "?")
end)

test("tokenize ?.5 produces QUESTION + DOT + NUMBER (disambiguation)", function()
  assert_tok("?.5", 1, "?")
  assert_tok("?.5", 2, ".")
  assert_tok("?.5", 3, "Number", 5)
end)

test("tokenize a?.[0] produces correct sequence", function()
  assert_tok("a?.[0]", 1, "Identifier", "a")
  assert_tok("a?.[0]", 2, "?.")
  assert_tok("a?.[0]", 3, "[")
  assert_tok("a?.[0]", 4, "Number", 0)
  assert_tok("a?.[0]", 5, "]")
end)

test("tokenize a?.() produces correct sequence", function()
  assert_tok("a?.()", 1, "Identifier", "a")
  assert_tok("a?.()", 2, "?.")
  assert_tok("a?.()", 3, "(")
  assert_tok("a?.()", 4, ")")
end)

-- ============================================================================
-- PARSER TESTS
-- ============================================================================

test("parse a?.b as ChainExpression", function()
  assert_parse_ok("a?.b;", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-member", property = A.id("b"), computed = false },
      },
    }),
  })
end)

test("parse a?.[0] as ChainExpression with computed member", function()
  assert_parse_ok("a?.[0];", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-member", property = A.num(0), computed = true },
      },
    }),
  })
end)

test("parse a?.() as ChainExpression with optional call", function()
  assert_parse_ok("a?.();", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-call", arguments = {} },
      },
    }),
  })
end)

test("parse a?.b?.c as chained optional members", function()
  assert_parse_ok("a?.b?.c;", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-member", property = A.id("b"), computed = false },
        { kind = "optional-member", property = A.id("c"), computed = false },
      },
    }),
  })
end)

test("parse a?.b.c as optional then non-optional chain", function()
  assert_parse_ok("a?.b.c;", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-member", property = A.id("b"), computed = false },
        { kind = "member", property = A.id("c"), computed = false },
      },
    }),
  })
end)

test("parse a?.b() as optional member then call", function()
  assert_parse_ok("a?.b();", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-member", property = A.id("b"), computed = false },
        { kind = "call", arguments = {} },
      },
    }),
  })
end)

test("parse a?.b.c() as chain with trailing member call", function()
  assert_parse_ok("a?.b.c();", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-member", property = A.id("b"), computed = false },
        { kind = "member", property = A.id("c"), computed = false },
        { kind = "call", arguments = {} },
      },
    }),
  })
end)

test("parse a?.b?.c.d() as complex mixed chain", function()
  assert_parse_ok("a?.b?.c.d();", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-member", property = A.id("b"), computed = false },
        { kind = "optional-member", property = A.id("c"), computed = false },
        { kind = "member", property = A.id("d"), computed = false },
        { kind = "call", arguments = {} },
      },
    }),
  })
end)

test("parse null?.x as ChainExpression with null base", function()
  assert_parse_ok("null?.x;", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.null(),
      chain = {
        { kind = "optional-member", property = A.id("x"), computed = false },
      },
    }),
  })
end)

test("parse a?.b + c stops chain before +", function()
  assert_parse_ok("a?.b + c;", {
    A.expr_stmt(
      A.bin("+", {
        type = "ChainExpression",
        expression = A.id("a"),
        chain = {
          { kind = "optional-member", property = A.id("b"), computed = false },
        },
      }, A.id("c"))
    ),
  })
end)

test("parse a?.b(arg) as optional member with call args", function()
  assert_parse_ok("a?.b(arg);", {
    A.expr_stmt({
      type = "ChainExpression",
      expression = A.id("a"),
      chain = {
        { kind = "optional-member", property = A.id("b"), computed = false },
        { kind = "call", arguments = { A.id("arg") } },
      },
    }),
  })
end)

test("parse (a?.b).c as ChainExpression inside MemberExpression", function()
  assert_parse_ok("(a?.b).c;", {
    A.expr_stmt(
      A.member(
        {
          type = "ChainExpression",
          expression = A.id("a"),
          chain = {
            { kind = "optional-member", property = A.id("b"), computed = false },
          },
        },
        A.id("c")
      )
    ),
  })
end)
