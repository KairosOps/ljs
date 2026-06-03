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
