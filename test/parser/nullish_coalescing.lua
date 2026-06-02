local T = require("test.ljs_test")
local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local test, assert_table_eq = T.test, T.assert_table_eq
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail

test("parse null ?? 1 as binary expression", function()
  assert_parse_ok("null ?? 1;", {
    A.expr_stmt(A.bin("??", A.null(), A.num(1))),
  })
end)

test("parse undefined ?? 1 as binary expression", function()
  assert_parse_ok("undefined ?? 1;", {
    A.expr_stmt(A.bin("??", A.undef(), A.num(1))),
  })
end)

test("parse 0 ?? 1 as binary expression", function()
  assert_parse_ok("0 ?? 1;", {
    A.expr_stmt(A.bin("??", A.num(0), A.num(1))),
  })
end)

test("parse chained ?? left-to-right", function()
  assert_parse_ok("1 ?? 2 ?? 3;", {
    A.expr_stmt(A.bin("??", A.bin("??", A.num(1), A.num(2)), A.num(3))),
  })
end)

test("parse null ?? null ?? 3 chained", function()
  assert_parse_ok("null ?? null ?? 3;", {
    A.expr_stmt(A.bin("??", A.bin("??", A.null(), A.null()), A.num(3))),
  })
end)

test("parse (null || false) ?? 'fallback' with parens", function()
  assert_parse_ok('(null || false) ?? "fallback";', {
    A.expr_stmt(A.bin("??", A.bin("||", A.null(), A.bool(false)), A.str("fallback"))),
  })
end)

test("reject a ?? b || c without parens", function()
  assert_parse_fail("a ?? b || c;", "??")
end)

test("reject a || b ?? c without parens", function()
  assert_parse_fail("a || b ?? c;", "??")
end)

test("reject a && b ?? c without parens", function()
  assert_parse_fail("a && b ?? c;", "??")
end)

test("reject a ?? b && c without parens", function()
  assert_parse_fail("a ?? b && c;", "??")
end)

test("parse (a || b) ?? c with parens allowed", function()
  assert_parse_ok("(a || b) ?? c;", {
    A.expr_stmt(A.bin("??", A.bin("||", A.id("a"), A.id("b")), A.id("c"))),
  })
end)

test("parse a ?? (b || c) with parens allowed", function()
  assert_parse_ok("a ?? (b || c);", {
    A.expr_stmt(A.bin("??", A.id("a"), A.bin("||", A.id("b"), A.id("c")))),
  })
end)
