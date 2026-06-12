local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local ast = require("ljs.ast")
local assert_parse_ok = P.assert_parse_ok

describe("Spread tests", function()
  local function spread(arg)
    return { type = ast.TYPE_SPREAD_ELEMENT, argument = arg }
  end

  it("parse array with single spread element [...a]", function()
    assert_parse_ok("[...a]", {
      A.expr_stmt(A.arr({ spread(A.id("a")) })),
    })
  end)

  it("parse array with spread and literals [1, ...a]", function()
    assert_parse_ok("[1, ...a]", {
      A.expr_stmt(A.arr({ A.num(1), spread(A.id("a")) })),
    })
  end)

  it("parse array with spread in middle [1, ...a, 3]", function()
    assert_parse_ok("[1, ...a, 3]", {
      A.expr_stmt(A.arr({ A.num(1), spread(A.id("a")), A.num(3) })),
    })
  end)

  it("parse function call with spread fn(...a)", function()
    assert_parse_ok("fn(...a)", {
      A.expr_stmt(A.call(A.id("fn"), { spread(A.id("a")) })),
    })
  end)

  it("parse function call with mixed args fn(1, ...a, 2)", function()
    assert_parse_ok("fn(1, ...a, 2)", {
      A.expr_stmt(A.call(A.id("fn"), { A.num(1), spread(A.id("a")), A.num(2) })),
    })
  end)

  it("parse new expression with spread new Fn(...a)", function()
    assert_parse_ok("new Fn(...a)", {
      A.expr_stmt(A.new_expr(A.id("Fn"), { spread(A.id("a")) })),
    })
  end)

  it("parse method call with spread obj.fn(...a)", function()
    assert_parse_ok("obj.fn(...a)", {
      A.expr_stmt(A.call(A.member(A.id("obj"), A.id("fn")), { spread(A.id("a")) })),
    })
  end)

  it("parse chained call with spread fn(...a)(...b)", function()
    assert_parse_ok("fn(...a)(...b)", {
      A.expr_stmt(A.call(A.call(A.id("fn"), { spread(A.id("a")) }), { spread(A.id("b")) })),
    })
  end)
end)

describe("Object spread tests", function()
  local function spread(arg)
    return { type = ast.TYPE_SPREAD_ELEMENT, argument = arg }
  end

  it("parse object with single spread {...a}", function()
    assert_parse_ok("({...a})", {
      A.expr_stmt(A.obj({ spread(A.id("a")) })),
    })
  end)

  it("parse object with spread and property {a:1, ...b}", function()
    assert_parse_ok("({a:1, ...b})", {
      A.expr_stmt(A.obj({ A.prop(A.id("a"), A.num(1)), spread(A.id("b")) })),
    })
  end)

  it("parse object with spread first then property {...b, c:2}", function()
    assert_parse_ok("({...b, c:2})", {
      A.expr_stmt(A.obj({ spread(A.id("b")), A.prop(A.id("c"), A.num(2)) })),
    })
  end)

  it("parse object with multiple spreads {...a, ...b}", function()
    assert_parse_ok("({...a, ...b})", {
      A.expr_stmt(A.obj({ spread(A.id("a")), spread(A.id("b")) })),
    })
  end)

  it("parse object with computed key and spread {[k]:5, ...a}", function()
    assert_parse_ok("({[k]:5, ...a})", {
      A.expr_stmt(A.obj({ A.prop_c(A.id("k"), A.num(5)), spread(A.id("a")) })),
    })
  end)
end)
