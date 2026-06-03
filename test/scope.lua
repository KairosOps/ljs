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
