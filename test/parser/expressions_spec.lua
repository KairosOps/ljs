local P = require("test.helpers.parser")
local parser = require("ljs.parser")
local A = require("test.helpers.ast")
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail

it("parse NumberLiteral", function()
  assert_parse_ok("42;", { A.expr_stmt(A.num(42)) })
end)

it("parse hex literal 0xFF", function()
  assert_parse_ok("0xFF;", { A.expr_stmt(A.num(255)) })
end)

it("parse hex literal 0x1a", function()
  assert_parse_ok("0x1a;", { A.expr_stmt(A.num(26)) })
end)

it("parse hex literal 0X0F uppercase prefix", function()
  assert_parse_ok("0X0F;", { A.expr_stmt(A.num(15)) })
end)

it("parse hex literal 0x0", function()
  assert_parse_ok("0x0;", { A.expr_stmt(A.num(0)) })
end)

it("parse error: hex literal with no digits after 0x", function()
  assert_parse_fail("0x;", "hex")
end)

it("parse hex in variable", function()
  assert_parse_ok("let x = 0xFF;", { A.let("x", A.num(255)) })
end)

it("parse scientific notation: 1e10 as expression", function()
  assert_parse_ok("1e10;", { A.expr_stmt(A.num(1e10)) })
end)

it("parse scientific notation: 1.5e-2 as expression", function()
  assert_parse_ok("1.5e-2;", { A.expr_stmt(A.num(1.5e-2)) })
end)

it("parse scientific notation: 1E+4 as expression", function()
  assert_parse_ok("1E+4;", { A.expr_stmt(A.num(1E4)) })
end)

it("parse scientific notation in variable assignment", function()
  assert_parse_ok("let x = 1e10;", { A.let("x", A.num(1e10)) })
end)

it("parse scientific notation in binary expression", function()
  assert_parse_ok("1e10 + 2e5;", {
    A.expr_stmt(A.bin("+", A.num(1e10), A.num(2e5))),
  })
end)

it("parse scientific notation as function argument", function()
  assert_parse_ok("f(1e10);", {
    A.expr_stmt(A.call(A.id("f"), { A.num(1e10) })),
  })
end)

it("parse scientific notation in array literal", function()
  assert_parse_ok("[1e10, 2e5];", {
    A.expr_stmt(A.arr({ A.num(1e10), A.num(2e5) })),
  })
end)

it("parse scientific notation in return statement", function()
  assert_parse_ok("function f() { return 1e10; }", {
    A.func("f", {}, A.block({ A.ret(A.num(1e10)) })),
  })
end)

it("parse error: 1e is not a valid expression", function()
  assert_parse_fail("1e;", "number")
end)

it("parse error: 1e+ is not a valid expression", function()
  assert_parse_fail("1e+;", "number")
end)

it("parse StringLiteral", function()
  assert_parse_ok('"hello";', { A.expr_stmt(A.str("hello")) })
end)

it("parse BooleanLiteral true", function()
  assert_parse_ok("true;", { A.expr_stmt(A.bool(true)) })
end)

it("parse BooleanLiteral false", function()
  assert_parse_ok("false;", { A.expr_stmt(A.bool(false)) })
end)

it("parse NullLiteral", function()
  assert_parse_ok("null;", { A.expr_stmt(A.null()) })
end)

it("parse UndefinedLiteral", function()
  assert_parse_ok("undefined;", { A.expr_stmt(A.undef()) })
end)

it("parse Identifier expression", function()
  assert_parse_ok("x;", { A.expr_stmt(A.id("x")) })
end)

it("parse BinaryExpression +", function()
  assert_parse_ok("1 + 2;", { A.expr_stmt(A.bin("+", A.num(1), A.num(2))) })
end)

it("parse BinaryExpression all operators", function()
  local ops = {
    { "1 - 2;", "-" },
    { "3 * 4;", "*" },
    { "6 / 2;", "/" },
    { "5 % 2;", "%" },
    { "1 === 2;", "===" },
    { "1 !== 2;", "!==" },
    { "1 < 2;", "<" },
    { "1 > 2;", ">" },
    { "1 <= 2;", "<=" },
    { "1 >= 2;", ">=" },
    { "true && false;", "&&" },
    { "true || false;", "||" },
    { "2 ** 3;", "**" },
  }
  for _, tc in ipairs(ops) do
    local ast = parser.parse(tc[1])
    assert(ast)
    assert.are.same(tc[2], ast.body[1].expression.operator, "operator for " .. tc[1])
  end
end)

it("parse BinaryExpression **", function()
  assert_parse_ok("2 ** 3;", { A.expr_stmt(A.bin("**", A.num(2), A.num(3))) })
end)

it("parse ** with variable operands", function()
  assert_parse_ok("x ** y;", { A.expr_stmt(A.bin("**", A.id("x"), A.id("y"))) })
end)

