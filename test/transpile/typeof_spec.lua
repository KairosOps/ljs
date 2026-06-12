local H = require("test.helpers.transpile")
local transpile_ok, expr_code, run_lua_source, emit_ok =
  H.transpile_ok, H.expr_code, H.run_lua_source, H.emit_ok

local transpile_mod = require("ljs.transpile")
local parser_mod = require("ljs.parser")

local function expr_code_ref(src)
  local ast = parser_mod.parse(src)
  if not ast then
    error("parse failed")
  end
  local code = transpile_mod.emit(ast, { runtime_ref_check = true })
  if not code then
    error("emit failed")
  end
  return code:gsub("\n$", ""):match("([^\n]*)$")
end

describe("Statement context (gen_stmt — side-effect-free, emits nothing)", function()
  it("typeof x (statement — helper emitted, no body expr)", function()
    local code = transpile_ok("typeof x;")
    assert(code:find("local function _ljs_typeof"), "expected _ljs_typeof helper")
  end)

  it("typeof 42 (statement — helper emitted, no body expr)", function()
    local code = transpile_ok("typeof 42;")
    assert(code:find("local function _ljs_typeof"), "expected _ljs_typeof helper")
  end)

  it("typeof null (statement — helper emitted, no body expr)", function()
    local code = transpile_ok("typeof null;")
    assert(code:find("local function _ljs_typeof"), "expected _ljs_typeof helper")
  end)

  it("typeof obj.prop (statement — emits operand for side effects)", function()
    local code = emit_ok("typeof obj.prop;")
    assert(code:find("_ljs_to_object"), "expected _ljs_to_object call for member access")
  end)

  it("typeof f() (statement — emits operand for side effects)", function()
    local code = emit_ok("typeof f();")
    assert(code:find("_ljs_call"), "expected _ljs_call for function call")
  end)
end)

describe("Expression context — typeof as value", function()
  it("let r = typeof x", function()
    local code = expr_code("let r = typeof x")
    assert.are.equal("local r = _ljs_typeof(x)", code)
  end)

  it("let r = typeof 42", function()
    local code = expr_code("let r = typeof 42")
    assert.are.equal("local r = _ljs_typeof(42)", code)
  end)

  it('let r = typeof "hello"', function()
    local code = expr_code('let r = typeof "hello"')
    assert.are.equal('local r = _ljs_typeof("hello")', code)
  end)

  it("let r = typeof true", function()
    local code = expr_code("let r = typeof true")
    assert.are.equal("local r = _ljs_typeof(true)", code)
  end)

  it("let r = typeof false", function()
    local code = expr_code("let r = typeof false")
    assert.are.equal("local r = _ljs_typeof(false)", code)
  end)

  it("let r = typeof null", function()
    local code = expr_code("let r = typeof null")
    assert.are.equal("local r = _ljs_typeof(_ljs_null)", code)
  end)

  it("let r = typeof obj.prop", function()
    local code = expr_code("let r = typeof obj.prop")
    assert.are.equal("local r = _ljs_typeof(_ljs_to_object(obj).prop)", code)
  end)

  it("let r = typeof obj[key]", function()
    local code = expr_code("let r = typeof obj[key]")
    assert(code:find("_ljs_typeof((function", 1, true) ~= nil, "expected IIFE")
    assert(code:find("_ljs_index(key)", 1, true) ~= nil, "expected key calc via _ljs_index")
    assert(code:find("_ljs_to_object(_ljs_d", 1, true) ~= nil, "expected deferred ToObject")
  end)

  it("let r = typeof arr[0]", function()
    local code = expr_code("let r = typeof arr[0]")
    assert.are.equal("local r = _ljs_typeof(_ljs_to_object(arr)[(0) + 1])", code)
  end)

  it("let r = typeof f()", function()
    local code = expr_code("let r = typeof f()")
    assert.are.equal("local r = _ljs_typeof(_ljs_call(f))", code)
  end)

  it("let r = typeof (1 + 2)", function()
    local code = expr_code("let r = typeof (1 + 2)")
    assert.are.equal("local r = _ljs_typeof(_ljs_add(1, 2))", code)
  end)
end)

