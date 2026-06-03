---@diagnostic disable: need-check-nil, param-type-mismatch
local parser = require("ljs.parser")
local scope = require("ljs.scope")
local T = require("test.ljs_test")
local test, assert_eq = T.test, T.assert_eq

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

test("check_undeclared: undeclared identifier in call argument", function()
  local ast = parse("console.log(x)")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  local u = find_undeclared(result, "x")
  assert(u ~= nil, "expected x to be undeclared")
  assert_eq(u.name, "x")
end)

test("check_undeclared: declared var is not undeclared", function()
  local ast = parse("var x = 1; console.log(x)")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  assert_eq(find_undeclared(result, "x"), nil)
  assert_eq(find_undeclared(result, "console"), nil)
end)

test("check_undeclared: function param resolves", function()
  local ast = parse("function f(a) { return a; }")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  assert_eq(#result, 0)
end)

test("check_undeclared: default globals are not undeclared", function()
  local ast = parse("console.log(Math.PI)")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  assert_eq(#result, 0)
end)

test("check_undeclared: custom globals option", function()
  local ast = parse("console.log(myHostVar)")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root, { globals = { myHostVar = true } })
  assert_eq(find_undeclared(result, "myHostVar"), nil)
  assert(find_undeclared(result, "console") ~= nil, "console not in custom globals")
end)

test("check_undeclared: scope chain resolution", function()
  local ast = parse("function f() { var x; function g() { return x; } }")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  assert_eq(#result, 0)
end)

test("check_undeclared: unresolved across scope chain", function()
  local ast = parse("function f(a) { return a + b; }")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  assert_eq(find_undeclared(result, "a"), nil)
  assert(find_undeclared(result, "b") ~= nil, "expected b to be undeclared")
end)

test("check_undeclared: block-scoped let not visible outside", function()
  local ast = parse("{ let x; } console.log(x)")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  assert(find_undeclared(result, "x") ~= nil, "x should be undeclared outside block")
end)

test("check_undeclared: typeof undeclared is not flagged (§13.5.3)", function()
  local ast = parse("typeof x")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  assert_eq(#result, 0)
end)

test("check_undeclared: typeof mixed with other refs", function()
  local ast = parse('typeof x === "undefined" ? y : x')
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  local x_refs = {}
  for _, u in ipairs(result) do
    if u.name == "x" then
      x_refs[#x_refs + 1] = u
    end
  end
  assert_eq(#x_refs, 1, "second x (not under typeof) should be flagged")
  assert(find_undeclared(result, "y") ~= nil, "y should be flagged")
end)

test("check_undeclared: delete undeclared is not flagged (sloppy mode)", function()
  local ast = parse("delete x")
  local root = scope.build(ast)
  local result = scope.check_undeclared(root)
  assert_eq(#result, 0)
end)
