describe("Scope Builder tests", function()
  ---@diagnostic disable: need-check-nil, param-type-mismatch
  local parser = require("ljs.parser")
  local scope = require("ljs.scope")

  local function parse(src)
    return parser.parse(src)
  end

  local function count_keys(t)
    local n = 0
    for _ in pairs(t) do
      n = n + 1
    end
    return n
  end

  it("build: empty program creates global scope", function()
    local ast = parse("")
    local root = scope.build(ast)
    assert.are.equal("global", root.type)
    assert.are.equal(nil, root.parent)
    assert.are.equal(ast, root.node)
    assert.are.equal(0, count_keys(root.bindings))
    assert.are.equal(0, #root.children)
  end)

  it("build: var declaration in global scope", function()
    local ast = parse("var x;")
    local root = scope.build(ast)
    local b = root.bindings["x"]
    assert(b ~= nil, "expected binding for 'x'")
    assert.are.equal("var", b.kind)
    assert.are.equal("x", b.name)
    assert.are.equal(false, b.hoisted)
  end)

  it("build: let declaration in global scope", function()
    local ast = parse("let x;")
    local root = scope.build(ast)
    local b = root.bindings["x"]
    assert(b ~= nil, "expected binding for 'x'")
    assert.are.equal("let", b.kind)
  end)

  it("build: const declaration in global scope", function()
    local ast = parse("const x = 1;")
    local root = scope.build(ast)
    local b = root.bindings["x"]
    assert(b ~= nil, "expected binding for 'x'")
    assert.are.equal("const", b.kind)
  end)

  it("build: function declaration creates function binding and child scope", function()
    local ast = parse("function f() {}")
    local root = scope.build(ast)
    local b = root.bindings["f"]
    assert(b ~= nil, "expected binding for 'f'")
    assert.are.equal("function", b.kind)
    assert.are.equal(1, #root.children)
    local fn_scope = root.children[1]
    assert.are.equal("function", fn_scope.type)
    assert.are.equal(root, fn_scope.parent)
    assert.are.equal("FunctionDeclaration", fn_scope.node.type)
  end)

  it("build: function params declared in function scope", function()
    local ast = parse("function f(a, b) {}")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert(fn_scope.bindings["a"] ~= nil)
    assert.are.equal("param", fn_scope.bindings["a"].kind)
    assert(fn_scope.bindings["b"] ~= nil)
    assert.are.equal("param", fn_scope.bindings["b"].kind)
  end)

  it("build: var inside function body declared in function scope", function()
    local ast = parse("function f() { var x; }")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert(fn_scope.bindings["x"] ~= nil)
    assert.are.equal("var", fn_scope.bindings["x"].kind)
    assert.are.equal(1, count_keys(root.bindings))
  end)

  it("build: block statement creates block scope", function()
    local ast = parse("{ let x; }")
    local root = scope.build(ast)
    assert.are.equal(0, count_keys(root.bindings))
    assert.are.equal(1, #root.children)
    local block = root.children[1]
    assert.are.equal("block", block.type)
    assert(block.bindings["x"] ~= nil)
    assert.are.equal("let", block.bindings["x"].kind)
  end)

  it("build: var inside block hoists to global scope", function()
    local ast = parse("{ var x; }")
    local root = scope.build(ast)
    assert(root.bindings["x"] ~= nil, "x should be in global scope")
    assert.are.equal("var", root.bindings["x"].kind)
    assert.are.equal(true, root.bindings["x"].hoisted)
    assert.are.equal(0, count_keys(root.children[1].bindings))
  end)

  it("build: function body block does not create extra scope", function()
    local ast = parse("function f() { var x; }")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert.are.equal(0, #fn_scope.children, "function body block should not create child scope")
  end)

  it("build: for-statement with let creates for scope", function()
    local ast = parse("for (let i = 0; i < 10; i++) {}")
    local root = scope.build(ast)
    assert.are.equal(1, #root.children)
    local for_scope = root.children[1]
    assert.are.equal("for", for_scope.type)
    assert(for_scope.bindings["i"] ~= nil)
    assert.are.equal("let", for_scope.bindings["i"].kind)
  end)

  it("build: for-statement with var does not create scope", function()
    local ast = parse("for (var i = 0; i < 10; i++) {}")
    local root = scope.build(ast)
    local for_scopes = scope.children_of_type(root, "for")
    assert.are.equal(0, #for_scopes, "for(var) should not create for scope")
    assert(root.bindings["i"] ~= nil, "i should be in global scope")
    assert.are.equal("var", root.bindings["i"].kind)
  end)

  it("build: for-of with let creates for scope", function()
    local ast = parse("for (let x of arr) {}")
    local root = scope.build(ast)
    local for_scope = root.children[1]
    assert.are.equal("for", for_scope.type)
    assert(for_scope.bindings["x"] ~= nil)
    assert.are.equal("let", for_scope.bindings["x"].kind)
  end)

  it("build: for-in with var hoists to function scope", function()
    local ast = parse("for (var x in obj) {}")
    local root = scope.build(ast)
    local for_scopes = scope.children_of_type(root, "for")
    assert.are.equal(0, #for_scopes)
    assert(root.bindings["x"] ~= nil)
    assert.are.equal("var", root.bindings["x"].kind)
  end)

  it("build: catch clause creates catch scope", function()
    local ast = parse("try {} catch(e) {}")
    local root = scope.build(ast)
    local try_block = root.children[1]
    assert.are.equal("block", try_block.type)
    local catch_scope = root.children[2]
    assert.are.equal("catch", catch_scope.type)
    assert(catch_scope.bindings["e"] ~= nil)
    assert.are.equal("catch", catch_scope.bindings["e"].kind)
  end)

  it("build: var in catch body hoists to global scope", function()
    local ast = parse("try {} catch(e) { var x; }")
    local root = scope.build(ast)
    assert(root.bindings["x"] ~= nil, "x should hoist to global scope")
    local catch_scope = root.children[2]
    assert.are.equal(nil, catch_scope.bindings["x"], "x should not be in catch scope")
  end)

  it("build: nested function creates separate scope", function()
    local ast = parse("function outer() { function inner() {} }")
    local root = scope.build(ast)
    local outer_fn = root.children[1]
    assert.are.equal("function", outer_fn.bindings["inner"].kind)
    local inner_fn = outer_fn.children[1]
    assert.are.equal("function", inner_fn.type)
  end)

  it("build: function expression name visible inside only", function()
    local ast = parse("var f = function foo() {}")
    local root = scope.build(ast)
    assert(root.bindings["f"] ~= nil, "f should be in global scope")
    assert.are.equal(nil, root.bindings["foo"], "foo should NOT be in global scope")
    local fn_scope = scope.children_of_type(root, "function")[1]
    assert(fn_scope.bindings["foo"] ~= nil, "foo should be in function scope")
    assert.are.equal("function", fn_scope.bindings["foo"].kind)
  end)

  it("build: arrow function creates function scope", function()
    local ast = parse("var f = (a, b) => {}")
    local root = scope.build(ast)
    local fn_scope = scope.children_of_type(root, "function")[1]
    assert.are.equal("function", fn_scope.type)
    assert(fn_scope.bindings["a"] ~= nil)
    assert.are.equal("param", fn_scope.bindings["a"].kind)
    assert(fn_scope.bindings["b"] ~= nil)
  end)

  it("build: switch statement does not create scope", function()
    local ast = parse("switch(x) { case 1: let y; break; default: var z; }")
    local root = scope.build(ast)
    assert(root.bindings["y"] ~= nil, "let y should be in root scope")
    assert.are.equal("let", root.bindings["y"].kind)
    assert(root.bindings["z"] ~= nil, "var z should be in root scope")
    assert.are.equal("var", root.bindings["z"].kind)
    local switch_children = scope.children_of_type(root, "switch")
    assert.are.equal(0, #switch_children, "switch should not create scope")
  end)

  it("build: class declaration registered as let in current scope", function()
    local ast = parse("class Foo {}")
    local root = scope.build(ast)
    assert(root.bindings["Foo"] ~= nil)
    assert.are.equal("let", root.bindings["Foo"].kind)
  end)

  it("build: labelled statement passes through to body", function()
    local ast = parse("label: { let x; }")
    local root = scope.build(ast)
    assert.are.equal(1, #root.children)
    local block = root.children[1]
    assert.are.equal("block", block.type)
    assert(block.bindings["x"] ~= nil)
  end)

  it("build: resolve finds binding across scope chain", function()
    local ast = parse("function f(a) { { let x; } }")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    local b = scope.resolve(fn_scope, "f")
    assert(b ~= nil)
    assert.are.equal("function", b.kind)
  end)

  it("build: destructuring in variable declaration", function()
    local ast = parse("var {a, b: c} = obj;")
    local root = scope.build(ast)
    assert(root.bindings["a"] ~= nil, "a should be in scope")
    assert.are.equal("var", root.bindings["a"].kind)
    assert(root.bindings["c"] ~= nil, "c should be in scope")
    assert.are.equal("var", root.bindings["c"].kind)
  end)

  it("build: array destructuring in variable declaration", function()
    local ast = parse("let [x, y] = arr;")
    local root = scope.build(ast)
    assert(root.bindings["x"] ~= nil)
    assert.are.equal("let", root.bindings["x"].kind)
    assert(root.bindings["y"] ~= nil)
    assert.are.equal("let", root.bindings["y"].kind)
  end)

  it("build: param with var same name merges", function()
    local ast = parse("function f(a) { var a; }")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert.are.equal("param", fn_scope.bindings["a"].kind)
    assert(fn_scope.bindings["arguments"] ~= nil, "implicit arguments binding present")
  end)

  it("build: scope.node references AST node for each scope", function()
    local ast = parse("function f() { if (true) { let x; } }")
    local root = scope.build(ast)
    assert.are.equal(ast, root.node)
    local fn_scope = root.children[1]
    assert.are.equal("FunctionDeclaration", fn_scope.node.type)
    local block_scope = fn_scope.children[1]
    assert.are.equal("BlockStatement", block_scope.node.type)
  end)

  it("build: try/finally creates block scopes for both", function()
    local ast = parse("try { var x; } finally { var y; }")
    local root = scope.build(ast)
    assert(root.bindings["x"] ~= nil)
    assert(root.bindings["y"] ~= nil)
    assert.are.equal(2, #root.children)
    assert.are.equal("block", root.children[1].type)
    assert.are.equal("block", root.children[2].type)
  end)

  it("build: nested var hoists to nearest function scope", function()
    local ast = parse("function f() { if (true) { var x; } }")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert(fn_scope.bindings["x"] ~= nil, "x should hoist to function scope")
    assert.are.equal(true, fn_scope.bindings["x"].hoisted)
    assert.are.equal(nil, root.bindings["x"], "x should NOT be in global scope")
  end)

  it("build: if statement block creates scope", function()
    local ast = parse("if (true) { let x; }")
    local root = scope.build(ast)
    assert.are.equal(0, count_keys(root.bindings))
    assert.are.equal(1, #root.children)
    assert.are.equal("block", root.children[1].type)
    assert(root.children[1].bindings["x"] ~= nil)
  end)

  it("build: if-else creates separate block scopes", function()
    local ast = parse("if (true) { let x; } else { let y; }")
    local root = scope.build(ast)
    assert.are.equal(2, #root.children)
    assert.are.equal("let", root.children[1].bindings["x"].kind)
    assert.are.equal("let", root.children[2].bindings["y"].kind)
  end)

  it("build: let in switch case goes to enclosing scope", function()
    local ast = parse("{ switch(x) { case 1: let y; } }")
    local root = scope.build(ast)
    local block = root.children[1]
    assert.are.equal("block", block.type)
  end)

  it("build: class method creates function scope", function()
    local ast = parse("class Foo { bar(a) {} }")
    local root = scope.build(ast)
    local method_scope = root.children[1]
    assert.are.equal("function", method_scope.type)
    assert(method_scope.bindings["a"] ~= nil)
    assert.are.equal("param", method_scope.bindings["a"].kind)
  end)

  it("build: rest parameter in function", function()
    local ast = parse("function f(...args) {}")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert(fn_scope.bindings["args"] ~= nil)
    assert.are.equal("param", fn_scope.bindings["args"].kind)
  end)

  it("build: destructuring in function params", function()
    local ast = parse("function f({a, b: c}) {}")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert(fn_scope.bindings["a"] ~= nil)
    assert.are.equal("param", fn_scope.bindings["a"].kind)
    assert(fn_scope.bindings["c"] ~= nil)
    assert.are.equal("param", fn_scope.bindings["c"].kind)
  end)

  it("build: find_var_scope walks up to nearest var-scoped ancestor", function()
    local root = scope.build(parse(""))
    local block = scope.new("block", root)
    scope.add_child(root, block)
    local found = scope.find_var_scope(block)
    assert.are.equal(root, found)
  end)

  it("build: multiple var declarations merge", function()
    local ast = parse("var x = 1; var x = 2;")
    local root = scope.build(ast)
    assert.are.equal(1, count_keys(root.bindings))
  end)

  it("build: let bindings get stmt_index in global scope", function()
    local ast = parse("let x = 1;")
    local root = scope.build(ast)
    assert.are.equal(1, root.bindings["x"].stmt_index)
  end)

  it("build: multi-declarator same stmt_index", function()
    local ast = parse("let x, y;")
    local root = scope.build(ast)
    assert.are.equal(1, root.bindings["x"].stmt_index)
    assert.are.equal(1, root.bindings["y"].stmt_index)
  end)

  it("build: separate statements get different stmt_index", function()
    local ast = parse("let x; let y;")
    local root = scope.build(ast)
    assert.are.equal(1, root.bindings["x"].stmt_index)
    assert.are.equal(2, root.bindings["y"].stmt_index)
  end)

  it("build: var bindings get no stmt_index", function()
    local ast = parse("var x;")
    local root = scope.build(ast)
    assert.are.equal(nil, root.bindings["x"].stmt_index)
  end)

  it("build: let in block scope gets stmt_index", function()
    local ast = parse("{ let x; }")
    local root = scope.build(ast)
    local block = root.children[1]
    assert.are.equal(1, block.bindings["x"].stmt_index)
  end)

  it("build: non-strict program creates non-strict global scope", function()
    local ast = parse("let x = 1;")
    local root = scope.build(ast)
    assert.are.equal(false, root.strict)
  end)

  it("build: strict program creates strict global scope", function()
    local ast = parse('"use strict"; let x = 1;')
    local root = scope.build(ast)
    assert.are.equal(true, root.strict)
  end)

  it("build: function scope inherits strict from program", function()
    local ast = parse('"use strict"; function f() {}')
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert.are.equal(true, fn_scope.strict)
  end)

  it("build: function scope with own use strict directive", function()
    local ast = parse('function f() { "use strict"; }')
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert.are.equal(true, fn_scope.strict)
  end)

  it("build: nested function inherits strict from parent function", function()
    local ast = parse('function outer() { "use strict"; function inner() {} }')
    local root = scope.build(ast)
    local outer_scope = root.children[1]
    assert.are.equal(true, outer_scope.strict)
    local inner_scope = outer_scope.children[1]
    assert.are.equal(true, inner_scope.strict)
  end)

  it("build: class scope is always strict", function()
    local ast = parse("class A { method() {} }")
    local root = scope.build(ast)
    local method_scope = root.children[1]
    assert.are.equal(true, method_scope.strict)
  end)

  it("build: block scope inherits strict from parent", function()
    local ast = parse('"use strict"; { let x; }')
    local root = scope.build(ast)
    local block_scope = root.children[1]
    assert.are.equal(true, block_scope.strict)
  end)

  it("build: arrow function scope inherits strict", function()
    local ast = parse('"use strict"; let f = () => 1;')
    local root = scope.build(ast)
    local arrow_scope = root.children[1]
    assert.are.equal(true, arrow_scope.strict)
  end)

  it("build: non-strict function scope is non-strict", function()
    local ast = parse("function f() {}")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert.are.equal(false, fn_scope.strict)
  end)

  it("build: sloppy fn decl in block — binding in function scope", function()
    local ast = parse("function f() { if (true) { function foo() {} } }")
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert(fn_scope.bindings["foo"] ~= nil, "foo should be in function scope")
    assert.are.equal("function", fn_scope.bindings["foo"].kind)
  end)

  it("build: strict fn decl in block — binding in block scope", function()
    local ast = parse('"use strict"; function f() { if (true) { function foo() {} } }')
    local root = scope.build(ast)
    local fn_scope = root.children[1]
    assert.are.equal(nil, fn_scope.bindings["foo"], "foo should NOT be in function scope")
    local block_scope = fn_scope.children[1]
    assert.are.equal("block", block_scope.type)
    assert(block_scope.bindings["foo"] ~= nil, "foo should be in block scope")
    assert.are.equal("function", block_scope.bindings["foo"].kind)
  end)
end)
