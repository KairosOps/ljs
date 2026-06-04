---@diagnostic disable: need-check-nil, param-type-mismatch
local parser = require("ljs.parser")
local scope = require("ljs.scope")
local T = require("test.ljs_test")
local test, assert_eq = T.test, T.assert_eq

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

test("build: empty program creates global scope", function()
  local ast = parse("")
  local root = scope.build(ast)
  assert_eq(root.type, "global")
  assert_eq(root.parent, nil)
  assert_eq(root.node, ast)
  assert_eq(count_keys(root.bindings), 0)
  assert_eq(#root.children, 0)
end)

test("build: var declaration in global scope", function()
  local ast = parse("var x;")
  local root = scope.build(ast)
  local b = root.bindings["x"]
  assert(b ~= nil, "expected binding for 'x'")
  assert_eq(b.kind, "var")
  assert_eq(b.name, "x")
  assert_eq(b.hoisted, false)
end)

test("build: let declaration in global scope", function()
  local ast = parse("let x;")
  local root = scope.build(ast)
  local b = root.bindings["x"]
  assert(b ~= nil, "expected binding for 'x'")
  assert_eq(b.kind, "let")
end)

test("build: const declaration in global scope", function()
  local ast = parse("const x = 1;")
  local root = scope.build(ast)
  local b = root.bindings["x"]
  assert(b ~= nil, "expected binding for 'x'")
  assert_eq(b.kind, "const")
end)

test("build: function declaration creates function binding and child scope", function()
  local ast = parse("function f() {}")
  local root = scope.build(ast)
  local b = root.bindings["f"]
  assert(b ~= nil, "expected binding for 'f'")
  assert_eq(b.kind, "function")
  assert_eq(#root.children, 1)
  local fn_scope = root.children[1]
  assert_eq(fn_scope.type, "function")
  assert_eq(fn_scope.parent, root)
  assert_eq(fn_scope.node.type, "FunctionDeclaration")
end)

test("build: function params declared in function scope", function()
  local ast = parse("function f(a, b) {}")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert(fn_scope.bindings["a"] ~= nil)
  assert_eq(fn_scope.bindings["a"].kind, "param")
  assert(fn_scope.bindings["b"] ~= nil)
  assert_eq(fn_scope.bindings["b"].kind, "param")
end)

test("build: var inside function body declared in function scope", function()
  local ast = parse("function f() { var x; }")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert(fn_scope.bindings["x"] ~= nil)
  assert_eq(fn_scope.bindings["x"].kind, "var")
  assert_eq(count_keys(root.bindings), 1)
end)

test("build: block statement creates block scope", function()
  local ast = parse("{ let x; }")
  local root = scope.build(ast)
  assert_eq(count_keys(root.bindings), 0)
  assert_eq(#root.children, 1)
  local block = root.children[1]
  assert_eq(block.type, "block")
  assert(block.bindings["x"] ~= nil)
  assert_eq(block.bindings["x"].kind, "let")
end)

test("build: var inside block hoists to global scope", function()
  local ast = parse("{ var x; }")
  local root = scope.build(ast)
  assert(root.bindings["x"] ~= nil, "x should be in global scope")
  assert_eq(root.bindings["x"].kind, "var")
  assert_eq(root.bindings["x"].hoisted, true)
  assert_eq(count_keys(root.children[1].bindings), 0)
end)

test("build: function body block does not create extra scope", function()
  local ast = parse("function f() { var x; }")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert_eq(#fn_scope.children, 0, "function body block should not create child scope")
end)

test("build: for-statement with let creates for scope", function()
  local ast = parse("for (let i = 0; i < 10; i++) {}")
  local root = scope.build(ast)
  assert_eq(#root.children, 1)
  local for_scope = root.children[1]
  assert_eq(for_scope.type, "for")
  assert(for_scope.bindings["i"] ~= nil)
  assert_eq(for_scope.bindings["i"].kind, "let")
end)

test("build: for-statement with var does not create scope", function()
  local ast = parse("for (var i = 0; i < 10; i++) {}")
  local root = scope.build(ast)
  local for_scopes = scope.children_of_type(root, "for")
  assert_eq(#for_scopes, 0, "for(var) should not create for scope")
  assert(root.bindings["i"] ~= nil, "i should be in global scope")
  assert_eq(root.bindings["i"].kind, "var")
end)

test("build: for-of with let creates for scope", function()
  local ast = parse("for (let x of arr) {}")
  local root = scope.build(ast)
  local for_scope = root.children[1]
  assert_eq(for_scope.type, "for")
  assert(for_scope.bindings["x"] ~= nil)
  assert_eq(for_scope.bindings["x"].kind, "let")
end)

test("build: for-in with var hoists to function scope", function()
  local ast = parse("for (var x in obj) {}")
  local root = scope.build(ast)
  local for_scopes = scope.children_of_type(root, "for")
  assert_eq(#for_scopes, 0)
  assert(root.bindings["x"] ~= nil)
  assert_eq(root.bindings["x"].kind, "var")
end)

test("build: catch clause creates catch scope", function()
  local ast = parse("try {} catch(e) {}")
  local root = scope.build(ast)
  local try_block = root.children[1]
  assert_eq(try_block.type, "block")
  local catch_scope = root.children[2]
  assert_eq(catch_scope.type, "catch")
  assert(catch_scope.bindings["e"] ~= nil)
  assert_eq(catch_scope.bindings["e"].kind, "catch")
end)

test("build: var in catch body hoists to global scope", function()
  local ast = parse("try {} catch(e) { var x; }")
  local root = scope.build(ast)
  assert(root.bindings["x"] ~= nil, "x should hoist to global scope")
  local catch_scope = root.children[2]
  assert_eq(catch_scope.bindings["x"], nil, "x should not be in catch scope")
end)

test("build: nested function creates separate scope", function()
  local ast = parse("function outer() { function inner() {} }")
  local root = scope.build(ast)
  local outer_fn = root.children[1]
  assert_eq(outer_fn.bindings["inner"].kind, "function")
  local inner_fn = outer_fn.children[1]
  assert_eq(inner_fn.type, "function")
end)

test("build: function expression name visible inside only", function()
  local ast = parse("var f = function foo() {}")
  local root = scope.build(ast)
  assert(root.bindings["f"] ~= nil, "f should be in global scope")
  assert_eq(root.bindings["foo"], nil, "foo should NOT be in global scope")
  local fn_scope = scope.children_of_type(root, "function")[1]
  assert(fn_scope.bindings["foo"] ~= nil, "foo should be in function scope")
  assert_eq(fn_scope.bindings["foo"].kind, "function")
end)

test("build: arrow function creates function scope", function()
  local ast = parse("var f = (a, b) => {}")
  local root = scope.build(ast)
  local fn_scope = scope.children_of_type(root, "function")[1]
  assert_eq(fn_scope.type, "function")
  assert(fn_scope.bindings["a"] ~= nil)
  assert_eq(fn_scope.bindings["a"].kind, "param")
  assert(fn_scope.bindings["b"] ~= nil)
end)

test("build: switch statement does not create scope", function()
  local ast = parse("switch(x) { case 1: let y; break; default: var z; }")
  local root = scope.build(ast)
  assert(root.bindings["y"] ~= nil, "let y should be in root scope")
  assert_eq(root.bindings["y"].kind, "let")
  assert(root.bindings["z"] ~= nil, "var z should be in root scope")
  assert_eq(root.bindings["z"].kind, "var")
  local switch_children = scope.children_of_type(root, "switch")
  assert_eq(#switch_children, 0, "switch should not create scope")
end)

test("build: class declaration registered as let in current scope", function()
  local ast = parse("class Foo {}")
  local root = scope.build(ast)
  assert(root.bindings["Foo"] ~= nil)
  assert_eq(root.bindings["Foo"].kind, "let")
end)

test("build: labelled statement passes through to body", function()
  local ast = parse("label: { let x; }")
  local root = scope.build(ast)
  assert_eq(#root.children, 1)
  local block = root.children[1]
  assert_eq(block.type, "block")
  assert(block.bindings["x"] ~= nil)
end)

test("build: resolve finds binding across scope chain", function()
  local ast = parse("function f(a) { { let x; } }")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  local b = scope.resolve(fn_scope, "f")
  assert(b ~= nil)
  assert_eq(b.kind, "function")
end)

test("build: destructuring in variable declaration", function()
  local ast = parse("var {a, b: c} = obj;")
  local root = scope.build(ast)
  assert(root.bindings["a"] ~= nil, "a should be in scope")
  assert_eq(root.bindings["a"].kind, "var")
  assert(root.bindings["c"] ~= nil, "c should be in scope")
  assert_eq(root.bindings["c"].kind, "var")
end)

test("build: array destructuring in variable declaration", function()
  local ast = parse("let [x, y] = arr;")
  local root = scope.build(ast)
  assert(root.bindings["x"] ~= nil)
  assert_eq(root.bindings["x"].kind, "let")
  assert(root.bindings["y"] ~= nil)
  assert_eq(root.bindings["y"].kind, "let")
end)

test("build: param with var same name merges", function()
  local ast = parse("function f(a) { var a; }")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert_eq(fn_scope.bindings["a"].kind, "param")
  assert(fn_scope.bindings["arguments"] ~= nil, "implicit arguments binding present")
end)

test("build: scope.node references AST node for each scope", function()
  local ast = parse("function f() { if (true) { let x; } }")
  local root = scope.build(ast)
  assert_eq(root.node, ast)
  local fn_scope = root.children[1]
  assert_eq(fn_scope.node.type, "FunctionDeclaration")
  local block_scope = fn_scope.children[1]
  assert_eq(block_scope.node.type, "BlockStatement")
end)

test("build: try/finally creates block scopes for both", function()
  local ast = parse("try { var x; } finally { var y; }")
  local root = scope.build(ast)
  assert(root.bindings["x"] ~= nil)
  assert(root.bindings["y"] ~= nil)
  assert_eq(#root.children, 2)
  assert_eq(root.children[1].type, "block")
  assert_eq(root.children[2].type, "block")
end)

test("build: nested var hoists to nearest function scope", function()
  local ast = parse("function f() { if (true) { var x; } }")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert(fn_scope.bindings["x"] ~= nil, "x should hoist to function scope")
  assert_eq(fn_scope.bindings["x"].hoisted, true)
  assert_eq(root.bindings["x"], nil, "x should NOT be in global scope")
end)

test("build: if statement block creates scope", function()
  local ast = parse("if (true) { let x; }")
  local root = scope.build(ast)
  assert_eq(count_keys(root.bindings), 0)
  assert_eq(#root.children, 1)
  assert_eq(root.children[1].type, "block")
  assert(root.children[1].bindings["x"] ~= nil)
end)

test("build: if-else creates separate block scopes", function()
  local ast = parse("if (true) { let x; } else { let y; }")
  local root = scope.build(ast)
  assert_eq(#root.children, 2)
  assert_eq(root.children[1].bindings["x"].kind, "let")
  assert_eq(root.children[2].bindings["y"].kind, "let")
end)

test("build: let in switch case goes to enclosing scope", function()
  local ast = parse("{ switch(x) { case 1: let y; } }")
  local root = scope.build(ast)
  local block = root.children[1]
  assert_eq(block.type, "block")
end)

test("build: class method creates function scope", function()
  local ast = parse("class Foo { bar(a) {} }")
  local root = scope.build(ast)
  local method_scope = root.children[1]
  assert_eq(method_scope.type, "function")
  assert(method_scope.bindings["a"] ~= nil)
  assert_eq(method_scope.bindings["a"].kind, "param")
end)

test("build: rest parameter in function", function()
  local ast = parse("function f(...args) {}")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert(fn_scope.bindings["args"] ~= nil)
  assert_eq(fn_scope.bindings["args"].kind, "param")
end)

test("build: destructuring in function params", function()
  local ast = parse("function f({a, b: c}) {}")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert(fn_scope.bindings["a"] ~= nil)
  assert_eq(fn_scope.bindings["a"].kind, "param")
  assert(fn_scope.bindings["c"] ~= nil)
  assert_eq(fn_scope.bindings["c"].kind, "param")
end)

test("build: find_var_scope walks up to nearest var-scoped ancestor", function()
  local root = scope.build(parse(""))
  local block = scope.new("block", root)
  scope.add_child(root, block)
  local found = scope.find_var_scope(block)
  assert_eq(found, root)
end)

test("build: multiple var declarations merge", function()
  local ast = parse("var x = 1; var x = 2;")
  local root = scope.build(ast)
  assert_eq(count_keys(root.bindings), 1)
end)

test("build: let bindings get stmt_index in global scope", function()
  local ast = parse("let x = 1;")
  local root = scope.build(ast)
  assert_eq(root.bindings["x"].stmt_index, 1)
end)

test("build: multi-declarator same stmt_index", function()
  local ast = parse("let x, y;")
  local root = scope.build(ast)
  assert_eq(root.bindings["x"].stmt_index, 1)
  assert_eq(root.bindings["y"].stmt_index, 1)
end)

test("build: separate statements get different stmt_index", function()
  local ast = parse("let x; let y;")
  local root = scope.build(ast)
  assert_eq(root.bindings["x"].stmt_index, 1)
  assert_eq(root.bindings["y"].stmt_index, 2)
end)

test("build: var bindings get no stmt_index", function()
  local ast = parse("var x;")
  local root = scope.build(ast)
  assert_eq(root.bindings["x"].stmt_index, nil)
end)

test("build: let in block scope gets stmt_index", function()
  local ast = parse("{ let x; }")
  local root = scope.build(ast)
  local block = root.children[1]
  assert_eq(block.bindings["x"].stmt_index, 1)
end)

test("build: non-strict program creates non-strict global scope", function()
  local ast = parse("let x = 1;")
  local root = scope.build(ast)
  assert_eq(root.strict, false)
end)

test("build: strict program creates strict global scope", function()
  local ast = parse('"use strict"; let x = 1;')
  local root = scope.build(ast)
  assert_eq(root.strict, true)
end)

test("build: function scope inherits strict from program", function()
  local ast = parse('"use strict"; function f() {}')
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert_eq(fn_scope.strict, true)
end)

test("build: function scope with own use strict directive", function()
  local ast = parse('function f() { "use strict"; }')
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert_eq(fn_scope.strict, true)
end)

test("build: nested function inherits strict from parent function", function()
  local ast = parse('function outer() { "use strict"; function inner() {} }')
  local root = scope.build(ast)
  local outer_scope = root.children[1]
  assert_eq(outer_scope.strict, true)
  local inner_scope = outer_scope.children[1]
  assert_eq(inner_scope.strict, true)
end)

test("build: class scope is always strict", function()
  local ast = parse("class A { method() {} }")
  local root = scope.build(ast)
  local method_scope = root.children[1]
  assert_eq(method_scope.strict, true)
end)

test("build: block scope inherits strict from parent", function()
  local ast = parse('"use strict"; { let x; }')
  local root = scope.build(ast)
  local block_scope = root.children[1]
  assert_eq(block_scope.strict, true)
end)

test("build: arrow function scope inherits strict", function()
  local ast = parse('"use strict"; let f = () => 1;')
  local root = scope.build(ast)
  local arrow_scope = root.children[1]
  assert_eq(arrow_scope.strict, true)
end)

test("build: non-strict function scope is non-strict", function()
  local ast = parse("function f() {}")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert_eq(fn_scope.strict, false)
end)

test("build: sloppy fn decl in block — binding in function scope", function()
  local ast = parse("function f() { if (true) { function foo() {} } }")
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert(fn_scope.bindings["foo"] ~= nil, "foo should be in function scope")
  assert_eq(fn_scope.bindings["foo"].kind, "function")
end)

test("build: strict fn decl in block — binding in block scope", function()
  local ast = parse('"use strict"; function f() { if (true) { function foo() {} } }')
  local root = scope.build(ast)
  local fn_scope = root.children[1]
  assert_eq(fn_scope.bindings["foo"], nil, "foo should NOT be in function scope")
  local block_scope = fn_scope.children[1]
  assert_eq(block_scope.type, "block")
  assert(block_scope.bindings["foo"] ~= nil, "foo should be in block scope")
  assert_eq(block_scope.bindings["foo"].kind, "function")
end)
