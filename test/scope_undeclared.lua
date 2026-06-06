describe("Scope Undeclared tests", function()
  ---@diagnostic disable: need-check-nil, param-type-mismatch
  local parser = require("ljs.parser")
  local scope = require("ljs.scope")
  local analysis = require("ljs.analysis")

  local function parse(src)
    return parser.parse(src)
  end

  local function find_undeclared(result, name)
    for _, u in ipairs(result) do
      if u.name == name then
        return u
      end
    end
    return nil
  end

  it("check_undeclared: undeclared identifier in call argument", function()
    local ast = parse("console.log(x)")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    local u = find_undeclared(result, "x")
    assert(u ~= nil, "expected x to be undeclared")
    assert.are.equal("x", u.name)
  end)

  it("check_undeclared: declared var is not undeclared", function()
    local ast = parse("var x = 1; console.log(x)")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(nil, find_undeclared(result, "x"))
    assert.are.equal(nil, find_undeclared(result, "console"))
  end)

  it("check_undeclared: function param resolves", function()
    local ast = parse("function f(a) { return a; }")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(0, #result)
  end)

  it("check_undeclared: default globals are not undeclared", function()
    local ast = parse("console.log(Math.PI)")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(0, #result)
  end)

  it("check_undeclared: custom globals option", function()
    local ast = parse("console.log(myHostVar)")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root, { globals = { myHostVar = true } })
    assert.are.equal(nil, find_undeclared(result, "myHostVar"))
    assert(find_undeclared(result, "console") ~= nil, "console not in custom globals")
  end)

  it("check_undeclared: scope chain resolution", function()
    local ast = parse("function f() { var x; function g() { return x; } }")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(0, #result)
  end)

  it("check_undeclared: unresolved across scope chain", function()
    local ast = parse("function f(a) { return a + b; }")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(nil, find_undeclared(result, "a"))
    assert(find_undeclared(result, "b") ~= nil, "expected b to be undeclared")
  end)

  it("check_undeclared: block-scoped let not visible outside", function()
    local ast = parse("{ let x; } console.log(x)")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert(find_undeclared(result, "x") ~= nil, "x should be undeclared outside block")
  end)

  it("check_undeclared: typeof undeclared is not flagged (§13.5.3)", function()
    local ast = parse("typeof x")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(0, #result)
  end)

  it("check_undeclared: typeof mixed with other refs", function()
    local ast = parse('typeof x === "undefined" ? y : x')
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    local x_refs = {}
    for _, u in ipairs(result) do
      if u.name == "x" then
        x_refs[#x_refs + 1] = u
      end
    end
    assert.are.equal(1, #x_refs, "second x (not under typeof) should be flagged")
    assert(find_undeclared(result, "y") ~= nil, "y should be flagged")
  end)

  it("check_undeclared: delete undeclared is not flagged (sloppy mode)", function()
    local ast = parse("delete x")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(0, #result)
  end)

  it("check_undeclared: var hoisting resolves reference", function()
    local ast = parse("function f() { console.log(x); var x = 1; }")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(nil, find_undeclared(result, "x"), "var x is hoisted")
  end)

  it("check_undeclared: arrow function params resolve", function()
    local ast = parse("var f = (a) => a + b")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(nil, find_undeclared(result, "a"))
    assert(find_undeclared(result, "b") ~= nil, "b should be undeclared")
  end)

  it("check_undeclared: member expression object is reference, property is not", function()
    local ast = parse("obj.prop")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert(find_undeclared(result, "obj") ~= nil, "obj should be undeclared")
    assert.are.equal(nil, find_undeclared(result, "prop"), "property key is not a reference")
  end)

  it("check_undeclared: class method body has function scope", function()
    local ast = parse("class Foo { bar() { return x; } }")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert(find_undeclared(result, "x") ~= nil, "x should be undeclared in method scope")
  end)

  it("check_undeclared: typeof void x flags x as undeclared", function()
    local ast = parse("typeof void x")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert(find_undeclared(result, "x") ~= nil, "x should be flagged — void evaluates its arg")
  end)

  it("check_undeclared: delete void x flags x as undeclared", function()
    local ast = parse("delete void x")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert(find_undeclared(result, "x") ~= nil, "x should be flagged — void evaluates its arg")
  end)

  it("check_undeclared: destructuring init is reference", function()
    local ast = parse("var {a, b: c} = obj")
    local root = scope.build(ast)
    local result = analysis.check_undeclared(root)
    assert.are.equal(nil, find_undeclared(result, "a"), "a is a binding")
    assert.are.equal(nil, find_undeclared(result, "c"), "c is a binding")
    assert(find_undeclared(result, "obj") ~= nil, "obj should be undeclared")
  end)
end)
