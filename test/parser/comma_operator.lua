local T = require("test.ljs_test")
local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local test, assert_eq, assert_table_eq = T.test, T.assert_eq, T.assert_table_eq
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail
local parser = P.parser

test("parse comma operator: (1, 2, 3) is SequenceExpression", function()
  assert_parse_ok("(1, 2, 3);", {
    A.expr_stmt(A.seq({ A.num(1), A.num(2), A.num(3) })),
  })
end)

test("parse comma operator: (x = 1, x + 1) with side effects", function()
  assert_parse_ok("(x = 1, x + 1);", {
    A.expr_stmt(
      A.seq({ A.bin("=", A.id("x"), A.num(1)), A.bin("+", A.id("x"), A.num(1)) })
    ),
  })
end)

test("parse comma operator: (a) is NOT SequenceExpression", function()
  assert_parse_ok("(a);", {
    A.expr_stmt(A.id("a")),
  })
end)

test("parse comma operator in variable init: let x = (1, 2, 3)", function()
  assert_parse_ok("let x = (1, 2, 3);", {
    A.let("x", A.seq({ A.num(1), A.num(2), A.num(3) })),
  })
end)

test("parse comma operator in for-loop init expression", function()
  local ast = parser.parse("for ((1, 0); i < 3; i++) {}")
  assert(ast)
  local f = ast.body[1]
  assert_eq(f.type, "ForStatement")
  assert_eq(f.init.type, "ExpressionStatement")
  assert_eq(f.init.expression.type, "SequenceExpression")
  assert_eq(#f.init.expression.expressions, 2)
end)

test("parse comma operator in for-loop update", function()
  local ast = parser.parse("for (; i < 3; i++, j--) {}")
  assert(ast)
  local f = ast.body[1]
  assert_eq(f.type, "ForStatement")
  assert_eq(f.update.type, "SequenceExpression")
  assert_eq(#f.update.expressions, 2)
end)

test("parse f(1, 2, 3) is NOT SequenceExpression (3 separate args)", function()
  assert_parse_ok("f(1, 2, 3);", {
    A.expr_stmt(A.call(A.id("f"), { A.num(1), A.num(2), A.num(3) })),
  })
end)

test("parse [1, 2, 3] is NOT SequenceExpression (array elements)", function()
  assert_parse_ok("[1, 2, 3];", {
    A.expr_stmt(A.arr({ A.num(1), A.num(2), A.num(3) })),
  })
end)

test("parse {a: 1, b: 2} is NOT SequenceExpression (object properties)", function()
  assert_parse_ok("let o = {a: 1, b: 2};", {
    A.let("o", A.obj({ A.prop(A.id("a"), A.num(1)), A.prop(A.id("b"), A.num(2)) })),
  })
end)

test("parse comma in if condition", function()
  assert_parse_ok("if ((0, true)) { x; }", {
    A.if_(A.seq({ A.num(0), A.bool(true) }), A.block({ A.expr_stmt(A.id("x")) })),
  })
end)

test("parse comma in while condition", function()
  assert_parse_ok("while ((0, true)) { x; }", {
    A.while_(A.seq({ A.num(0), A.bool(true) }), A.block({ A.expr_stmt(A.id("x")) })),
  })
end)

test("parse comma in return", function()
  assert_parse_ok("function f() { return (1, 2); }", {
    A.func("f", {}, A.block({
      A.ret(A.seq({ A.num(1), A.num(2) })),
    })),
  })
end)

test("parse comma in throw", function()
  assert_parse_ok("throw (1, 2);", {
    A.throw(A.seq({ A.num(1), A.num(2) })),
  })
end)

test("parse comma in switch discriminant", function()
  local ast = parser.parse("switch ((1, 2)) { case 2: break; }")
  assert(ast)
  local sw = ast.body[1]
  assert_eq(sw.type, "SwitchStatement")
  assert_eq(sw.discriminant.type, "SequenceExpression")
end)

test("comma NOT in ternary consequent (delimiter context)", function()
  assert_parse_ok("a ? 1 : 0;", {
    A.expr_stmt(A.ternary(A.id("a"), A.num(1), A.num(0))),
  })
end)

test("comma NOT in ternary consequent: a ? (1, 2) : 3 uses parens for seq", function()
  assert_parse_ok("a ? (1, 2) : 3;", {
    A.expr_stmt(A.ternary(A.id("a"), A.seq({ A.num(1), A.num(2) }), A.num(3))),
  })
end)

test("comma NOT in assignment RHS without parens", function()
  assert_parse_ok("x = 1;", {
    A.expr_stmt(A.bin("=", A.id("x"), A.num(1))),
  })
end)

test("comma in assignment RHS with parens", function()
  assert_parse_ok("x = (1, 2);", {
    A.expr_stmt(A.bin("=", A.id("x"), A.seq({ A.num(1), A.num(2) }))),
  })
end)

test("comma NOT in member expression brackets", function()
  assert_parse_ok("a[b];", {
    A.expr_stmt(A.member_c(A.id("a"), A.id("b"))),
  })
end)

test("comma NOT in object property values without parens", function()
  assert_parse_ok("let o = {a: 1};", {
    A.let("o", A.obj({ A.prop(A.id("a"), A.num(1)) })),
  })
end)

test("comma in for-loop test clause", function()
  local ast = parser.parse("for (;; (i++, j--)) {}")
  assert(ast)
  local f = ast.body[1]
  assert_eq(f.type, "ForStatement")
  assert_eq(f.update.type, "SequenceExpression")
end)

test("comma operator: nested in expression statement", function()
  assert_parse_ok("1, 2, 3;", {
    A.expr_stmt(A.seq({ A.num(1), A.num(2), A.num(3) })),
  })
end)
