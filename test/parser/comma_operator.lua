local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail
local parser = P.parser

describe("Comma Operator tests", function()
  it("parse comma operator: (1, 2, 3) is SequenceExpression", function()
    assert_parse_ok("(1, 2, 3);", {
      A.expr_stmt(A.seq({ A.num(1), A.num(2), A.num(3) })),
    })
  end)

  it("parse comma operator: (x = 1, x + 1) with side effects", function()
    assert_parse_ok("(x = 1, x + 1);", {
      A.expr_stmt(A.seq({ A.bin("=", A.id("x"), A.num(1)), A.bin("+", A.id("x"), A.num(1)) })),
    })
  end)

  it("parse comma operator: (a) is NOT SequenceExpression", function()
    assert_parse_ok("(a);", {
      A.expr_stmt(A.id("a")),
    })
  end)

  it("parse comma operator in variable init: let x = (1, 2, 3)", function()
    assert_parse_ok("let x = (1, 2, 3);", {
      A.let("x", A.seq({ A.num(1), A.num(2), A.num(3) })),
    })
  end)

  it("parse comma operator in for-loop init expression", function()
    local ast = parser.parse("for ((1, 0); i < 3; i++) {}")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("ExpressionStatement", f.init.type)
    assert.are.equal("SequenceExpression", f.init.expression.type)
    assert.are.equal(2, #f.init.expression.expressions)
  end)

  it("parse comma operator in for-loop update", function()
    local ast = parser.parse("for (; i < 3; i++, j--) {}")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("SequenceExpression", f.update.type)
    assert.are.equal(2, #f.update.expressions)
  end)

  it("parse f(1, 2, 3) is NOT SequenceExpression (3 separate args)", function()
    assert_parse_ok("f(1, 2, 3);", {
      A.expr_stmt(A.call(A.id("f"), { A.num(1), A.num(2), A.num(3) })),
    })
  end)

  it("parse [1, 2, 3] is NOT SequenceExpression (array elements)", function()
    assert_parse_ok("[1, 2, 3];", {
      A.expr_stmt(A.arr({ A.num(1), A.num(2), A.num(3) })),
    })
  end)

  it("parse {a: 1, b: 2} is NOT SequenceExpression (object properties)", function()
    assert_parse_ok("let o = {a: 1, b: 2};", {
      A.let("o", A.obj({ A.prop(A.id("a"), A.num(1)), A.prop(A.id("b"), A.num(2)) })),
    })
  end)

  it("parse comma in if condition", function()
    assert_parse_ok("if ((0, true)) { x; }", {
      A.if_(A.seq({ A.num(0), A.bool(true) }), A.block({ A.expr_stmt(A.id("x")) })),
    })
  end)

  it("parse comma in while condition", function()
    assert_parse_ok("while ((0, true)) { x; }", {
      A.while_(A.seq({ A.num(0), A.bool(true) }), A.block({ A.expr_stmt(A.id("x")) })),
    })
  end)

  it("parse comma in return", function()
    assert_parse_ok("function f() { return (1, 2); }", {
      A.func(
        "f",
        {},
        A.block({
          A.ret(A.seq({ A.num(1), A.num(2) })),
        })
      ),
    })
  end)

  it("parse comma in throw", function()
    assert_parse_ok("throw (1, 2);", {
      A.throw(A.seq({ A.num(1), A.num(2) })),
    })
  end)

  it("parse comma in switch discriminant", function()
    local ast = parser.parse("switch ((1, 2)) { case 2: break; }")
    assert(ast)
    local sw = ast.body[1]
    assert.are.equal("SwitchStatement", sw.type)
    assert.are.equal("SequenceExpression", sw.discriminant.type)
  end)

  it("comma NOT in ternary consequent (delimiter context)", function()
    assert_parse_ok("a ? 1 : 0;", {
      A.expr_stmt(A.ternary(A.id("a"), A.num(1), A.num(0))),
    })
  end)

  it("comma NOT in ternary consequent: a ? (1, 2) : 3 uses parens for seq", function()
    assert_parse_ok("a ? (1, 2) : 3;", {
      A.expr_stmt(A.ternary(A.id("a"), A.seq({ A.num(1), A.num(2) }), A.num(3))),
    })
  end)

  it("comma NOT in assignment RHS without parens", function()
    assert_parse_ok("x = 1;", {
      A.expr_stmt(A.bin("=", A.id("x"), A.num(1))),
    })
  end)

  it("comma in assignment RHS with parens", function()
    assert_parse_ok("x = (1, 2);", {
      A.expr_stmt(A.bin("=", A.id("x"), A.seq({ A.num(1), A.num(2) }))),
    })
  end)

  it("comma NOT in member expression brackets", function()
    assert_parse_ok("a[b];", {
      A.expr_stmt(A.member_c(A.id("a"), A.id("b"))),
    })
  end)

  it("comma NOT in object property values without parens", function()
    assert_parse_ok("let o = {a: 1};", {
      A.let("o", A.obj({ A.prop(A.id("a"), A.num(1)) })),
    })
  end)

  it("comma in for-loop test clause", function()
    local ast = parser.parse("for (;; (i++, j--)) {}")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("SequenceExpression", f.update.type)
  end)

  it("comma operator: nested in expression statement", function()
    assert_parse_ok("1, 2, 3;", {
      A.expr_stmt(A.seq({ A.num(1), A.num(2), A.num(3) })),
    })
  end)
end)
