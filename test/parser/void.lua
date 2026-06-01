local T = require("test.ljs_test")
local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local test = T.test
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail
local assert_tok = P.assert_tok

-- VOID EXPRESSION TESTS
-- ============================================================================

-- Tokenizer
test("tokenize void", function()
  assert_tok("void 0", 1, "void", "void")
end)

test("tokenize void in expression", function()
  assert_tok("void obj.x;", 1, "void", "void")
  assert_tok("void obj.x;", 2, "Identifier", "obj")
end)

-- Basic parsing
test("parse void 0", function()
  assert_parse_ok("void 0;", {
    A.expr_stmt(A.void_(A.num(0))),
  })
end)

test("parse void identifier", function()
  assert_parse_ok("void x;", {
    A.expr_stmt(A.void_(A.id("x"))),
  })
end)

-- Nested void
test("parse void void 0", function()
  assert_parse_ok("void void 0;", {
    A.expr_stmt(A.void_(A.void_(A.num(0)))),
  })
end)

test("parse void void void 0 (triple void)", function()
  assert_parse_ok("void void void 0;", {
    A.expr_stmt(A.void_(A.void_(A.void_(A.num(0))))),
  })
end)

-- void with call operand
test("parse void f()", function()
  assert_parse_ok("void f();", {
    A.expr_stmt(A.void_(A.call(A.id("f"), {}))),
  })
end)

test("parse void f(a, b)", function()
  assert_parse_ok("void f(a, b);", {
    A.expr_stmt(A.void_(A.call(A.id("f"), A.ids("a", "b")))),
  })
end)

-- void with complex operands
test("parse void with member expression dot", function()
  assert_parse_ok("void obj.prop;", {
    A.expr_stmt(A.void_(A.member(A.id("obj"), A.id("prop")))),
  })
end)

test("parse void with member expression bracket", function()
  assert_parse_ok("void obj[key];", {
    A.expr_stmt(A.void_(A.member_c(A.id("obj"), A.id("key")))),
  })
end)

test("parse void with binary expression", function()
  assert_parse_ok("void (1 + 2);", {
    A.expr_stmt(A.void_(A.bin("+", A.num(1), A.num(2)))),
  })
end)

test("parse void with ternary", function()
  assert_parse_ok("void (x ? 1 : 0);", {
    A.expr_stmt(A.void_(A.ternary(A.id("x"), A.num(1), A.num(0)))),
  })
end)

test("parse void with arrow function", function()
  assert_parse_ok("void (x => x);", {
    A.expr_stmt(A.void_(A.arrow({ A.id("x") }, A.block({ A.ret(A.id("x")) })))),
  })
end)

test("parse void with assignment", function()
  assert_parse_ok("void (x = 42);", {
    A.expr_stmt(A.void_(A.bin("=", A.id("x"), A.num(42)))),
  })
end)

test("parse void with object literal", function()
  assert_parse_ok("void {a: 1};", {
    A.expr_stmt(A.void_(A.obj({ A.prop(A.id("a"), A.num(1)) }))),
  })
end)

test("parse void with array literal", function()
  assert_parse_ok("void [1, 2];", {
    A.expr_stmt(A.void_(A.arr({ A.num(1), A.num(2) }))),
  })
end)

-- void with other unary operators
test("parse void !x", function()
  assert_parse_ok("void !x;", {
    A.expr_stmt(A.void_(A.una("!", A.id("x")))),
  })
end)

test("parse void -x", function()
  assert_parse_ok("void -x;", {
    A.expr_stmt(A.void_(A.una("-", A.id("x")))),
  })
end)

test("parse !void 0 (unary NOT of void)", function()
  assert_parse_ok("!void 0;", {
    A.expr_stmt(A.una("!", A.void_(A.num(0)))),
  })
end)

test("parse -void 0 (unary minus of void)", function()
  assert_parse_ok("-void 0;", {
    A.expr_stmt(A.una("-", A.void_(A.num(0)))),
  })
end)

-- void in binary expressions
test("parse void 0 + 1", function()
  assert_parse_ok("void 0 + 1;", {
    A.expr_stmt(A.bin("+", A.void_(A.num(0)), A.num(1))),
  })
end)

test("parse void 0 === undefined", function()
  assert_parse_ok("void 0 === undefined;", {
    A.expr_stmt(A.bin("===", A.void_(A.num(0)), A.undef())),
  })
end)

-- void in variable declaration
test("parse let x = void 0", function()
  assert_parse_ok("let x = void 0;", {
    A.let("x", A.void_(A.num(0))),
  })
end)

-- void in ternary
test("parse void 0 ? 1 : 0 (void in ternary condition)", function()
  assert_parse_ok("void 0 ? 1 : 0;", {
    A.expr_stmt(A.ternary(A.void_(A.num(0)), A.num(1), A.num(0))),
  })
end)

-- void in assignment RHS
test("parse result = void 0", function()
  assert_parse_ok("result = void 0;", {
    A.expr_stmt(A.bin("=", A.id("result"), A.void_(A.num(0)))),
  })
end)

-- void in return
test("parse return void 0", function()
  assert_parse_ok("function f() { return void 0; }", {
    A.func("f", {}, A.block({ A.ret(A.void_(A.num(0))) })),
  })
end)

-- void in if condition
test("parse void in if condition", function()
  assert_parse_ok("if (void 0) { x; }", {
    A.if_(A.void_(A.num(0)), A.block({ A.expr_stmt(A.id("x")) })),
  })
end)

-- void with typeof/delete interaction
test("parse void typeof x", function()
  assert_parse_ok("void typeof x;", {
    A.expr_stmt(A.void_(A.typeof_(A.id("x")))),
  })
end)

test("parse typeof void 0", function()
  assert_parse_ok("typeof void 0;", {
    A.expr_stmt(A.typeof_(A.void_(A.num(0)))),
  })
end)

test("parse void delete x", function()
  assert_parse_ok("void delete x;", {
    A.expr_stmt(A.void_(A.del(A.id("x")))),
  })
end)

-- void is a keyword not an identifier
test("void is a keyword not an identifier", function()
  assert_tok("void", 1, "void", "void")
  assert_tok("void", 1, "void")
end)

-- void as statement without semicolon (ASI)
test("parse void 0 without semicolon (EOF)", function()
  assert_parse_ok("void 0", {
    A.expr_stmt(A.void_(A.num(0))),
  })
end)

test("parse void 0 followed by let (ASI)", function()
  assert_parse_ok("void 0\nlet y = 1;", {
    A.expr_stmt(A.void_(A.num(0))),
    A.let("y", A.num(1)),
  })
end)

-- Error cases
test("error: void with no operand", function()
  assert_parse_fail("void", nil)
end)

test("error: void at end of program with semicolon", function()
  assert_parse_fail("void;", nil)
end)

test("error: void followed by semicolon", function()
  assert_parse_fail("void ;", nil)
end)

test("error: void followed by closing paren", function()
  assert_parse_fail("(void)", nil)
end)

test("error: void followed by operator", function()
  assert_parse_fail("void +;", nil)
end)

-- ============================================================================
-- SUMMARY
-- ============================================================================