it("parse ** right-associative: 2 ** 3 ** 4", function()
  assert_parse_ok("2 ** 3 ** 4;", {
    A.expr_stmt(A.bin("**", A.num(2), A.bin("**", A.num(3), A.num(4)))),
  })
end)

it("parse ** right-associative three-deep", function()
  assert_parse_ok("a ** b ** c ** d;", {
    A.expr_stmt(A.bin("**", A.id("a"), A.bin("**", A.id("b"), A.bin("**", A.id("c"), A.id("d"))))),
  })
end)

it("parse compound **=", function()
  assert_parse_ok("x **= 2;", { A.expr_stmt(A.bin("**=", A.id("x"), A.num(2))) })
end)

it("parse **= on member expression", function()
  assert_parse_ok("obj.x **= 2;", {
    A.expr_stmt(A.bin("**=", A.member(A.id("obj"), A.id("x")), A.num(2))),
  })
end)

it("parse **= on computed member", function()
  assert_parse_ok("arr[i] **= 2;", {
    A.expr_stmt(A.bin("**=", A.member_c(A.id("arr"), A.id("i")), A.num(2))),
  })
end)

it("parse **= right-associative: x **= y **= 2", function()
  assert_parse_ok("x **= y **= 2;", {
    A.expr_stmt(A.bin("**=", A.id("x"), A.bin("**=", A.id("y"), A.num(2)))),
  })
end)

-- INVARIANT: ** binds tighter than all lower-precedence binary operators.
-- Contract: exponentiation (precedence 5.5) is higher than *, /, %, +, -,
-- <<, >>, >>>, ===, !==, <, >, <=, >=, &, ^, |, &&, ||.
-- Tests both nesting directions for each operator:
--   a OP b ** c  →  a OP (b ** c)   (** absorbs right operand first)
--   a ** b OP c  →  (a ** b) OP c   (** absorbs left operand first)
-- Catches: any regression in PRECEDENCE table that would lower ** below other ops.
-- Replaces 8 individual example-based tests that each verified only one operator
-- in one direction, covering only 7 of 17 operators.
it("precedence: ** binds tighter than all binary operators (both directions)", function()
  local ops = {
    "*",
    "/",
    "%",
    "+",
    "-",
    "<<",
    ">>",
    ">>>",
    "===",
    "!==",
    "<",
    ">",
    "<=",
    ">=",
    "&",
    "^",
    "|",
    "&&",
    "||",
  }
  for _, op in ipairs(ops) do
    local src_r = string.format("a %s b ** c;", op)
    local ast_r = parser.parse(src_r)
    assert(ast_r, "expected parse for: " .. src_r)
    local expr_r = ast_r.body[1].expression
    assert.are.same(op, expr_r.operator, "outer op for: " .. src_r)
    assert.are.same("BinaryExpression", expr_r.right.type, "right child type for: " .. src_r)
    assert.are.same("**", expr_r.right.operator, "right child op for: " .. src_r)

    local src_l = string.format("a ** b %s c;", op)
    local ast_l = parser.parse(src_l)
    assert(ast_l, "expected parse for: " .. src_l)
    local expr_l = ast_l.body[1].expression
    assert.are.same(op, expr_l.operator, "outer op for: " .. src_l)
    assert.are.same("BinaryExpression", expr_l.left.type, "left child type for: " .. src_l)
    assert.are.same("**", expr_l.left.operator, "left child op for: " .. src_l)
  end
end)

-- INVARIANT: relational operators (< > <= >= instanceof) bind tighter than equality (=== !== == !=).
-- Contract: relational (precedence 3) is higher than equality (precedence 2.9).
-- For a EQ b REL c → a EQ (b REL c)  (equality wraps relational on right)
-- For a REL b EQ c → (a REL b) EQ c  (relational wraps on left, outer is equality)
-- Catches: regression where equality is at same level as relational.
it("precedence: equality (=== !== == !=) lower than relational (< > <= >= instanceof)", function()
  local rel_ops = { "<", ">", "<=", ">=", "instanceof" }
  local eq_ops = { "===", "!==", "==", "!=" }
  for _, rel_op in ipairs(rel_ops) do
    for _, eq_op in ipairs(eq_ops) do
      -- a EQ b REL c → a EQ (b REL c)
      local src_r = string.format("a %s b %s c;", eq_op, rel_op)
      local ast_r = parser.parse(src_r)
      assert(ast_r, "expected parse for: " .. src_r)
      local expr_r = ast_r.body[1].expression
      assert.are.same(
        eq_op,
        expr_r.operator,
        "outer operator should be " .. eq_op .. " for: " .. src_r
      )
      assert.are.same(
        "BinaryExpression",
        expr_r.right.type,
        "right child should be BinaryExpression for: " .. src_r
      )
      assert.are.same(
        rel_op,
        expr_r.right.operator,
        "right child operator should be " .. rel_op .. " for: " .. src_r
      )

      -- a REL b EQ c → (a REL b) EQ c
      local src_l = string.format("a %s b %s c;", rel_op, eq_op)
      local ast_l = parser.parse(src_l)
      assert(ast_l, "expected parse for: " .. src_l)
      local expr_l = ast_l.body[1].expression
      assert.are.same(
        eq_op,
        expr_l.operator,
        "outer operator should be " .. eq_op .. " for: " .. src_l
      )
      assert.are.same(
        "BinaryExpression",
        expr_l.left.type,
        "left child should be BinaryExpression for: " .. src_l
      )
      assert.are.same(
        rel_op,
        expr_l.left.operator,
        "left child operator should be " .. rel_op .. " for: " .. src_l
      )
    end
  end
end)

