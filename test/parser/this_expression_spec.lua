local H = require("test.helpers.parser")
local A = require("test.helpers.ast")
local assert_parse_ok = H.assert_parse_ok

describe("This Expression tests", function()
  it("this as primary expression", function()
    assert_parse_ok("this;", {
      A.expr_stmt(A.this_()),
    })
  end)

  it("this in member expression", function()
    assert_parse_ok("this.x;", {
      A.expr_stmt(A.member(A.this_(), A.id("x"))),
    })
  end)

  it("this in method call", function()
    assert_parse_ok("this.method();", {
      A.expr_stmt(A.call(A.member(A.this_(), A.id("method")), {})),
    })
  end)

  it("this in binary expression", function()
    assert_parse_ok("this + 1;", {
      A.expr_stmt(A.bin("+", A.this_(), A.num(1))),
    })
  end)

  it("this in assignment", function()
    assert_parse_ok("let x = this;", { A.let("x", A.this_()) })
  end)

  it("typeof this", function()
    assert_parse_ok("typeof this;", {
      A.expr_stmt(A.typeof_(A.this_())),
    })
  end)

  it("this in return statement", function()
    assert_parse_ok("function f() { return this; }", {
      A.func("f", {}, A.block({ A.ret(A.this_()) })),
    })
  end)
end)
