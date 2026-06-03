local scope = require("ljs.scope")
local T = require("test.ljs_test")
local test, assert_eq, assert_table_eq = T.test, T.assert_eq, T.assert_table_eq

test("new: creates global scope with correct fields", function()
  local s = scope.new("global")
  assert_eq(s.type, "global")
  assert_eq(s.parent, nil)
  assert_table_eq(s.bindings, {})
  assert_table_eq(s.children, {})
end)

test("new: creates function scope with parent link", function()
  local parent = scope.new("global")
  local child = scope.new("function", parent)
  assert_eq(child.type, "function")
  assert_eq(child.parent, parent)
end)

test("new: rejects invalid scope type", function()
  local ok, err = pcall(scope.new, "invalid")
  assert_eq(ok, false)
  assert_eq(err:match("invalid scope type") ~= nil, true)
end)

test("declare: var returns binding with correct fields", function()
  local s = scope.new("global")
  local node = { type = "VariableDeclarator" }
  local b = scope.declare(s, "x", "var", node)
  assert(b ~= nil, "expected binding, got nil")
  assert_eq(b.name, "x")
  assert_eq(b.kind, "var")
  assert_eq(b.node, node)
  assert_eq(b.hoisted, false)
end)

test("declare: let returns binding", function()
  local s = scope.new("block")
  local node = { type = "VariableDeclarator" }
  local b = scope.declare(s, "y", "let", node)
  assert(b ~= nil, "expected binding, got nil")
  assert_eq(b.name, "y")
  assert_eq(b.kind, "let")
  assert_eq(b.hoisted, false)
end)

test("declare: const returns binding", function()
  local s = scope.new("block")
  local node = { type = "VariableDeclarator" }
  local b = scope.declare(s, "z", "const", node)
  assert(b ~= nil, "expected binding, got nil")
  assert_eq(b.name, "z")
  assert_eq(b.kind, "const")
end)

test("declare: function returns binding", function()
  local s = scope.new("global")
  local node = { type = "FunctionDeclaration" }
  local b = scope.declare(s, "f", "function", node)
  assert(b ~= nil, "expected binding, got nil")
  assert_eq(b.name, "f")
  assert_eq(b.kind, "function")
end)

test("declare: param returns binding", function()
  local s = scope.new("function")
  local node = { type = "Identifier" }
  local b = scope.declare(s, "p", "param", node)
  assert(b ~= nil, "expected binding, got nil")
  assert_eq(b.name, "p")
  assert_eq(b.kind, "param")
end)

test("declare: catch returns binding", function()
  local s = scope.new("catch")
  local node = { type = "Identifier" }
  local b = scope.declare(s, "e", "catch", node)
  assert(b ~= nil, "expected binding, got nil")
  assert_eq(b.name, "e")
  assert_eq(b.kind, "catch")
end)

test("declare: duplicate var merges and returns existing binding", function()
  local s = scope.new("global")
  local node1 = { type = "VariableDeclarator", id = 1 }
  local node2 = { type = "VariableDeclarator", id = 2 }
  local b1 = scope.declare(s, "x", "var", node1)
  local b2 = scope.declare(s, "x", "var", node2)
  assert(b1 ~= nil, "expected binding, got nil")
  assert(b2 ~= nil, "expected binding, got nil")
  assert_eq(b2, b1)
  assert_eq(b2.node, node1)
end)

test("declare: duplicate let returns nil and error", function()
  local s = scope.new("block")
  local node = { type = "VariableDeclarator" }
  scope.declare(s, "x", "let", node)
  local b, err = scope.declare(s, "x", "let", node)
  assert_eq(b, nil)
  assert(err ~= nil, "expected error message, got nil")
  assert_eq(err:match("duplicate lexical declaration") ~= nil, true)
end)

test("declare: duplicate const returns nil and error", function()
  local s = scope.new("block")
  local node = { type = "VariableDeclarator" }
  scope.declare(s, "x", "const", node)
  local b, err = scope.declare(s, "x", "const", node)
  assert_eq(b, nil)
  assert(err ~= nil, "expected error message, got nil")
  assert_eq(err:match("duplicate lexical declaration") ~= nil, true)
end)

test("declare: let then var in same scope returns error", function()
  local s = scope.new("block")
  local node = { type = "VariableDeclarator" }
  scope.declare(s, "x", "let", node)
  local b, err = scope.declare(s, "x", "var", node)
  assert_eq(b, nil)
  assert(err ~= nil, "expected error message, got nil")
  assert_eq(err:match("duplicate lexical declaration") ~= nil, true)
end)