-- in is also a relational operator (precedence 3) but cannot appear in for-loop heads,
-- so test it separately in plain expression context.
it("precedence: equality lower than 'in' operator", function()
  local eq_ops = { "===", "!==", "==", "!=" }
  for _, eq_op in ipairs(eq_ops) do
    -- a EQ b in c → a EQ (b in c)
    local src_r = string.format("a %s b in c;", eq_op)
    local ast_r = parser.parse(src_r)
    assert(ast_r, "expected parse for: " .. src_r)
    local expr_r = ast_r.body[1].expression
    assert.are.same(
      eq_op,
      expr_r.operator,
      "outer operator should be " .. eq_op .. " for: " .. src_r
    )
    assert.are.same(
      "BinaryExpression",
      expr_r.right.type,
      "right child should be BinaryExpression for: " .. src_r
    )
    assert.are.same(
      "in",
      expr_r.right.operator,
      "right child operator should be 'in' for: " .. src_r
    )

    -- a in b EQ c → (a in b) EQ c
    local src_l = string.format("a in b %s c;", eq_op)
    local ast_l = parser.parse(src_l)
    assert(ast_l, "expected parse for: " .. src_l)
    local expr_l = ast_l.body[1].expression
    assert.are.same(
      eq_op,
      expr_l.operator,
      "outer operator should be " .. eq_op .. " for: " .. src_l
    )
    assert.are.same(
      "BinaryExpression",
      expr_l.left.type,
      "left child should be BinaryExpression for: " .. src_l
    )
    assert.are.same("in", expr_l.left.operator, "left child operator should be 'in' for: " .. src_l)
  end
end)

it("reject -2 ** 3 (unary minus before **)", function()
  assert_parse_fail("-2 ** 3;", "exponentiation")
end)

it("reject !a ** b (unary not before **)", function()
  assert_parse_fail("!a ** b;", "exponentiation")
end)

it("reject +a ** b (unary plus before **)", function()
  assert_parse_fail("+a ** b;", "exponentiation")
end)

it("reject ~a ** b (bitwise not before **)", function()
  assert_parse_fail("~a ** b;", "exponentiation")
end)

it("reject typeof 1 ** 2 (typeof before **)", function()
  assert_parse_fail("typeof 1 ** 2;", "exponentiation")
end)

it("reject void 0 ** 2 (void before **)", function()
  assert_parse_fail("void 0 ** 2;", "exponentiation")
end)

it("reject delete x ** 2 (delete before **)", function()
  assert_parse_fail("delete x ** 2;", "exponentiation")
end)

it("parse (-1) ** 2 (parenthesized unary minus before **)", function()
  assert_parse_ok("(-1) ** 2;", {
    A.expr_stmt(A.bin("**", A.una("-", A.num(1)), A.num(2))),
  })
end)

it("parse (!0) ** 2 (parenthesized unary not before **)", function()
  assert_parse_ok("(!0) ** 2;", {
    A.expr_stmt(A.bin("**", A.una("!", A.num(0)), A.num(2))),
  })
end)

it("parse (typeof 1) ** 2 (parenthesized typeof before **)", function()
  assert_parse_ok("(typeof 1) ** 2;", {
    A.expr_stmt(A.bin("**", A.typeof_(A.num(1)), A.num(2))),
  })
end)

it("parse (void 0) ** 2 (parenthesized void before **)", function()
  assert_parse_ok("(void 0) ** 2;", {
    A.expr_stmt(A.bin("**", A.void_(A.num(0)), A.num(2))),
  })
end)

it("parse (delete x) ** 2 (parenthesized delete before **)", function()
  assert_parse_ok("(delete x) ** 2;", {
    A.expr_stmt(A.bin("**", A.del(A.id("x")), A.num(2))),
  })
end)

it("parse -(2 ** 3) (parens override unary)", function()
  assert_parse_ok("-(2 ** 3);", {
    A.expr_stmt(A.una("-", A.bin("**", A.num(2), A.num(3)))),
  })
end)