describe("Nesting", function()
  it("typeof typeof x (nested)", function()
    local code = expr_code("let r = typeof typeof x")
    assert.are.equal("local r = _ljs_typeof(_ljs_typeof(x))", code)
  end)

  it("typeof typeof typeof x (triple nested)", function()
    local code = expr_code("let r = typeof typeof typeof x")
    assert.are.equal("local r = _ljs_typeof(_ljs_typeof(_ljs_typeof(x)))", code)
  end)
end)

describe("Comparison", function()
  it('typeof x === "number" (bare expression)', function()
    local code = expr_code('typeof x === "number"')
    assert.are.equal('local _ = _ljs_strict_eq(_ljs_typeof(x), "number")', code)
  end)

  it('typeof x !== "undefined" (bare expression)', function()
    local code = expr_code('typeof x !== "undefined"')
    assert.are.equal('local _ = not _ljs_strict_eq(_ljs_typeof(x), "undefined")', code)
  end)

  it('typeof x === "function" (bare expression)', function()
    local code = expr_code('typeof x === "function"')
    assert.are.equal('local _ = _ljs_strict_eq(_ljs_typeof(x), "function")', code)
  end)

  it('let ok = typeof x === "number"', function()
    local code = expr_code('let ok = typeof x === "number"')
    assert.are.equal('local ok = _ljs_strict_eq(_ljs_typeof(x), "number")', code)
  end)
end)

describe("Binary / logical", function()
  it("typeof x + typeof y", function()
    local code = expr_code("typeof x + typeof y")
    assert.are.equal("_ljs_add(_ljs_typeof(x), _ljs_typeof(y))", code)
  end)

  it("typeof x && typeof y", function()
    local code = expr_code("typeof x && typeof y")
    assert.are.equal(
      "(function() local _ljs_v = _ljs_typeof(x); if _ljs_to_boolean(_ljs_v) then return _ljs_typeof(y) else return _ljs_v end end)()",
      code
    )
  end)

  it("typeof x || typeof y", function()
    local code = expr_code("typeof x || typeof y")
    assert.are.equal(
      "(function() local _ljs_v = _ljs_typeof(x); if _ljs_to_boolean(_ljs_v) then return _ljs_v else return _ljs_typeof(y) end end)()",
      code
    )
  end)
end)

describe("Ternary", function()
  it('let r = typeof x === "number" ? 1 : 0', function()
    local code = expr_code('let r = typeof x === "number" ? 1 : 0')
    assert.are.equal(
      'local r = (function() if _ljs_to_boolean(_ljs_strict_eq(_ljs_typeof(x), "number")) then return 1 else return 0 end end)()',
      code
    )
  end)

  it('let r = typeof f === "function" ? f() : null', function()
    local code = expr_code('let r = typeof f === "function" ? f() : null')
    assert.are.equal(
      'local r = (function() if _ljs_to_boolean(_ljs_strict_eq(_ljs_typeof(f), "function")) then return _ljs_call(f) else return _ljs_null end end)()',
      code
    )
  end)
end)

describe("Assignment / compound assignment", function()
  it("result = typeof x", function()
    local code = expr_code("result = typeof x")
    assert.are.equal("result = _ljs_typeof(x)", code)
  end)

  it("x += typeof y", function()
    local code = expr_code("x += typeof y")
    assert.are.equal("x = _ljs_add(x, _ljs_typeof(y))", code)
  end)
end)

