local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail

describe("trailing comma in call arguments", function()
  it("foo(a,) — single arg with trailing comma", function()
    assert_parse_ok("foo(a,);", {
      A.expr_stmt(A.call(A.id("foo"), { A.id("a") })),
    })
  end)

  it("foo(a, b,) — multiple args with trailing comma", function()
    assert_parse_ok("foo(a, b,);", {
      A.expr_stmt(A.call(A.id("foo"), { A.id("a"), A.id("b") })),
    })
  end)

  it("foo(a, b, c,) — three args with trailing comma", function()
    assert_parse_ok("foo(a, b, c,);", {
      A.expr_stmt(A.call(A.id("foo"), { A.id("a"), A.id("b"), A.id("c") })),
    })
  end)

  it("foo() — empty args (regression)", function()
    assert_parse_ok("foo();", {
      A.expr_stmt(A.call(A.id("foo"), {})),
    })
  end)

  it("foo(a) — single arg without trailing comma (regression)", function()
    assert_parse_ok("foo(a);", {
      A.expr_stmt(A.call(A.id("foo"), { A.id("a") })),
    })
  end)

  it("new Foo(a,) — new expression with trailing comma", function()
    assert_parse_ok("new Foo(a,);", {
      A.expr_stmt(A.new_expr(A.id("Foo"), { A.id("a") })),
    })
  end)

  it("new Foo(a, b,) — new expression with multiple args + trailing comma", function()
    assert_parse_ok("new Foo(a, b,);", {
      A.expr_stmt(A.new_expr(A.id("Foo"), { A.id("a"), A.id("b") })),
    })
  end)

  it("a?.b(c,) — optional chaining call with trailing comma", function()
    assert_parse_ok("a?.b(c,);", {
      A.expr_stmt({
        type = "ChainExpression",
        expression = A.id("a"),
        chain = {
          { kind = "optional-member", property = A.id("b"), computed = false },
          { kind = "optional-call", arguments = { A.id("c") } },
        },
      }),
    })
  end)

  it("a?.(c,) — optional chain call with trailing comma", function()
    assert_parse_ok("a?.(c,);", {
      A.expr_stmt({
        type = "ChainExpression",
        expression = A.id("a"),
        chain = {
          { kind = "optional-call", arguments = { A.id("c") } },
        },
      }),
    })
  end)

  it("foo(...args,) — spread with trailing comma", function()
    assert_parse_ok("foo(...args,);", {
      A.expr_stmt(A.call(A.id("foo"), { A.spread(A.id("args")) })),
    })
  end)
end)
