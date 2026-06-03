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
