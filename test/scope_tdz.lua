---@diagnostic disable: param-type-mismatch
local parser = require("ljs.parser")
local scope = require("ljs.scope")
local T = require("test.ljs_test")
local test, assert_eq = T.test, T.assert_eq

local function parse(src)
  return parser.parse(src)
end

local function assert_tdz_error(src, expected_name)
  local ast = parse(src)
  local root = scope.build(ast)
  local ok, err = pcall(scope.check_tdz, root)
  if ok then
    error("expected TDZ error for: " .. src .. ", but check_tdz succeeded")
  end
  local msg = tostring(err)
  local expected = "Cannot access '" .. expected_name .. "' before initialization"
  assert(
    msg:find(expected, 1, true),
    "expected error containing '" .. expected .. "', got: " .. msg
  )
end

local function assert_tdz_ok(src)
  local ast = parse(src)
  local root = scope.build(ast)
  local ok, err = pcall(scope.check_tdz, root)
  if not ok then
    error("expected no TDZ error for: " .. src .. ", got: " .. tostring(err))
  end
end

test("block-level: use before let decl errors", function()
  assert_tdz_error("console.log(x); let x = 5;", "x")
end)

test("block-level: let decl before use is fine", function()
  assert_tdz_ok("let x = 5; console.log(x);")
end)

test("block-level: inner block TDZ errors", function()
  assert_tdz_error("{ console.log(x); let x = 2; }", "x")
end)

test("block-level: inner block separate scope is fine", function()
  assert_tdz_ok("let x = 1; { let x = 2; }")
end)

test("cross-declarator: let y = x, x = 1 errors", function()
  assert_tdz_error("let y = x, x = 1;", "x")
end)

test("cross-declarator: let a = b, b = 2 errors", function()
  assert_tdz_error("let a = b, b = 2;", "b")
end)

test("cross-declarator: let x = 1, y = x is fine", function()
  assert_tdz_ok("let x = 1, y = x;")
end)

test("self-reference: let x = x errors", function()
  assert_tdz_error("let x = x;", "x")
end)

test("self-reference: const x = x errors", function()
  assert_tdz_error("const x = x;", "x")
end)

test("self-reference: let x = x + 1 errors", function()
  assert_tdz_error("let x = x + 1;", "x")
end)

test("destructure: let {x = x} = {} errors", function()
  assert_tdz_error("let {x = x} = {};", "x")
end)

test("destructure: let [x = x] = [] errors", function()
  assert_tdz_error("let [x = x] = [];", "x")
end)

test("destructure: let {x = y, y = 1} = {} errors", function()
  assert_tdz_error("let {x = y, y = 1} = {};", "y")
end)

test("destructure: let {y = 1, x = y} = {} is fine", function()
  assert_tdz_ok("let {y = 1, x = y} = {};")
end)

test("destructure: let [y = 1, x = y] = [] is fine", function()
  assert_tdz_ok("let [y = 1, x = y] = [];")
end)

test("destructure: let {x = 1} = {} is fine", function()
  assert_tdz_ok("let {x = 1} = {};")
end)

test("destructure: let {x = y} = {} is fine", function()
  assert_tdz_ok("let {x = y} = {};")
end)

test("destructure: let {y = x} = {}, x = 1 errors", function()
  assert_tdz_error("let {y = x} = {}, x = 1;", "x")
end)

test("destructure: let x = 1, {y = x} = {} is fine", function()
  assert_tdz_ok("let x = 1, {y = x} = {};")
end)

test("destructure: let {a = 1, b = a, c = b} = {} is fine", function()
  assert_tdz_ok("let {a = 1, b = a, c = b} = {};")
end)

test("destructure: let {x: {y = y}} = {x: {}} errors", function()
  assert_tdz_error("let {x: {y = y}} = {x: {}};", "y")
end)

test("destructure: let {c = 1, a: {b = c}} = {a: {}} is fine", function()
  assert_tdz_ok("let {c = 1, a: {b = c}} = {a: {}};")
end)

test("destructure: let {a: {b = c}, c = 1} = {a: {}} errors", function()
  assert_tdz_error("let {a: {b = c}, c = 1} = {a: {}};", "c")
end)
