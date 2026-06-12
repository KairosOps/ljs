local parser = require("ljs.parser")

describe("Location tests", function()
  local function parse_ok(source)
    local ast, err = parser.parse(source)
    if not ast then
      error("parse failed: " .. tostring(err))
    end
    return ast
  end

  local function has_loc(node, msg)
    msg = msg or node.type
    assert.are.equal("number", type(node.line), msg .. " .line type")
    assert.are.equal("number", type(node.col), msg .. " .col type")
    assert(node.line >= 1, msg .. " line >= 1")
    assert(node.col >= 1, msg .. " col >= 1")
  end

  local function walk_check_loc(node, path)
    path = path or "root"
    if type(node) ~= "table" then
      return
    end
    if node.type then
      has_loc(node, path .. "(" .. node.type .. ")")
    end
    for k, v in pairs(node) do
      if type(v) == "table" then
        if type(k) == "number" then
          walk_check_loc(v, path .. "[" .. k .. "]")
        elseif k ~= "type" and k ~= "line" and k ~= "col" then
          walk_check_loc(v, path .. "." .. k)
        end
      end
    end
  end

  it("Program has line/col", function()
    local ast = parse_ok("let x = 1;")
    has_loc(ast, "Program")
    assert.are.equal(1, ast.line)
    assert.are.equal(1, ast.col)
  end)

  it("Identifier has line/col", function()
    local ast = parse_ok("x;")
    has_loc(ast.body[1].expression, "Identifier")
    assert.are.equal(1, ast.body[1].expression.line)
    assert.are.equal(1, ast.body[1].expression.col)
  end)

  it("NumberLiteral has line/col", function()
    local ast = parse_ok("42;")
    has_loc(ast.body[1].expression, "NumberLiteral")
    assert.are.equal(1, ast.body[1].expression.line)
    assert.are.equal(1, ast.body[1].expression.col)
  end)

  it("StringLiteral has line/col", function()
    local ast = parse_ok('"hello";')
    has_loc(ast.body[1].expression, "StringLiteral")
  end)

  it("BooleanLiteral has line/col", function()
    local ast = parse_ok("true;")
    has_loc(ast.body[1].expression, "BooleanLiteral")
  end)

  it("NullLiteral has line/col", function()
    local ast = parse_ok("null;")
    has_loc(ast.body[1].expression, "NullLiteral")
  end)

  it("BinaryExpression has line/col", function()
    local ast = parse_ok("1 + 2;")
    has_loc(ast.body[1].expression, "BinaryExpression")
    assert.are.equal(1, ast.body[1].expression.line)
    assert.are.equal(3, ast.body[1].expression.col)
  end)

  it("ExpressionStatement has line/col", function()
    local ast = parse_ok("x;")
    has_loc(ast.body[1], "ExpressionStatement")
  end)

  it("VariableDeclaration has line/col", function()
    local ast = parse_ok("let x = 1;")
    has_loc(ast.body[1], "VariableDeclaration")
    assert.are.equal(1, ast.body[1].line)
    assert.are.equal(1, ast.body[1].col)
  end)

  it("VariableDeclarator has line/col", function()
    local ast = parse_ok("let x = 1;")
    has_loc(ast.body[1].declarations[1], "VariableDeclarator")
  end)

  it("BlockStatement has line/col", function()
    local ast = parse_ok("{ x; }")
    has_loc(ast.body[1], "BlockStatement")
  end)

  it("IfStatement has line/col", function()
    local ast = parse_ok("if (true) x;")
    has_loc(ast.body[1], "IfStatement")
    assert.are.equal(1, ast.body[1].line)
    assert.are.equal(1, ast.body[1].col)
  end)

  it("WhileStatement has line/col", function()
    local ast = parse_ok("while (true) x;")
    has_loc(ast.body[1], "WhileStatement")
    assert.are.equal(1, ast.body[1].line)
    assert.are.equal(1, ast.body[1].col)
  end)

  it("DoWhileStatement has line/col", function()
    local ast = parse_ok("do x; while (true);")
    has_loc(ast.body[1], "DoWhileStatement")
    assert.are.equal(1, ast.body[1].line)
    assert.are.equal(1, ast.body[1].col)
  end)

  it("ForStatement has line/col", function()
    local ast = parse_ok("for (let i = 0; i < 10; i++) x;")
    has_loc(ast.body[1], "ForStatement")
    assert.are.equal(1, ast.body[1].line)
    assert.are.equal(1, ast.body[1].col)
  end)

  it("ForOfStatement has line/col", function()
    local ast = parse_ok("for (let x of y) x;")
    has_loc(ast.body[1], "ForOfStatement")
  end)

  it("ForInStatement has line/col", function()
    local ast = parse_ok("for (let x in y) x;")
    has_loc(ast.body[1], "ForInStatement")
  end)

  it("FunctionDeclaration has line/col", function()
    local ast = parse_ok("function foo() {}")
    has_loc(ast.body[1], "FunctionDeclaration")
    assert.are.equal(1, ast.body[1].line)
    assert.are.equal(1, ast.body[1].col)
  end)

  it("ReturnStatement has line/col", function()
    local ast = parse_ok("function f() { return 1; }")
    local fn = ast.body[1]
    has_loc(fn.body.body[1], "ReturnStatement")
  end)

  it("BreakStatement has line/col", function()
    local ast = parse_ok("while (true) { break; }")
    local block = ast.body[1].body
    has_loc(block.body[1], "BreakStatement")
  end)

  it("ContinueStatement has line/col", function()
    local ast = parse_ok("while (true) { continue; }")
    local block = ast.body[1].body
    has_loc(block.body[1], "ContinueStatement")
  end)

  it("SwitchStatement has line/col", function()
    local ast = parse_ok("switch (x) { case 1: break; }")
    has_loc(ast.body[1], "SwitchStatement")
  end)

  it("SwitchCase has line/col", function()
    local ast = parse_ok("switch (x) { case 1: break; }")
    has_loc(ast.body[1].cases[1], "SwitchCase")
  end)

  it("UnaryExpression has line/col", function()
    local ast = parse_ok("!x;")
    has_loc(ast.body[1].expression, "UnaryExpression")
  end)

  it("UpdateExpression prefix has line/col", function()
    local ast = parse_ok("++x;")
    has_loc(ast.body[1].expression, "UpdateExpression")
  end)

  it("UpdateExpression postfix has line/col", function()
    local ast = parse_ok("x++;")
    has_loc(ast.body[1].expression, "UpdateExpression")
  end)

  it("ConditionalExpression has line/col", function()
    local ast = parse_ok("x ? 1 : 2;")
    has_loc(ast.body[1].expression, "ConditionalExpression")
  end)

  it("CallExpression has line/col", function()
    local ast = parse_ok("foo();")
    has_loc(ast.body[1].expression, "CallExpression")
  end)

  it("MemberExpression dot has line/col", function()
    local ast = parse_ok("a.b;")
    has_loc(ast.body[1].expression, "MemberExpression")
  end)

  it("MemberExpression bracket has line/col", function()
    local ast = parse_ok("a[0];")
    has_loc(ast.body[1].expression, "MemberExpression")
  end)

  it("ObjectExpression has line/col", function()
    local ast = parse_ok("({ x: 1 });")
    has_loc(ast.body[1].expression, "ObjectExpression")
  end)

  it("Property has line/col", function()
    local ast = parse_ok("({ x: 1 });")
    has_loc(ast.body[1].expression.properties[1], "Property")
  end)

  it("ArrayExpression has line/col", function()
    local ast = parse_ok("[1, 2];")
    has_loc(ast.body[1].expression, "ArrayExpression")
  end)

  it("ArrowFunctionExpression has line/col", function()
    local ast = parse_ok("(x) => x;")
    has_loc(ast.body[1].expression, "ArrowFunctionExpression")
  end)

  it("FunctionExpression has line/col", function()
    local ast = parse_ok("(function() {});")
    has_loc(ast.body[1].expression, "FunctionExpression")
  end)

  it("ThisExpression has line/col", function()
    local ast = parse_ok("this.x;")
    has_loc(ast.body[1].expression.object, "ThisExpression")
  end)

  it("NewExpression has line/col", function()
    local ast = parse_ok("new Foo();")
    has_loc(ast.body[1].expression, "NewExpression")
  end)

  it("ThrowStatement has line/col", function()
    local ast = parse_ok("throw 1;")
    has_loc(ast.body[1], "ThrowStatement")
  end)

  it("TryStatement has line/col", function()
    local ast = parse_ok("try {} catch(e) {}")
    has_loc(ast.body[1], "TryStatement")
  end)

  it("CatchClause has line/col", function()
    local ast = parse_ok("try {} catch(e) {}")
    has_loc(ast.body[1].handler, "CatchClause")
  end)

  it("ClassDeclaration has line/col", function()
    local ast = parse_ok("class Foo {}")
    has_loc(ast.body[1], "ClassDeclaration")
  end)

  it("MethodDefinition has line/col", function()
    local ast = parse_ok("class Foo { method() {} }")
    has_loc(ast.body[1].body[1], "MethodDefinition")
  end)

  it("DeleteExpression has line/col", function()
    local ast = parse_ok("delete a.b;")
    has_loc(ast.body[1].expression, "DeleteExpression")
  end)

  it("TypeofExpression has line/col", function()
    local ast = parse_ok("typeof x;")
    has_loc(ast.body[1].expression, "TypeofExpression")
  end)

  it("multi-line source has correct line numbers", function()
    local ast = parse_ok("let x = 1;\nlet y = 2;")
    assert.are.equal(1, ast.body[1].line, "first decl line")
    assert.are.equal(2, ast.body[2].line, "second decl line")
  end)

  it("LS line terminator increments line number", function()
    local ast = parse_ok("1" .. "\u{2028}" .. "2")
    assert.are.equal(1, ast.body[1].expression.line, "first line")
    assert.are.equal(2, ast.body[2].expression.line, "second line after LS")
  end)

  it("PS line terminator increments line number", function()
    local ast = parse_ok("1" .. "\u{2029}" .. "2")
    assert.are.equal(1, ast.body[1].expression.line, "first line")
    assert.are.equal(2, ast.body[2].expression.line, "second line after PS")
  end)

  it("multi-line source: identifiers on correct lines", function()
    local ast = parse_ok("x;\ny;")
    assert.are.equal(1, ast.body[1].expression.line, "first identifier line")
    assert.are.equal(2, ast.body[2].expression.line, "second identifier line")
  end)

  it("parse_tokens produces nodes with line/col", function()
    local tokens = {
      { type = "Number", value = 42, line = 3, col = 5 },
      { type = ";", line = 3, col = 7 },
      { type = "EOF", line = 3, col = 8 },
    }
    local ast = parser.parse_tokens(tokens)
    assert(ast, "parse_tokens should succeed")
    has_loc(ast, "Program")
    has_loc(ast.body[1], "ExpressionStatement")
    has_loc(ast.body[1].expression, "NumberLiteral")
    assert.are.equal(3, ast.body[1].expression.line)
    assert.are.equal(5, ast.body[1].expression.col)
  end)

  it("property: all nodes in diverse programs have line >= 1 and col >= 1", function()
    local programs = {
      "let x = 1; x;",
      "function foo(a, b) { return a + b; } foo(1, 2);",
      "if (true) { x; } else { y; }",
      "while (true) { break; }",
      "for (let i = 0; i < 10; i++) { x; }",
      "for (let x of [1, 2]) x;",
      "switch (x) { case 1: break; default: y; }",
      "try { x; } catch(e) { y; } finally { z; }",
      "let obj = { x: 1, y: 2 };",
      "let arr = [1, 2, 3];",
      "class Foo extends Bar { constructor() {} method() {} static fn() {} }",
      "(x) => x + 1;",
      "x ? 1 : 2;",
      "!x;",
      "typeof x;",
      "delete a.b;",
      "new Foo(1);",
      "throw new Error();",
      "a.b.c[0](1);",
      "do { x; } while (true);",
      "for (let x in obj) x;",
    }
    for _, source in ipairs(programs) do
      local ast = parse_ok(source)
      walk_check_loc(ast, source)
    end
  end)
end)