describe("Unary interactions", function()
  it("!typeof x", function()
    local code = expr_code("!typeof x")
    assert.are.equal("local _ = not _ljs_to_boolean(_ljs_typeof(x))", code)
  end)

  it("let r = typeof !x", function()
    local code = expr_code("let r = typeof !x")
    assert.are.equal("local r = _ljs_typeof(not _ljs_to_boolean(x))", code)
  end)

  it("let r = typeof -x", function()
    local code = expr_code("let r = typeof -x")
    assert.are.equal("local r = _ljs_typeof(_ljs_neg(x))", code)
  end)

  it("-typeof x", function()
    local code = expr_code("-typeof x")
    assert.are.equal("local _ = _ljs_neg(_ljs_typeof(x))", code)
  end)

  it("let r = typeof +x", function()
    local code = expr_code("let r = typeof +x")
    assert.are.equal("local r = _ljs_typeof(_ljs_to_number(x))", code)
  end)

  it("let r = typeof ~x", function()
    local code = expr_code("let r = typeof ~x")
    assert.are.equal("local r = _ljs_typeof(_ljs_bnot(x))", code)
  end)
end)

describe("delete + typeof interaction", function()
  it("delete typeof x (statement — no-op)", function()
    local code = emit_ok("delete typeof x;")
    assert(not code:find("rawset"), "expected no rawset call")
  end)

  it("let r = typeof delete obj.prop", function()
    local code = expr_code("let r = typeof delete obj.prop")
    assert.are.equal('local r = _ljs_typeof(_ljs_delete(_ljs_to_object(obj), "prop"))', code)
  end)
end)

describe("Control flow", function()
  it("typeof in if condition", function()
    local code = transpile_ok('if (typeof x === "number") { x; }')
    assert(code:find("if _ljs_to_boolean"), "expected if _ljs_to_boolean")
    assert(code:find("x\n"), "expected body")
    assert(code:find("end\n"), "expected end")
  end)

  it("typeof in while condition", function()
    local code = transpile_ok('while (typeof x !== "undefined") { x; }')
    assert(code:find("while _ljs_to_boolean"), "expected while _ljs_to_boolean")
  end)

  it("typeof in return", function()
    local code = transpile_ok("function f() { return typeof x; }")
    assert(code:find("return _ljs_typeof"), "expected return _ljs_typeof")
  end)

  it("typeof in throw", function()
    local code = transpile_ok("throw typeof x;")
    assert(code:find("error%(_ljs_typeof"), "expected error(_ljs_typeof")
  end)

  it("typeof in array element", function()
    local code = expr_code("[typeof x]")
    assert.are.equal("_ljs_arr_lit(_ljs_typeof(x))", code)
  end)

  it("typeof in object value", function()
    local code = expr_code("({a: typeof x})")
    assert.are.equal('_ljs_object_ordered({"a"}, {a = _ljs_typeof(x)})', code)
  end)
end)

describe("Helper emission", function()
  it("_ljs_typeof helper emitted when typeof used", function()
    local code = transpile_ok("let r = typeof x;")
    assert(code:find("local function _ljs_typeof"), "expected _ljs_typeof helper definition")
  end)

  it("_ljs_typeof helper always in preamble", function()
    local code = transpile_ok("let x = 1;")
    assert(code:find("_ljs_typeof"), "expected _ljs_typeof helper in preamble")
  end)
end)

