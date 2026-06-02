local T = require("test.ljs_test")
local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local test, assert_table_eq = T.test, T.assert_table_eq
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail

test("parse let declaration", function()
  assert_parse_ok("let x = 1;", {
    A.var_decl("let", { A.declarator(A.id("x"), A.num(1)) }),
  })
end)

test("parse const declaration", function()
  assert_parse_ok("const y = 2;", {
    A.var_decl("const", { A.declarator(A.id("y"), A.num(2)) }),
  })
end)

test("parse var declaration preserves kind", function()
  assert_parse_ok("var z = 3;", {
    A.var_decl("var", { A.declarator(A.id("z"), A.num(3)) }),
  })
end)

test("parse multiple declarators", function()
  assert_parse_ok("let a = 1, b = 2;", {
    A.var_decl("let", {
      A.declarator(A.id("a"), A.num(1)),
      A.declarator(A.id("b"), A.num(2)),
    }),
  })
end)

test("parse variable without initializer", function()
  assert_parse_ok("let x;", {
    A.var_decl("let", { A.declarator(A.id("x")) }),
  })
end)

test("parse function declaration", function()
  assert_parse_ok("function add(a, b) { return a + b; }", {
    A.func(
      "add",
      A.ids("a", "b"),
      A.block({
        A.ret(A.bin("+", A.id("a"), A.id("b"))),
      })
    ),
  })
end)

test("parse if/else", function()
  assert_parse_ok("if (x) { y; } else { z; }", {
    A.if_(A.id("x"), A.block({ A.expr_stmt(A.id("y")) }), A.block({ A.expr_stmt(A.id("z")) })),
  })
end)

test("parse while", function()
  assert_parse_ok("while (x) { y; }", {
    A.while_(A.id("x"), A.block({ A.expr_stmt(A.id("y")) })),
  })
end)

test("parse empty source produces empty Program", function()
  local ast = P.parser.parse("")
  assert_table_eq(ast, A.program({}))
end)

test("parse whitespace-only source produces empty Program", function()
  local ast = P.parser.parse("   \n  \t  \n  ")
  assert_table_eq(ast, A.program({}))
end)

test("parse var multi-declarator preserves kind", function()
  assert_parse_ok("var a, b = 2;", {
    A.var_decl("var", {
      A.declarator(A.id("a")),
      A.declarator(A.id("b"), A.num(2)),
    }),
  })
end)

-- ============================================================================
-- UNICODE ESCAPE SEQUENCES IN IDENTIFIERS
-- ECMA-262: Identifier ::= IdentifierName but not ReservedWord
-- Escaped reserved words cannot be used as identifiers.
-- ============================================================================

test("var with escaped non-keyword \\u0066 resolves to 'f'", function()
  assert_parse_ok("var \\u0066 = 1;", {
    A.var_decl("var", { A.declarator(A.id("f"), A.num(1)) }),
  })
end)

test("var with escaped keyword \\u0069f is SyntaxError", function()
  assert_parse_fail("var \\u0069f = 1;", "escaped")
end)

test("var with fully escaped keyword \\u{69}\\u{6e} is SyntaxError", function()
  assert_parse_fail("var \\u{69}\\u{6e} = 42;", "escaped")
end)

test("named function expression with escaped keyword \\u0069f is SyntaxError", function()
  assert_parse_fail("var x = function \\u0069f() {};", "escaped")
end)

test("named function expression with escaped keyword \\u{69}\\u{66} is SyntaxError", function()
  assert_parse_fail("var x = function \\u{69}\\u{66}() {};", "escaped")
end)

test("named function expression with escaped non-keyword \\u0066oo is ok", function()
  assert_parse_ok("var x = function \\u0066oo() {};", {
    A.var_decl("var", {
      A.declarator(A.id("x"), A.func_expr("foo", {}, A.block({}))),
    }),
  })
end)