it("parse 2 ** -3 (unary in exponent)", function()
  assert_parse_ok("2 ** -3;", {
    A.expr_stmt(A.bin("**", A.num(2), A.una("-", A.num(3)))),
  })
end)

it("parse ++x ** 2 (prefix increment before **)", function()
  assert_parse_ok("++x ** 2;", {
    A.expr_stmt(A.bin("**", A.update("++", A.id("x"), true), A.num(2))),
  })
end)

it("parse x++ ** 2 (postfix before **)", function()
  assert_parse_ok("x++ ** 2;", {
    A.expr_stmt(A.bin("**", A.update("++", A.id("x"), false), A.num(2))),
  })
end)

it("parse 2 ** x++ (postfix in exponent)", function()
  assert_parse_ok("2 ** x++;", {
    A.expr_stmt(A.bin("**", A.num(2), A.update("++", A.id("x"), false))),
  })
end)

it("parse ** in assignment RHS", function()
  assert_parse_ok("x = 2 ** 3;", {
    A.expr_stmt(A.bin("=", A.id("x"), A.bin("**", A.num(2), A.num(3)))),
  })
end)

it("parse ** in ternary test", function()
  assert_parse_ok("a ** b ? 1 : 0;", {
    A.expr_stmt(A.ternary(A.bin("**", A.id("a"), A.id("b")), A.num(1), A.num(0))),
  })
end)

it("parse ** in ternary branch", function()
  assert_parse_ok("c ? 2 ** 3 : 4;", {
    A.expr_stmt(A.ternary(A.id("c"), A.bin("**", A.num(2), A.num(3)), A.num(4))),
  })
end)

it("parse **= with + on RHS", function()
  assert_parse_ok("x **= 1 + 2;", {
    A.expr_stmt(A.bin("**=", A.id("x"), A.bin("+", A.num(1), A.num(2)))),
  })
end)

it("parse (x + 1) ** 2 (complex base)", function()
  assert_parse_ok("(x + 1) ** 2;", {
    A.expr_stmt(A.bin("**", A.bin("+", A.id("x"), A.num(1)), A.num(2))),
  })
end)

it("parse 2 ** (x + 1) (complex exponent)", function()
  assert_parse_ok("2 ** (x + 1);", {
    A.expr_stmt(A.bin("**", A.num(2), A.bin("+", A.id("x"), A.num(1)))),
  })
end)

it("parse UnaryExpression !", function()
  assert_parse_ok("!x;", { A.expr_stmt(A.una("!", A.id("x"))) })
end)

it("parse UnaryExpression -", function()
  assert_parse_ok("-x;", { A.expr_stmt(A.una("-", A.id("x"))) })
end)

it("parse UnaryExpression +", function()
  assert_parse_ok("+x;", { A.expr_stmt(A.una("+", A.id("x"))) })
end)

it("parse unary + on literal", function()
  assert_parse_ok("+42;", { A.expr_stmt(A.una("+", A.num(42))) })
end)

it("parse - .9 (unary minus on decimal-leading literal)", function()
  assert_parse_ok("-.9;", { A.expr_stmt(A.una("-", A.num(0.9))) })
end)

it("parse .9 + .1 (binary add with decimal-leading literals)", function()
  assert_parse_ok(".9 + .1;", { A.expr_stmt(A.bin("+", A.num(0.9), A.num(0.1))) })
end)

it("parse unary + on string", function()
  assert_parse_ok('+"5";', { A.expr_stmt(A.una("+", A.str("5"))) })
end)

it("parse nested unary +!x", function()
  assert_parse_ok("+!x;", { A.expr_stmt(A.una("+", A.una("!", A.id("x")))) })
end)

it("parse nested unary !+x", function()
  assert_parse_ok("!+x;", { A.expr_stmt(A.una("!", A.una("+", A.id("x")))) })
end)

it("parse + + x (space-separated double unary plus)", function()
  assert_parse_ok("+ + x;", { A.expr_stmt(A.una("+", A.una("+", A.id("x")))) })
end)

it("parse unary + in binary context", function()
  assert_parse_ok("1 + +x;", {
    A.expr_stmt(A.bin("+", A.num(1), A.una("+", A.id("x")))),
  })
end)

it("parse unary + in ternary", function()
  assert_parse_ok("a ? +b : -c;", {
    A.expr_stmt(A.ternary(A.id("a"), A.una("+", A.id("b")), A.una("-", A.id("c")))),
  })
end)

it("parse ++x still parsed as UpdateExpression (not double unary +)", function()
  assert_parse_ok("++x;", { A.expr_stmt(A.update("++", A.id("x"), true)) })
end)

it("error: unary + with no operand", function()
  assert_parse_fail("let a = +;", nil)
end)

it("error: unary + at end of input", function()
  assert_parse_fail("+", nil)
end)

