local P = require("test.helpers.parser")
local parser = require("ljs.parser")
local A = require("test.helpers.ast")
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail

describe("In Operator tests", function()
  it("parse string in object", function()
    assert_parse_ok('"x" in obj;', {
      A.expr_stmt(A.bin("in", A.str("x"), A.id("obj"))),
    })
  end)

  it("parse variable in object", function()
    assert_parse_ok("key in obj;", {
      A.expr_stmt(A.bin("in", A.id("key"), A.id("obj"))),
    })
  end)

  it("parse number in array", function()
    assert_parse_ok("0 in arr;", {
      A.expr_stmt(A.bin("in", A.num(0), A.id("arr"))),
    })
  end)

  it("parse member expression as left operand", function()
    local ast = parser.parse("obj.key in obj2;")
    assert(ast)
    local expr = ast.body[1].expression
    assert.are.equal("BinaryExpression", expr.type)
    assert.are.equal("in", expr.operator)
    assert.are.equal("MemberExpression", expr.left.type)
    assert.are.equal("obj2", expr.right.name)
  end)

  it("parse member expression as right operand", function()
    local ast = parser.parse('"x" in obj.prop;')
    assert(ast)
    local expr = ast.body[1].expression
    assert.are.equal("BinaryExpression", expr.type)
    assert.are.equal("in", expr.operator)
    assert.are.equal("MemberExpression", expr.right.type)
  end)

  it("parse object literal as right operand", function()
    local ast = parser.parse('"x" in {a: 1};')
    assert(ast)
    local expr = ast.body[1].expression
    assert.are.equal("BinaryExpression", expr.type)
    assert.are.equal("in", expr.operator)
    assert.are.equal("ObjectExpression", expr.right.type)
  end)

  it("in at precedence 3 (same as ===), left-associative", function()
    assert_parse_ok('"x" in obj === true;', {
      A.expr_stmt(A.bin("===", A.bin("in", A.str("x"), A.id("obj")), A.bool(true))),
    })
  end)

  it("in + is left-associative: a in b in c", function()
    assert_parse_ok("a in b in c;", {
      A.expr_stmt(A.bin("in", A.bin("in", A.id("a"), A.id("b")), A.id("c"))),
    })
  end)

  it("+ binds tighter than in", function()
    assert_parse_ok('1 + "x" in obj;', {
      A.expr_stmt(A.bin("in", A.bin("+", A.num(1), A.str("x")), A.id("obj"))),
    })
  end)

  it("in in && expression", function()
    assert_parse_ok('"x" in a && "y" in b;', {
      A.expr_stmt(
        A.bin("&&", A.bin("in", A.str("x"), A.id("a")), A.bin("in", A.str("y"), A.id("b")))
      ),
    })
  end)

  it("in in if condition", function()
    local ast = parser.parse('if ("x" in obj) { y; }')
    assert(ast)
    local if_stmt = ast.body[1]
    assert.are.equal("IfStatement", if_stmt.type)
    assert.are.equal("BinaryExpression", if_stmt.test.type)
    assert.are.equal("in", if_stmt.test.operator)
  end)

  it("in in ternary", function()
    assert_parse_ok('"x" in obj ? 1 : 0;', {
      A.expr_stmt(A.ternary(A.bin("in", A.str("x"), A.id("obj")), A.num(1), A.num(0))),
    })
  end)

  it("in in variable init", function()
    assert_parse_ok('let has = "x" in obj;', {
      A.let("has", A.bin("in", A.str("x"), A.id("obj"))),
    })
  end)

  it("in negated", function()
    assert_parse_ok('!("x" in obj);', {
      A.expr_stmt(A.una("!", A.bin("in", A.str("x"), A.id("obj")))),
    })
  end)

  it("in in parenthesized expression", function()
    assert_parse_ok('("x" in obj);', {
      A.expr_stmt(A.bin("in", A.str("x"), A.id("obj"))),
    })
  end)

  it("in in while condition", function()
    local ast = parser.parse('while ("x" in obj) { break; }')
    assert(ast)
    assert.are.equal("WhileStatement", ast.body[1].type)
    assert.are.equal("in", ast.body[1].test.operator)
  end)

  it("in in return statement", function()
    local ast = parser.parse('function f() { return "x" in obj; }')
    assert(ast)
    local ret = ast.body[1].body.body[1]
    assert.are.equal("ReturnStatement", ret.type)
    assert.are.equal("in", ret.argument.operator)
  end)

  it("for (key in obj) is still ForInStatement", function()
    local ast = parser.parse("for (key in obj) { key; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("Identifier", f.left.type)
    assert.are.equal("key", f.left.name)
    assert.are.equal("obj", f.right.name)
  end)

  it("for (let key in obj) is still ForInStatement", function()
    local ast = parser.parse("for (let key in obj) { key; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("VariableDeclaration", f.left.type)
  end)

  it("for (const k in obj) is still ForInStatement", function()
    local ast = parser.parse("for (const k in obj) { k; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("const", f.left.kind)
  end)

  it("for with in inside parens is C-style for", function()
    local ast = parser.parse('for (("x" in obj); ; ) { break; }')
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("ExpressionStatement", f.init.type)
    assert.are.equal("in", f.init.expression.operator)
  end)

  it("for-in with multiple declarators still errors", function()
    assert_parse_fail("for (let x, y in obj) { }", "single variable")
  end)

  it("for-in with initializer still errors", function()
    assert_parse_fail("for (let x = 1 in obj) { }", "initializer")
  end)

  it("for-in with const and initializer still errors", function()
    assert_parse_fail("for (const x = 1 in obj) { }", "initializer")
  end)

  it("error: bare in keyword in expression position", function()
    assert_parse_fail("in;", nil)
  end)

  it("error: let in = 5 (in is keyword)", function()
    assert_parse_fail("let in = 5", nil)
  end)

  it("error: in without right operand", function()
    assert_parse_fail('"x" in;', nil)
  end)
end)
