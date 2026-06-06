local P = require("test.helpers.parser")
local parser = require("ljs.parser")
local A = require("test.helpers.ast")
local assert_tok, assert_parse_ok, assert_parse_fail =
  P.assert_tok, P.assert_parse_ok, P.assert_parse_fail

describe("Do While tests", function()
  it("tokenize: 'do' not confused with identifier prefix", function()
    assert_tok("doSomething", 1, "Identifier", "doSomething")
  end)

  it("parse do...while basic with braces", function()
    assert_parse_ok("do { y; } while (x);", {
      A.do_while(A.block({ A.expr_stmt(A.id("y")) }), A.id("x")),
    })
  end)

  it("parse do...while without braces", function()
    assert_parse_ok("do y = y + 1; while (x < 10);", {
      A.do_while(
        A.expr_stmt(A.bin("=", A.id("y"), A.bin("+", A.id("y"), A.num(1)))),
        A.bin("<", A.id("x"), A.num(10))
      ),
    })
  end)

  it("parse do...while without trailing semicolon", function()
    local ast = parser.parse("do { y; } while (x)")
    assert(ast)
    assert.are.equal("DoWhileStatement", ast.body[1].type)
    assert.are.equal("x", ast.body[1].test.name)
  end)

  it("parse do...while with trailing semicolon", function()
    local ast = parser.parse("do { y; } while (x);")
    assert(ast)
    assert.are.equal("DoWhileStatement", ast.body[1].type)
    assert.are.equal(1, #ast.body)
  end)

  it("parse do...while with complex binary test", function()
    local ast = parser.parse("do { y; } while (a + b > 0);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal(">", dw.test.operator)
    assert.are.equal("+", dw.test.left.operator)
  end)

  it("parse do...while with logical test", function()
    local ast = parser.parse("do { y; } while (a && b);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("&&", dw.test.operator)
  end)

  it("parse do...while with unary negation test", function()
    assert_parse_ok("do { y; } while (!done);", {
      A.do_while(A.block({ A.expr_stmt(A.id("y")) }), A.una("!", A.id("done"))),
    })
  end)

  it("parse do...while with strict inequality test", function()
    local ast = parser.parse("do { y; } while (x !== 0);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("!==", dw.test.operator)
  end)

  it("parse do...while with call expression as test", function()
    local ast = parser.parse("do { y; } while (shouldContinue());")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("CallExpression", dw.test.type)
    assert.are.equal("shouldContinue", dw.test.callee.name)
  end)

  it("parse do...while with member expression as test", function()
    local ast = parser.parse("do { y; } while (obj.active);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("MemberExpression", dw.test.type)
    assert.are.equal("obj", dw.test.object.name)
    assert.are.equal("active", dw.test.property.name)
  end)

  it("parse do...while with ternary as test", function()
    local ast = parser.parse("do { y; } while (flag ? true : false);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("ConditionalExpression", dw.test.type)
    assert.are.equal("flag", dw.test.test.name)
    assert.are.equal(true, dw.test.consequent.value)
    assert.are.equal(false, dw.test.alternate.value)
  end)

  it("parse do...while with number literal as test", function()
    local ast = parser.parse("do { y; } while (1);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("NumberLiteral", dw.test.type)
    assert.are.equal(1, dw.test.value)
  end)

  it("parse do...while body with multiple statements", function()
    local ast = parser.parse("do { x = x + 1; y = y + 1; } while (x < 10);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("BlockStatement", dw.body.type)
    assert.are.equal(2, #dw.body.body)
  end)

  it("parse do...while body is if statement", function()
    local ast = parser.parse("do if (a) { x; } while (b);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("IfStatement", dw.body.type)
    assert.are.equal("a", dw.body.test.name)
  end)

  it("parse do...while body is while loop", function()
    local ast = parser.parse("do while (a) { x; } while (b);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("WhileStatement", dw.body.type)
    assert.are.equal("a", dw.body.test.name)
  end)

  it("parse do...while body is another do...while", function()
    local ast = parser.parse("do do { x; } while (a); while (b);")
    assert(ast)
    local outer = ast.body[1]
    assert.are.equal("DoWhileStatement", outer.type)
    assert.are.equal("b", outer.test.name)
    assert.are.equal("DoWhileStatement", outer.body.type)
    assert.are.equal("a", outer.body.test.name)
  end)

  it("parse do...while body is for loop", function()
    local ast = parser.parse("do for (let i = 0; i < 5; i = i + 1) { x; } while (b);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("ForStatement", dw.body.type)
  end)

  it("parse do...while body is throw", function()
    local ast = parser.parse("do throw e; while (false);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("ThrowStatement", dw.body.type)
  end)

  it("parse do...while body is try/catch", function()
    local ast = parser.parse("do try { x; } catch (e) { y; } while (b);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("TryStatement", dw.body.type)
  end)

  it("parse do...while body is variable declaration", function()
    local ast = parser.parse("do let x = 1; while (b);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("VariableDeclaration", dw.body.type)
  end)

  it("parse do...while body is return", function()
    local ast = parser.parse("do return x; while (b);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("ReturnStatement", dw.body.type)
  end)

  it("parse do...while body is update expression", function()
    assert_parse_ok("do x++; while (y < 10);", {
      A.do_while(A.expr_stmt(A.update("++", A.id("x"), false)), A.bin("<", A.id("y"), A.num(10))),
    })
  end)

  it("parse do...while inside while", function()
    local ast = parser.parse("while (a) { do { x; } while (b); }")
    assert(ast)
    local outer = ast.body[1]
    assert.are.equal("WhileStatement", outer.type)
    assert.are.equal("BlockStatement", outer.body.type)
    local inner = outer.body.body[1]
    assert.are.equal("DoWhileStatement", inner.type)
    assert.are.equal("b", inner.test.name)
  end)

  it("parse do...while inside if", function()
    local ast = parser.parse("if (a) { do { x; } while (b); }")
    assert(ast)
    local ifs = ast.body[1]
    assert.are.equal("IfStatement", ifs.type)
    local inner = ifs.consequent.body[1]
    assert.are.equal("DoWhileStatement", inner.type)
  end)

  it("parse do...while inside for", function()
    local ast = parser.parse("for (;;) { do { x; } while (b); }")
    assert(ast)
    local outer = ast.body[1]
    assert.are.equal("ForStatement", outer.type)
    local inner = outer.body.body[1]
    assert.are.equal("DoWhileStatement", inner.type)
  end)

  it("parse do...while inside function", function()
    local ast = parser.parse("function f() { do { x; } while (b); }")
    assert(ast)
    local fn = ast.body[1]
    assert.are.equal("FunctionDeclaration", fn.type)
    local inner = fn.body.body[1]
    assert.are.equal("DoWhileStatement", inner.type)
  end)

  it("parse multiple do...while in sequence", function()
    local ast = parser.parse("do { a; } while (x); do { b; } while (y);")
    assert(ast)
    assert.are.equal(2, #ast.body)
    assert.are.equal("DoWhileStatement", ast.body[1].type)
    assert.are.equal("x", ast.body[1].test.name)
    assert.are.equal("DoWhileStatement", ast.body[2].type)
    assert.are.equal("y", ast.body[2].test.name)
  end)

  it("parse do...while with compound expression in body", function()
    local ast = parser.parse("do { let x = 1; x; } while (true);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("DoWhileStatement", dw.type)
    assert.are.equal("BlockStatement", dw.body.type)
    assert.are.equal(2, #dw.body.body)
    assert.are.equal("VariableDeclaration", dw.body.body[1].type)
    assert.are.equal(true, dw.test.value)
  end)

  it("parse do...while with assignment expression test", function()
    local ast = parser.parse("do { x; } while (n = n - 1);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("BinaryExpression", dw.test.type)
    assert.are.equal("=", dw.test.operator)
  end)

  it("parse do...while with compound assignment test", function()
    local ast = parser.parse("do { x; } while (n -= 1);")
    assert(ast)
    local dw = ast.body[1]
    assert.are.equal("-=", dw.test.operator)
  end)

  it("parse error: do...while missing while keyword", function()
    assert_parse_fail("do { x; }", "while")
  end)

  it("parse error: do...while missing parens around test", function()
    assert_parse_fail("do { x; } while x;", "Expected (")
  end)

  it("parse error: do...while missing test expression", function()
    assert_parse_fail("do { x; } while ();", "Unexpected token")
  end)

  it("parse error: do...while missing closing paren", function()
    assert_parse_fail("do { x; } while (y", ")")
  end)

  it("parse error: do...while missing body", function()
    assert_parse_fail("do while (y);", nil)
  end)

  it("parse error: do at EOF", function()
    assert_parse_fail("do", nil)
  end)

  it("parse error: do { at EOF", function()
    assert_parse_fail("do {", nil)
  end)

  it("parse error: do with closing brace without opening", function()
    assert_parse_fail("do } while (x);", nil)
  end)

  it("parse error: while without parens after do body", function()
    assert_parse_fail("do { x; } while;", "Expected (")
  end)

  it("parse error: do body block then while at EOF", function()
    assert_parse_fail("do { x; } while", nil)
  end)

  it("parse error: do inside object literal", function()
    assert_parse_fail("let o = { a: do { } while (x) };", nil)
  end)

  it("parse for...of", function()
    assert_parse_ok("for (let x of arr) { console.log(x); }", {
      A.for_of(
        A.var_decl("let", { A.declarator(A.id("x")) }),
        A.id("arr"),
        A.block({
          A.expr_stmt(A.call(A.member(A.id("console"), A.id("log")), { A.id("x") })),
        })
      ),
    })
  end)
end)