it("parse prefix ++x", function()
  assert_parse_ok("++x;", { A.expr_stmt(A.update("++", A.id("x"), true)) })
end)

it("parse prefix --x", function()
  assert_parse_ok("--x;", { A.expr_stmt(A.update("--", A.id("x"), true)) })
end)

it("parse nested prefix ++ ++ x", function()
  assert_parse_fail("++ ++ x;", "update")
end)

it("parse prefix ++ on member expression", function()
  assert_parse_ok("++a.b;", {
    A.expr_stmt(A.update("++", A.member(A.id("a"), A.id("b")), true)),
  })
end)

it("parse prefix -- on computed member", function()
  assert_parse_ok("--a[b];", {
    A.expr_stmt(A.update("--", A.member_c(A.id("a"), A.id("b")), true)),
  })
end)

it("parse prefix ++ on chained member a.b.c", function()
  assert_parse_ok("++a.b.c;", {
    A.expr_stmt(A.update("++", A.member(A.member(A.id("a"), A.id("b")), A.id("c")), true)),
  })
end)

it("parse !++x (unary NOT then prefix)", function()
  assert_parse_ok("!++x;", {
    A.expr_stmt(A.una("!", A.update("++", A.id("x"), true))),
  })
end)

it("parse --x as return value", function()
  assert_parse_ok("function f() { return --x; }", {
    A.func("f", {}, A.block({ A.ret(A.update("--", A.id("x"), true)) })),
  })
end)

it("parse postfix x++", function()
  assert_parse_ok("x++;", { A.expr_stmt(A.update("++", A.id("x"), false)) })
end)

it("parse postfix x--", function()
  assert_parse_ok("x--;", { A.expr_stmt(A.update("--", A.id("x"), false)) })
end)

it("parse postfix on member a.b++", function()
  assert_parse_ok("a.b++;", {
    A.expr_stmt(A.update("++", A.member(A.id("a"), A.id("b")), false)),
  })
end)

it("parse postfix on computed member a[b]--", function()
  assert_parse_ok("a[b]--;", {
    A.expr_stmt(A.update("--", A.member_c(A.id("a"), A.id("b")), false)),
  })
end)

it("parse f()++", function()
  assert_parse_ok("f()++;", {
    A.expr_stmt(A.update("++", A.call(A.id("f"), {}), false)),
  })
end)

it("parse postfix on chained member a.b.c++", function()
  assert_parse_ok("a.b.c++;", {
    A.expr_stmt(A.update("++", A.member(A.member(A.id("a"), A.id("b")), A.id("c")), false)),
  })
end)

it("parse obj.method()++", function()
  assert_parse_ok("obj.method()++;", {
    A.expr_stmt(A.update("++", A.call(A.member(A.id("obj"), A.id("method")), {}), false)),
  })
end)

it("parse x++ + y (postfix in binary)", function()
  assert_parse_ok("x++ + y;", {
    A.expr_stmt(A.bin("+", A.update("++", A.id("x"), false), A.id("y"))),
  })
end)

it("parse x + ++y (prefix in binary)", function()
  assert_parse_ok("x + ++y;", {
    A.expr_stmt(A.bin("+", A.id("x"), A.update("++", A.id("y"), true))),
  })
end)

it("parse x++ + ++y (both sides)", function()
  assert_parse_ok("x++ + ++y;", {
    A.expr_stmt(A.bin("+", A.update("++", A.id("x"), false), A.update("++", A.id("y"), true))),
  })
end)

it("parse x+++y maximal munch: (x++) + y", function()
  assert_parse_ok("x+++y;", {
    A.expr_stmt(A.bin("+", A.update("++", A.id("x"), false), A.id("y"))),
  })
end)

it("parse x---y maximal munch: (x--) - y", function()
  assert_parse_ok("x---y;", {
    A.expr_stmt(A.bin("-", A.update("--", A.id("x"), false), A.id("y"))),
  })
end)

it("parse a + b++ * c (postfix binds tighter)", function()
  assert_parse_ok("a + b++ * c;", {
    A.expr_stmt(A.bin("+", A.id("a"), A.bin("*", A.update("++", A.id("b"), false), A.id("c")))),
  })
end)

it("parse -x++ (unary minus on postfix)", function()
  assert_parse_ok("-x++;", {
    A.expr_stmt(A.una("-", A.update("++", A.id("x"), false))),
  })
end)

