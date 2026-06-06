local P = require("test.helpers.parser")
local parser = require("ljs.parser")
local A = require("test.helpers.ast")
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail
local tok, assert_tok, assert_tokenize_fail = P.tok, P.assert_tok, P.assert_tokenize_fail

describe("For Loops tests", function()
  it("parse for...in with let", function()
    assert_parse_ok("for (let key in obj) { console.log(key); }", {
      A.for_in(
        A.let("key"),
        A.id("obj"),
        A.block({
          A.expr_stmt(A.call(A.member(A.id("console"), A.id("log")), { A.id("key") })),
        })
      ),
    })
  end)

  it("parse for...in with const", function()
    assert_parse_ok("for (const k in obj) { k; }", {
      A.for_in(
        A.const("k"),
        A.id("obj"),
        A.block({
          A.expr_stmt(A.id("k")),
        })
      ),
    })
  end)

  it("parse for...in with var (preserves kind)", function()
    local ast = parser.parse("for (var k in obj) { k; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("VariableDeclaration", f.left.type)
    assert.are.equal("var", f.left.kind)
    assert.are.equal("k", f.left.declarations[1].name.name)
    assert.are.equal("obj", f.right.name)
  end)

  it("parse for...in with expression left (no declaration)", function()
    local ast = parser.parse("for (key in obj) { key; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("Identifier", f.left.type)
    assert.are.equal("key", f.left.name)
    assert.are.equal("obj", f.right.name)
  end)

  it("parse for...in without body braces", function()
    local ast = parser.parse("for (let k in obj) f(k);")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("ExpressionStatement", f.body.type)
  end)

  it("parse for...in with object literal right", function()
    local ast = parser.parse("for (let k in {a: 1, b: 2}) { k; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("ObjectExpression", f.right.type)
    assert.are.equal(2, #f.right.properties)
  end)

  it("parse for...in with member expression right", function()
    local ast = parser.parse("for (let k in obj.prop) { k; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("MemberExpression", f.right.type)
  end)

  it("parse for...in with computed member expression right", function()
    local ast = parser.parse("for (let k in obj[key]) { k; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("MemberExpression", f.right.type)
    assert.are.equal(true, f.right.computed)
  end)

  it("parse nested for...in", function()
    local ast = parser.parse("for (let k in obj) { for (let j in arr) { x; } }")
    assert(ast)
    local outer = ast.body[1]
    assert.are.equal("ForInStatement", outer.type)
    local inner = outer.body.body[1]
    assert.are.equal("ForInStatement", inner.type)
  end)

  it("parse for...in body uses key with bracket access", function()
    local ast = parser.parse("for (let k in obj) { obj[k]; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    local expr = f.body.body[1].expression
    assert.are.equal("MemberExpression", expr.type)
    assert.are.equal(true, expr.computed)
    assert.are.equal("k", expr.property.name)
  end)

  it("error: for-in with multiple declarators", function()
    assert_parse_fail("for (let x, y in obj) { }", "single variable")
  end)

  it("error: for-in with initializer", function()
    assert_parse_fail("for (let x = 1 in obj) { }", "initializer")
  end)

  it("error: for-in with const and initializer", function()
    assert_parse_fail("for (const x = 1 in obj) { }", "initializer")
  end)

  it("error: for-in missing right expression", function()
    assert_parse_fail("for (let x in) { }", nil)
  end)

  it("error: for-in with in as variable name", function()
    assert_parse_fail("for (let in in obj) { }", nil)
  end)

  it("error: let in = 5 (in is keyword)", function()
    assert_parse_fail("let in = 5", nil)
  end)

  it("error: for-in missing body", function()
    assert_parse_fail("for (let x in obj) ", "Unexpected token")
  end)

  it("parse for(;;) infinite loop", function()
    local ast = parser.parse("for (;;) { x; }")
    assert(ast)
    assert.are.equal("ForStatement", ast.body[1].type)
    assert.are.equal(nil, ast.body[1].init)
    assert.are.equal(nil, ast.body[1].test)
    assert.are.equal(nil, ast.body[1].update)
    assert.are.equal("BlockStatement", ast.body[1].body.type)
  end)

  it("parse for with full clauses", function()
    local ast = parser.parse("for (let i = 0; i < 10; i = i + 1) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("VariableDeclaration", f.init.type)
    assert.are.equal("let", f.init.kind)
    assert.are.equal("i", f.init.declarations[1].name.name)
    assert.are.equal(0, f.init.declarations[1].init.value)
    assert.are.equal("BinaryExpression", f.test.type)
    assert.are.equal("<", f.test.operator)
    assert.are.equal("BinaryExpression", f.update.type)
    assert.are.equal("=", f.update.operator)
  end)

  it("parse for with expression init", function()
    local ast = parser.parse("for (i = 0; i < 10; i = i + 1) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("ExpressionStatement", f.init.type)
    assert.are.equal("BinaryExpression", f.init.expression.type)
    assert.are.equal("=", f.init.expression.operator)
    assert.are.equal("i", f.init.expression.left.name)
  end)

  it("parse for with only init + test", function()
    local ast = parser.parse("for (let x = 1; x < 5; ) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("VariableDeclaration", f.init.type)
    assert.are.equal("BinaryExpression", f.test.type)
    assert.are.equal(nil, f.update)
  end)

  it("parse for with only test + update", function()
    local ast = parser.parse("for (; x < 10; x = x + 1) { y; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal(nil, f.init)
    assert.are.equal("BinaryExpression", f.test.type)
    assert.are.equal("BinaryExpression", f.update.type)
  end)

  it("parse for with only update", function()
    local ast = parser.parse("for (;; x = x + 1) { y; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal(nil, f.init)
    assert.are.equal(nil, f.test)
    assert.are.equal("BinaryExpression", f.update.type)
  end)

  it("parse for with only init", function()
    local ast = parser.parse("for (let x = 1; ; ) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("VariableDeclaration", f.init.type)
    assert.are.equal(nil, f.test)
    assert.are.equal(nil, f.update)
  end)

  it("parse for with only test (while-like)", function()
    local ast = parser.parse("for (; x < 10; ) { y; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal(nil, f.init)
    assert.are.equal("BinaryExpression", f.test.type)
    assert.are.equal(nil, f.update)
  end)

  it("parse for without body braces", function()
    local ast = parser.parse("for (;;) x;")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("ExpressionStatement", f.body.type)
  end)

  it("parse nested for loops", function()
    local ast = parser.parse("for (;;) { for (;;) { x; } }")
    assert(ast)
    local outer = ast.body[1]
    assert.are.equal("ForStatement", outer.type)
    assert.are.equal("BlockStatement", outer.body.type)
    local inner = outer.body.body[1]
    assert.are.equal("ForStatement", inner.type)
  end)

  it("parse for with const init", function()
    local ast = parser.parse("for (const x = 1; x < 5; x = x + 1) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("const", f.init.kind)
  end)

  it("parse for with logical test", function()
    local ast = parser.parse("for (; a > 0 && b < 10; ) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("BinaryExpression", f.test.type)
    assert.are.equal("&&", f.test.operator)
  end)

  it("parse for with multiple declarators in init", function()
    local ast = parser.parse("for (let i = 0, j = 10; i < j; i = i + 1) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("VariableDeclaration", f.init.type)
    assert.are.equal(2, #f.init.declarations)
    assert.are.equal("i", f.init.declarations[1].name.name)
    assert.are.equal("j", f.init.declarations[2].name.name)
  end)

  it("parse for...of still works (regression)", function()
    assert_parse_ok("for (let x of arr) { x; }", {
      A.for_of(
        A.let("x"),
        A.id("arr"),
        A.block({
          A.expr_stmt(A.id("x")),
        })
      ),
    })
  end)

  it("for-of with const still works (regression)", function()
    assert_parse_ok("for (const x of arr) { x; }", {
      A.for_of(
        A.const("x"),
        A.id("arr"),
        A.block({
          A.expr_stmt(A.id("x")),
        })
      ),
    })
  end)

  it("for-of with array destructuring left (no declaration)", function()
    assert_parse_ok("let a, b; for ([a, b] of arr) { a; }", {
      A.var_decl("let", { A.declarator(A.id("a")), A.declarator(A.id("b")) }),
      A.for_of(
        { type = "ArrayPattern", elements = { A.id("a"), A.id("b") } },
        A.id("arr"),
        A.block({ A.expr_stmt(A.id("a")) })
      ),
    })
  end)

  it("for-in with array destructuring left (no declaration)", function()
    assert_parse_ok("let a; for ([a] in obj) { a; }", {
      A.var_decl("let", { A.declarator(A.id("a")) }),
      A.for_in(
        { type = "ArrayPattern", elements = { A.id("a") } },
        A.id("obj"),
        A.block({ A.expr_stmt(A.id("a")) })
      ),
    })
  end)

  it("error: for missing body", function()
    assert_parse_fail("for (;;) ", "Unexpected token")
  end)

  it("error: for missing closing paren", function()
    assert_parse_fail("for (; ; ", "Unexpected token")
  end)

  it("error: for missing open paren", function()
    assert_parse_fail("for ; ; ) { }", "(")
  end)

  it("error: for with let in test position", function()
    assert_parse_fail("for (; let x = 1; ) { }", nil)
  end)

  it("error: for with extra semicolons (four)", function()
    assert_parse_fail("for (;;;) { }", nil)
  end)

  it("error: for() with no contents", function()
    assert_parse_fail("for () { }", nil)
  end)

  it("error: for with expression but no semicolon or of", function()
    assert_parse_fail("for (x) { }", nil)
  end)

  it("parse for with var init (preserves kind)", function()
    local ast = parser.parse("for (var i = 0; i < 3; i = i + 1) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("VariableDeclaration", f.init.type)
    assert.are.equal("var", f.init.kind)
    assert.are.equal("i", f.init.declarations[1].name.name)
  end)

  it("parse for with i++ update", function()
    local ast = parser.parse("for (let i = 0; i < 10; i++) {}")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("UpdateExpression", f.update.type)
    assert.are.equal("++", f.update.operator)
    assert.are.equal(false, f.update.prefix)
    assert.are.equal("i", f.update.argument.name)
  end)

  it("parse for with --i update", function()
    local ast = parser.parse("for (let i = 10; i > 0; --i) {}")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("UpdateExpression", f.update.type)
    assert.are.equal("--", f.update.operator)
    assert.are.equal(true, f.update.prefix)
    assert.are.equal("i", f.update.argument.name)
  end)

  it("parse x++ as if condition", function()
    assert_parse_ok("if (x++) { y; }", {
      A.if_(
        A.update("++", A.id("x"), false),
        A.block({
          A.expr_stmt(A.id("y")),
        })
      ),
    })
  end)

  it("parse let x = y++ (as variable init)", function()
    assert_parse_ok("let x = y++;", {
      A.let("x", A.update("++", A.id("y"), false)),
    })
  end)

  it("parse f(x++) as call argument", function()
    assert_parse_ok("f(x++);", {
      A.expr_stmt(A.call(A.id("f"), {
        A.update("++", A.id("x"), false),
      })),
    })
  end)

  it("parse arr[x++] as computed property", function()
    assert_parse_ok("arr[x++];", {
      A.expr_stmt(A.member_c(A.id("arr"), A.update("++", A.id("x"), false))),
    })
  end)

  it("parse for...of with let array destructuring (#449)", function()
    local ast = parser.parse("for (let [a, b] of arr) { a; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForOfStatement", f.type)
    assert.are.equal("VariableDeclaration", f.left.type)
    assert.are.equal("let", f.left.kind)
    assert.are.equal("ArrayPattern", f.left.declarations[1].name.type)
    assert.are.equal("a", f.left.declarations[1].name.elements[1].name)
    assert.are.equal("b", f.left.declarations[1].name.elements[2].name)
  end)

  it("parse for...of with const object destructuring (#449)", function()
    local ast = parser.parse("for (const {x, y} of arr) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForOfStatement", f.type)
    assert.are.equal("VariableDeclaration", f.left.type)
    assert.are.equal("const", f.left.kind)
    assert.are.equal("ObjectPattern", f.left.declarations[1].name.type)
    assert.are.equal("x", f.left.declarations[1].name.properties[1].value.name)
    assert.are.equal("y", f.left.declarations[1].name.properties[2].value.name)
  end)

  it("parse for...of with var array destructuring (#449)", function()
    local ast = parser.parse("for (var [a, b] of arr) { a; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForOfStatement", f.type)
    assert.are.equal("VariableDeclaration", f.left.type)
    assert.are.equal("var", f.left.kind)
    assert.are.equal("ArrayPattern", f.left.declarations[1].name.type)
  end)

  it("parse for...in with let array destructuring (#449)", function()
    local ast = parser.parse("for (let [a] in obj) { a; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("VariableDeclaration", f.left.type)
    assert.are.equal("let", f.left.kind)
    assert.are.equal("ArrayPattern", f.left.declarations[1].name.type)
  end)

  it("parse for...in with let object destructuring (#449)", function()
    local ast = parser.parse("for (let {x} in obj) { x; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForInStatement", f.type)
    assert.are.equal("VariableDeclaration", f.left.type)
    assert.are.equal("let", f.left.kind)
    assert.are.equal("ObjectPattern", f.left.declarations[1].name.type)
  end)

  it("error: for with only one semicolon", function()
    assert_parse_fail("for (; ) { }", nil)
  end)

  it("error: for-of with multiple declarators (#758)", function()
    assert_parse_fail("for (var x, y of [1]) {}", "single variable")
  end)

  it("error: for-of with let multiple declarators (#758)", function()
    assert_parse_fail("for (let x, y of [1]) {}", "single variable")
  end)

  it("error: for-of with initializer (#758)", function()
    assert_parse_fail("for (let x = 1 of [1]) {}", "initializer")
  end)

  it("error: for-of with const and initializer (#758)", function()
    assert_parse_fail("for (const x = 1 of [1]) {}", "initializer")
  end)

  it("error: for-of with var and initializer (#758)", function()
    assert_parse_fail("for (var x = 1 of [1]) {}", "initializer")
  end)

  it("error: for-of with this as LHS (#758 #759)", function()
    assert_parse_fail("for (this of [1]) {}", "Invalid left-hand side")
  end)

  it("error: for-of with number literal as LHS (#758)", function()
    assert_parse_fail("for (1 of [1]) {}", "Invalid left-hand side")
  end)

  it("error: for-of with string literal as LHS (#758)", function()
    assert_parse_fail("for ('x' of [1]) {}", "Invalid left-hand side")
  end)

  it("error: for-of with function expression as LHS (#758)", function()
    assert_parse_fail("for (function f() {} of [1]) {}", "Invalid left-hand side")
  end)

  it("error: for-of with class expression as LHS (#758)", function()
    assert_parse_fail("for (class {} of [1]) {}", "Invalid left-hand side")
  end)

  it("error: for-of with binary expression as LHS (#758)", function()
    assert_parse_fail("for (a + b of [1]) {}", "Invalid left-hand side")
  end)

  it("error: for-in with this as LHS (#759)", function()
    assert_parse_fail("for (this in {}) {}", "Invalid left-hand side")
  end)

  it("error: for-in with number literal as LHS (#759)", function()
    assert_parse_fail("for (1 in {}) {}", "Invalid left-hand side")
  end)

  it("error: for-in with function expression as LHS (#759)", function()
    assert_parse_fail("for (function f() {} in {}) {}", "Invalid left-hand side")
  end)

  it("error: for-of with let as LHS (#758)", function()
    assert_parse_fail("for (let of [1]) {}", "for-of")
  end)

  it("error: for-of let bound name 'let' (#758)", function()
    assert_parse_fail("for (let let of [1]) {}", "let")
  end)

  it("error: for-in let bound name 'let' (#759)", function()
    assert_parse_fail("for (let let in {}) {}", "let")
  end)

  it("error: for-of const duplicate bound names (#758)", function()
    assert_parse_fail("for (const {a, a} of [1]) {}", "Duplicate")
  end)

  it("error: for-in const duplicate bound names (#759)", function()
    assert_parse_fail("for (const {a, a} in {}) {}", "Duplicate")
  end)

  it("error: for-of let duplicate bound names in array pattern (#758)", function()
    assert_parse_fail("for (let [a, a] of [1]) {}", "Duplicate")
  end)

  it("error: C-style for with uninitialized array destructuring (#451)", function()
    assert_parse_fail("for (let [a, b]; ; ) {}", "Missing initializer in destructuring declaration")
  end)

  it("error: C-style for with uninitialized object destructuring (#451)", function()
    assert_parse_fail("for (let {x}; ; ) {}", "Missing initializer in destructuring declaration")
  end)

  it("parse C-style for with destructuring init (#451)", function()
    local ast = parser.parse("for (let [a, b] = [1, 2]; ; ) { break; }")
    assert(ast)
    local f = ast.body[1]
    assert.are.equal("ForStatement", f.type)
    assert.are.equal("VariableDeclaration", f.init.type)
    assert.are.equal("ArrayPattern", f.init.declarations[1].name.type)
    assert.are.equal("ArrayExpression", f.init.declarations[1].init.type)
  end)
end)