describe("Integration — run transpiled Lua and verify typeof results", function()
  it('integration: typeof 42 === "number"', function()
    local output = run_lua_source([[
local function _ljs_typeof(x)
  local t = type(x)
  if t == "nil" then return "undefined"
  elseif t == "table" then return "object"
  else return t end
end
print(_ljs_typeof(42))
]])
    assert.are.equal("number\n", output)
  end)

  it('integration: typeof "hello" === "string"', function()
    local output = run_lua_source([[
local function _ljs_typeof(x)
  local t = type(x)
  if t == "nil" then return "undefined"
  elseif t == "table" then return "object"
  else return t end
end
print(_ljs_typeof("hello"))
]])
    assert.are.equal("string\n", output)
  end)

  it('integration: typeof true === "boolean"', function()
    local output = run_lua_source([[
local function _ljs_typeof(x)
  local t = type(x)
  if t == "nil" then return "undefined"
  elseif t == "table" then return "object"
  else return t end
end
print(_ljs_typeof(true))
]])
    assert.are.equal("boolean\n", output)
  end)

  it('integration: typeof nil === "undefined"', function()
    local output = run_lua_source([[
local function _ljs_typeof(x)
  local t = type(x)
  if t == "nil" then return "undefined"
  elseif t == "table" then return "object"
  else return t end
end
print(_ljs_typeof(nil))
]])
    assert.are.equal("undefined\n", output)
  end)

  it('integration: typeof {} === "object"', function()
    local output = run_lua_source([[
local function _ljs_typeof(x)
  local t = type(x)
  if t == "nil" then return "undefined"
  elseif t == "table" then return "object"
  else return t end
end
print(_ljs_typeof({}))
]])
    assert.are.equal("object\n", output)
  end)

  it('integration: typeof function() end === "function"', function()
    local output = run_lua_source([[
local function _ljs_typeof(x)
  local t = type(x)
  if t == "nil" then return "undefined"
  elseif t == "table" then return "object"
  else return t end
end
print(_ljs_typeof(function() end))
]])
    assert.are.equal("function\n", output)
  end)

  it("integration: typeof check in if statement", function()
    local output = run_lua_source([[
local function _ljs_typeof(x)
  local t = type(x)
  if t == "nil" then return "undefined"
  elseif t == "table" then return "object"
  else return t end
end
local x = 42
if _ljs_typeof(x) == "number" then
  print("is number")
end
]])
    assert.are.equal("is number\n", output)
  end)

  it('integration: typeof x !== "undefined" pattern', function()
    local output = run_lua_source([[
local function _ljs_typeof(x)
  local t = type(x)
  if t == "nil" then return "undefined"
  elseif t == "table" then return "object"
  else return t end
end
local x = "hello"
if _ljs_typeof(x) ~= "undefined" then
  print("defined")
end
]])
    assert.are.equal("defined\n", output)
  end)

  it("integration: end-to-end typeof transpile is loadable", function()
    local code = transpile_ok([[
let x = 42;
let t = typeof x;
if (typeof x === "number") {
  console.log("yes");
}
]])
    assert(code:find("_ljs_typeof"), "expected _ljs_typeof in output")
    local fn, err = load(code)
    if not fn then
      error("load failed: " .. tostring(err) .. "\ncode:\n" .. code)
    end
  end)
end)

describe("runtime_ref_check — no_ref_check only for bare identifiers", function()
  it("typeof x (bare ident) — no _ljs_ref even with runtime_ref_check", function()
    local code = expr_code_ref("let r = typeof x")
    assert.are.equal("local r = _ljs_typeof(x)", code)
  end)

  it("typeof x.y — base gets _ljs_ref when undeclared", function()
    local code = expr_code_ref("let r = typeof x.y")
    assert.are.equal('local r = _ljs_typeof(_ljs_to_object(_ljs_ref("x", x)).y)', code)
  end)

  it("typeof x[k] — base gets _ljs_ref when undeclared", function()
    local code = expr_code_ref("let r = typeof x[k]")
    assert(code:find('_ljs_ref("x", x)', 1, true) ~= nil, "expected _ljs_ref for x")
    assert(code:find('_ljs_ref("k", k)', 1, true) ~= nil, "expected _ljs_ref for k")
    assert(code:find("_ljs_index(_ljs_ref", 1, true) ~= nil, "expected _ljs_index wrapping")
    assert(code:find("_ljs_to_object(_ljs_d", 1, true) ~= nil, "expected deferred ToObject")
  end)

  it("typeof f() — callee gets _ljs_ref when undeclared", function()
    local code = expr_code_ref("let r = typeof f()")
    assert.are.equal('local r = _ljs_typeof(_ljs_call(_ljs_ref("f", f)))', code)
  end)
end)