describe(
  "POSTFIX ++/-- ON CALL EXPRESSIONS Per ES spec §13, CallExpression has AssignmentTargetType ~web-compat~, which produces a runtime ReferenceError, not a SyntaxError.",
  function()
    it("parse f()--", function()
      assert_parse_ok("f()--;", {
        A.expr_stmt(A.update("--", A.call(A.id("f"), {}), false)),
      })
    end)

    it("parse a.b.c()++", function()
      assert_parse_ok("a.b.c()++;", {
        A.expr_stmt(
          A.update("++", A.call(A.member(A.member(A.id("a"), A.id("b")), A.id("c")), {}), false)
        ),
      })
    end)

    it("parse a[0]()++", function()
      assert_parse_ok("a[0]++;", {
        A.expr_stmt(A.update("++", A.member_c(A.id("a"), A.num(0)), false)),
      })
    end)

    it("parse f(x, y)++", function()
      assert_parse_ok("f(x, y)++;", {
        A.expr_stmt(A.update("++", A.call(A.id("f"), { A.id("x"), A.id("y") }), false)),
      })
    end)

    it("member access after call then postfix is accepted", function()
      assert_parse_ok("f().x++;", {
        A.expr_stmt(A.update("++", A.member(A.call(A.id("f"), {}), A.id("x")), false)),
      })
    end)

    it("member access after call then postfix -- is accepted", function()
      assert_parse_ok("obj.method().result--;", {
        A.expr_stmt(
          A.update(
            "--",
            A.member(A.call(A.member(A.id("obj"), A.id("method")), {}), A.id("result")),
            false
          )
        ),
      })
    end)

    it("computed member after call then postfix is accepted", function()
      assert_parse_ok("f()[0]++;", {
        A.expr_stmt(A.update("++", A.member_c(A.call(A.id("f"), {}), A.num(0)), false)),
      })
    end)
  end
)

describe("Keywords as property names after dot (IdentifierName vs Identifier)", function()
  it("keyword 'of' as property name after dot", function()
    assert_parse_ok("Array.of;", {
      A.expr_stmt(A.member(A.id("Array"), A.id("of"))),
    })
  end)

  it("keyword 'of' as property name in call", function()
    assert_parse_ok("Array.of(1, 2, 3);", {
      A.expr_stmt(A.call(A.member(A.id("Array"), A.id("of")), { A.num(1), A.num(2), A.num(3) })),
    })
  end)

  it("keyword 'in' as property name after dot", function()
    assert_parse_ok("foo.in;", {
      A.expr_stmt(A.member(A.id("foo"), A.id("in"))),
    })
  end)

  it("keyword 'return' as property name after dot", function()
    assert_parse_ok("obj.return;", {
      A.expr_stmt(A.member(A.id("obj"), A.id("return"))),
    })
  end)

  it("keyword 'throw' as property name after dot", function()
    assert_parse_ok("x.throw;", {
      A.expr_stmt(A.member(A.id("x"), A.id("throw"))),
    })
  end)

  it("keyword 'delete' as property name after dot", function()
    assert_parse_ok("a.delete;", {
      A.expr_stmt(A.member(A.id("a"), A.id("delete"))),
    })
  end)

  it("keyword 'typeof' as property name after dot", function()
    assert_parse_ok("b.typeof;", {
      A.expr_stmt(A.member(A.id("b"), A.id("typeof"))),
    })
  end)

  it("keyword 'new' as property name after dot", function()
    assert_parse_ok("c.new;", {
      A.expr_stmt(A.member(A.id("c"), A.id("new"))),
    })
  end)

  it("keyword 'class' as property name after dot", function()
    assert_parse_ok("d.class;", {
      A.expr_stmt(A.member(A.id("d"), A.id("class"))),
    })
  end)

  it("keyword 'function' as property name after dot", function()
    assert_parse_ok("e.function;", {
      A.expr_stmt(A.member(A.id("e"), A.id("function"))),
    })
  end)

  it("keyword chained: obj.if.else", function()
    assert_parse_ok("obj.if.else;", {
      A.expr_stmt(A.member(A.member(A.id("obj"), A.id("if")), A.id("else"))),
    })
  end)
end)

