local T = require("test.ljs_test")
local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local test = T.test
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail

-- ============================================================================
-- new expression
-- ============================================================================

it("new Foo() — simple constructor call", function()
  assert_parse_ok("new Foo();", {
    A.expr_stmt(A.new_expr(A.id("Foo"), {})),
  })
end)

it("new Foo — no parens", function()
  assert_parse_ok("new Foo;", {
    A.expr_stmt(A.new_expr(A.id("Foo"), {})),
  })
end)

it("new Foo(a, b) — constructor with args", function()
  assert_parse_ok("new Foo(a, b);", {
    A.expr_stmt(A.new_expr(A.id("Foo"), { A.id("a"), A.id("b") })),
  })
end)

it("new Foo.bar() — member expression callee", function()
  assert_parse_ok("new Foo.bar();", {
    A.expr_stmt(A.new_expr(A.member(A.id("Foo"), A.id("bar")), {})),
  })
end)

it("new Foo.bar — member expression callee, no parens", function()
  assert_parse_ok("new Foo.bar;", {
    A.expr_stmt(A.new_expr(A.member(A.id("Foo"), A.id("bar")), {})),
  })
end)

it("new Foo().bar — postfix after new", function()
  assert_parse_ok("new Foo().bar;", {
    A.expr_stmt(A.member(A.new_expr(A.id("Foo"), {}), A.id("bar"))),
  })
end)

it("new Foo()() — call on new result", function()
  assert_parse_ok("new Foo()();", {
    A.expr_stmt(A.call(A.new_expr(A.id("Foo"), {}), {})),
  })
end)

it("new Foo.bar.baz() — chained member callee", function()
  assert_parse_ok("new Foo.bar.baz();", {
    A.expr_stmt(A.new_expr(A.member(A.member(A.id("Foo"), A.id("bar")), A.id("baz")), {})),
  })
end)

it("new Foo[0]() — computed member callee", function()
  assert_parse_ok("new Foo[0]();", {
    A.expr_stmt(A.new_expr(A.member_c(A.id("Foo"), A.num(0)), {})),
  })
end)

it("new Foo.bar(a).baz — member after new with args", function()
  assert_parse_ok("new Foo.bar(a).baz;", {
    A.expr_stmt(
      A.member(A.new_expr(A.member(A.id("Foo"), A.id("bar")), { A.id("a") }), A.id("baz"))
    ),
  })
end)

-- ============================================================================
-- instanceof
-- ============================================================================

it("x instanceof Foo — binary expression", function()
  assert_parse_ok("x instanceof Foo;", {
    A.expr_stmt(A.bin("instanceof", A.id("x"), A.id("Foo"))),
  })
end)

it("x instanceof Foo && y — precedence", function()
  assert_parse_ok("x instanceof Foo && y;", {
    A.expr_stmt(A.bin("&&", A.bin("instanceof", A.id("x"), A.id("Foo")), A.id("y"))),
  })
end)

it("x instanceof Foo === true — precedence with ===", function()
  assert_parse_ok("x instanceof Foo === true;", {
    A.expr_stmt(A.bin("===", A.bin("instanceof", A.id("x"), A.id("Foo")), A.bool(true))),
  })
end)

it("instanceof in for-loop init is allowed (not suppressed like 'in')", function()
  assert_parse_ok("for (let i = x instanceof Foo; i; i) { break; }", {
    A.for_(
      A.let("i", A.bin("instanceof", A.id("x"), A.id("Foo"))),
      A.id("i"),
      A.id("i"),
      A.block({ A.break_() })
    ),
  })
end)

-- ============================================================================
-- combination: new + instanceof
-- ============================================================================

it("new Foo() instanceof Bar", function()
  assert_parse_ok("new Foo() instanceof Bar;", {
    A.expr_stmt(A.bin("instanceof", A.new_expr(A.id("Foo"), {}), A.id("Bar"))),
  })
end)

-- ============================================================================
-- nested new expressions
-- ============================================================================

it("new new Foo() — basic nested new", function()
  assert_parse_ok("new new Foo();", {
    A.expr_stmt(A.new_expr(A.new_expr(A.id("Foo"), {}), {})),
  })
end)

it("new new Foo()() — outer new claims args", function()
  assert_parse_ok("new new Foo()();", {
    A.expr_stmt(A.new_expr(A.new_expr(A.id("Foo"), {}), {})),
  })
end)

it("new new Foo().bar() — member access on inner result", function()
  assert_parse_ok("new new Foo().bar();", {
    A.expr_stmt(A.new_expr(A.member(A.new_expr(A.id("Foo"), {}), A.id("bar")), {})),
  })
end)

it("new new Foo[0]() — computed member on inner result", function()
  assert_parse_ok("new new Foo[0]();", {
    A.expr_stmt(A.new_expr(A.new_expr(A.member_c(A.id("Foo"), A.num(0)), {}), {})),
  })
end)

it("new new new Foo() — triple nested new", function()
  assert_parse_ok("new new new Foo();", {
    A.expr_stmt(A.new_expr(A.new_expr(A.new_expr(A.id("Foo"), {}), {}), {})),
  })
end)

it("new new Foo().bar — member access without outer args", function()
  assert_parse_ok("new new Foo().bar;", {
    A.expr_stmt(A.new_expr(A.member(A.new_expr(A.id("Foo"), {}), A.id("bar")), {})),
  })
end)

-- ============================================================================
-- parse errors
-- ============================================================================

it("new with number literal — parses as NewExpression", function()
  assert_parse_ok("new 42;", {
    A.expr_stmt(A.new_expr(A.num(42), {})),
  })
end)

it("new with boolean literal — parses as NewExpression", function()
  assert_parse_ok("new true;", {
    A.expr_stmt(A.new_expr(A.bool(true), {})),
  })
end)

it("new with null literal — parses as NewExpression", function()
  assert_parse_ok("new null;", {
    A.expr_stmt(A.new_expr(A.null(), {})),
  })
end)

it("new with string literal — parses as NewExpression", function()
  assert_parse_ok("new 'hello';", {
    A.expr_stmt(A.new_expr(A.str("hello"), {})),
  })
end)

it("new with undefined literal — parses as NewExpression", function()
  assert_parse_ok("new undefined;", {
    A.expr_stmt(A.new_expr(A.undef(), {})),
  })
end)

it("new with parenthesized expression — parses as NewExpression", function()
  assert_parse_ok("new (Foo)();", {
    A.expr_stmt(A.new_expr(A.id("Foo"), {})),
  })
end)