describe(
  "INVALID UPDATE TARGETS (postfix ++/--) Per ECMA-262 §13.4 and §8.6.4, expressions with AssignmentTargetType ~invalid~ must produce a SyntaxError when used with ++/--.",
  function()
    it("reject this++ (postfix)", function()
      assert_parse_fail("this++;", "update")
    end)

    it("reject this-- (postfix)", function()
      assert_parse_fail("this--;", "update")
    end)

    it("reject super++ (postfix)", function()
      assert_parse_fail("super++;", "update")
    end)

    it("reject super-- (postfix)", function()
      assert_parse_fail("super--;", "update")
    end)

    it("reject undefined++ (postfix)", function()
      assert_parse_fail("undefined++;", "update")
    end)

    it("reject undefined-- (postfix)", function()
      assert_parse_fail("undefined--;", "update")
    end)

    it("reject []++ (array literal postfix)", function()
      assert_parse_fail("[]++;", "update")
    end)

    it("reject []-- (array literal postfix)", function()
      assert_parse_fail("[]--;", "update")
    end)

    it("reject {}++ (object literal postfix)", function()
      assert_parse_fail("({})++;", "update")
    end)

    it("reject {}-- (object literal postfix)", function()
      assert_parse_fail("({})--;", "update")
    end)

    it("reject function(){}++ (postfix)", function()
      assert_parse_fail("(function(){})++;", "update")
    end)

    it("reject function(){}-- (postfix)", function()
      assert_parse_fail("(function(){})--;", "update")
    end)

    it("reject new Foo()++ (postfix)", function()
      assert_parse_fail("new Foo()++;", "update")
    end)

    it("reject new Foo()-- (postfix)", function()
      assert_parse_fail("new Foo()--;", "update")
    end)

    it("reject (1+2)++ (parenthesized binary postfix)", function()
      assert_parse_fail("(1 + 2)++;", "update")
    end)

    it("reject (this)++ (parenthesized this postfix)", function()
      assert_parse_fail("(this)++;", "update")
    end)

    it("reject (super)++ (parenthesized super postfix)", function()
      assert_parse_fail("(super)++;", "update")
    end)

    it("reject (new Foo())++ (parenthesized new postfix)", function()
      assert_parse_fail("(new Foo())++;", "update")
    end)

    it("reject (null)++ (parenthesized null postfix)", function()
      assert_parse_fail("(null)++;", "update")
    end)

    it("reject (true)++ (parenthesized boolean postfix)", function()
      assert_parse_fail("(true)++;", "update")
    end)

    it("reject (42)++ (parenthesized number postfix)", function()
      assert_parse_fail("(42)++;", "update")
    end)

    it("reject ('hello')++ (parenthesized string postfix)", function()
      assert_parse_fail("('hello')++;", "update")
    end)

    it("reject ([] )++ (parenthesized array postfix)", function()
      assert_parse_fail("([])++;", "update")
    end)

    it("reject ({})++ (parenthesized object postfix)", function()
      assert_parse_fail("({})++;", "update")
    end)
  end
)

describe("INVALID UPDATE TARGETS (prefix ++/--)", function()
  it("reject ++this (prefix)", function()
    assert_parse_fail("++this;", "update")
  end)

  it("reject --this (prefix)", function()
    assert_parse_fail("--this;", "update")
  end)

  it("reject ++undefined (prefix)", function()
    assert_parse_fail("++undefined;", "update")
  end)

  it("reject --undefined (prefix)", function()
    assert_parse_fail("--undefined;", "update")
  end)

  it("reject ++[] (prefix on array literal)", function()
    assert_parse_fail("++[];", "update")
  end)

  it("reject --[] (prefix on array literal)", function()
    assert_parse_fail("--[];", "update")
  end)

  it("reject ++{} (prefix on object literal)", function()
    assert_parse_fail("++({});", "update")
  end)

  it("reject ++function(){} (prefix on function expr)", function()
    assert_parse_fail("++(function(){});", "update")
  end)

  it("reject ++new Foo() (prefix on new expression)", function()
    assert_parse_fail("++new Foo();", "update")
  end)

  it("reject ++(1+2) (prefix on parenthesized binary)", function()
    assert_parse_fail("++(1 + 2);", "update")
  end)

  it("reject ++(null) (prefix on parenthesized null)", function()
    assert_parse_fail("++(null);", "update")
  end)

  it("reject ++(42) (prefix on parenthesized number)", function()
    assert_parse_fail("++(42);", "update")
  end)
end)

describe(
  "Parenthesized VALID targets must still be accepted Per spec, parens are transparent for AssignmentTargetType: (x)++ is valid, (a.b)++ is valid, (a[0])++ is valid — these are runtime errors, not parse errors.",
  function()
    it("(x)++ still accepted (parenthesized identifier)", function()
      assert_parse_ok("(x)++;", { A.expr_stmt(A.update("++", A.id("x"), false)) })
    end)

    it("(a.b)++ still accepted (parenthesized member)", function()
      assert_parse_ok("(a.b)++;", {
        A.expr_stmt(A.update("++", A.member(A.id("a"), A.id("b")), false)),
      })
    end)

    it("(a[0])++ still accepted (parenthesized computed member)", function()
      assert_parse_ok("(a[0])++;", {
        A.expr_stmt(A.update("++", A.member_c(A.id("a"), A.num(0)), false)),
      })
    end)
  end
)

describe("Valid update targets still work (regression guard)", function()
  it("x++ still accepted (identifier)", function()
    assert_parse_ok("x++;", { A.expr_stmt(A.update("++", A.id("x"), false)) })
  end)

  it("a.b++ still accepted (member expression)", function()
    assert_parse_ok("a.b++;", {
      A.expr_stmt(A.update("++", A.member(A.id("a"), A.id("b")), false)),
    })
  end)

  it("a[0]++ still accepted (computed member)", function()
    assert_parse_ok("a[0]++;", {
      A.expr_stmt(A.update("++", A.member_c(A.id("a"), A.num(0)), false)),
    })
  end)

  it("++x still accepted (prefix on identifier)", function()
    assert_parse_ok("++x;", { A.expr_stmt(A.update("++", A.id("x"), true)) })
  end)

  it("++a.b still accepted (prefix on member)", function()
    assert_parse_ok("++a.b;", {
      A.expr_stmt(A.update("++", A.member(A.id("a"), A.id("b")), true)),
    })
  end)

  it("parse 4.2.toString()", function()
    assert_parse_ok("4.2.toString();", {
      A.expr_stmt(A.call(A.member(A.num(4.2), A.id("toString")), {})),
    })
  end)

  it("parse 4.2.toFixed(2)", function()
    assert_parse_ok("4.2.toFixed(2);", {
      A.expr_stmt(A.call(A.member(A.num(4.2), A.id("toFixed")), { A.num(2) })),
    })
  end)

  it("parse 0.5.valueOf()", function()
    assert_parse_ok("0.5.valueOf();", {
      A.expr_stmt(A.call(A.member(A.num(0.5), A.id("valueOf")), {})),
    })
  end)

  it("parse 4.2 without member access", function()
    assert_parse_ok("4.2;", { A.expr_stmt(A.num(4.2)) })
  end)
end)

describe(
  "ESCAPED RESERVED WORDS IN EXPRESSION CONTEXT ECMA-262 13.1: Identifier : IdentifierName but not ReservedWord Escaped reserved words are rejected even in expression context.",
  function()
    it("escaped \\u0074rue in expression is SyntaxError", function()
      assert_parse_fail("\\u0074rue + 1;", "escaped")
    end)

    it("escaped \\u0066alse in expression is SyntaxError", function()
      assert_parse_fail("\\u0066alse + 1;", "escaped")
    end)

    it("escaped \\u0069f in expression is SyntaxError", function()
      assert_parse_fail("\\u0069f;", "escaped")
    end)

    it("escaped \\u006eull in expression is SyntaxError", function()
      assert_parse_fail("x = \\u006eull;", "escaped")
    end)

    it("escaped \\u0064ebugger in expression is SyntaxError (#757)", function()
      assert_parse_fail("\\u0064ebugger;", "escaped")
    end)

    it("escaped \\u0065num in expression is SyntaxError (#757)", function()
      assert_parse_fail("\\u0065num;", "escaped")
    end)

    it("escaped \\u0077ith in expression is SyntaxError (#757)", function()
      assert_parse_fail("\\u0077ith;", "escaped")
    end)

    it("escaped \\u0065xport in expression is SyntaxError (#757)", function()
      assert_parse_fail("\\u0065xport;", "escaped")
    end)

    it("escaped \\u0069mport in expression is SyntaxError (#757)", function()
      assert_parse_fail("\\u0069mport;", "escaped")
    end)

    it("escaped \\u0079ield in sloppy mode is accepted", function()
      assert_parse_ok(
        "var \\u0079ield = 1;",
        { A.var_decl("var", { A.declarator(A.id("yield"), A.num(1)) }) }
      )
    end)
  end
)

describe(
  "ASI RESTRICTED PRODUCTION: postfix ++/-- ECMA-262 §13.4: LeftHandSideExpression [no LineTerminator here] ++ / -- A LineTerminator before postfix ++/-- triggers ASI; ++ becomes prefix.",
  function()
    it("x\\n++x parses as two statements (ASI restricted production)", function()
      assert_parse_ok("x\n++x", {
        A.expr_stmt(A.id("x")),
        A.expr_stmt(A.update("++", A.id("x"), true)),
      })
    end)

    it("x\\n--x parses as two statements (ASI restricted production)", function()
      assert_parse_ok("x\n--x", {
        A.expr_stmt(A.id("x")),
        A.expr_stmt(A.update("--", A.id("x"), true)),
      })
    end)

    it("a = b\\n++c parses as two statements (ASI restricted production)", function()
      assert_parse_ok("a = b\n++c", {
        A.expr_stmt(A.bin("=", A.id("a"), A.id("b"))),
        A.expr_stmt(A.update("++", A.id("c"), true)),
      })
    end)

    it("x++ on same line still parses as postfix", function()
      assert_parse_ok("x++;", { A.expr_stmt(A.update("++", A.id("x"), false)) })
    end)

    it("x-- on same line still parses as postfix", function()
      assert_parse_ok("x--;", { A.expr_stmt(A.update("--", A.id("x"), false)) })
    end)

    it("a.b\\n++c: line terminator after member still triggers ASI", function()
      assert_parse_ok("a.b\n++c", {
        A.expr_stmt(A.member(A.id("a"), A.id("b"))),
        A.expr_stmt(A.update("++", A.id("c"), true)),
      })
    end)
  end
)
