local T = require("test.ljs_test")
local ljs = require("ljs")
local parser = require("ljs.parser")
local test, assert_eq = T.test, T.assert_eq

-- ============================================================================
-- ljs.parse()
-- ============================================================================

it("parse returns ast on valid source", function()
  local ast, err = ljs.parse("let x = 42;")
  assert(ast ~= nil, "expected ast")
  assert.are.equal("Program", ast.type)
  assert.are.equal(1, #ast.body)
  assert.are.equal(nil, err)
end)

it("parse returns error on invalid source", function()
  local ast, err = ljs.parse("let x = ;")
  assert.are.equal(nil, ast)
  assert(err ~= nil)
end)

-- ============================================================================
-- ljs.parse_tokens()
-- ============================================================================

it("parse_tokens accepts pre-built token array", function()
  local tokens = parser.tokenize("let x = 1;")
  assert(tokens ~= nil, "expected tokens")
  local ast, err = ljs.parse_tokens(tokens)
  assert(ast ~= nil, "expected ast")
  assert.are.equal("Program", ast.type)
  assert.are.equal(nil, err)
end)

-- ============================================================================
-- ljs.tokenize()
-- ============================================================================

it("tokenize returns tokens on valid source", function()
  local tokens, err = ljs.tokenize("let x = 1;")
  assert(tokens ~= nil, "expected tokens")
  assert(#tokens > 0)
  assert.are.equal(nil, err)
  assert.are.equal("let", tokens[1].type)
end)

-- ============================================================================
-- ljs.transpile()
-- ============================================================================

it("transpile returns Lua code on valid source", function()
  local code, err = ljs.transpile("let x = 42;")
  assert(code ~= nil)
  assert.are.equal(nil, err)
  -- Verify it's loadable Lua
  local fn, load_err = load(code)
  assert(fn ~= nil, "expected loadable Lua, got: " .. tostring(load_err))
end)

it("transpile returns error on invalid source", function()
  local code, err = ljs.transpile("let x = ;")
  assert.are.equal(nil, code)
  assert(err ~= nil)
end)

it("transpile script mode: no implicit return", function()
  local code, err = ljs.transpile("1 + 2")
  assert.are.equal(nil, err)
  assert(code ~= nil, "expected code")
  local fn = load(code)
  assert(fn ~= nil, "expected loadable function")
  local ok, result = pcall(fn)
  assert(ok, "expected pcall success, got: " .. tostring(result))
  assert.are.equal(nil, result, "script mode should not implicitly return")
end)

-- ============================================================================
-- ljs.transpile_ast()
-- ============================================================================

it("transpile_ast accepts parsed AST", function()
  local ast, err = ljs.parse("let x = 5;")
  local code = ljs.transpile_ast(ast)
  assert(code ~= nil)
  local fn = load(code)
  assert(fn ~= nil)
end)

it("transpile_ast equals preamble + emit", function()
  local ast = ljs.parse("let x = 1 + 2;")
  local expected = ljs.preamble() .. ljs.emit(ast)
  local actual = ljs.transpile_ast(ast)
  assert.are.equal(expected, actual)
end)

-- ============================================================================
-- ljs.preamble()
-- ============================================================================

it("preamble returns non-empty string", function()
  local p = ljs.preamble()
  assert(type(p) == "string")
  assert(#p > 0)
end)

it("preamble contains all helpers", function()
  local p = ljs.preamble()
  assert(p:find("local function _ljs_add"), "expected _ljs_add")
  assert(p:find("local function _ljs_to_int32"), "expected _ljs_to_int32")
  assert(p:find("local function _ljs_to_number"), "expected _ljs_to_number")
  assert(p:find("local function _ljs_to_boolean"), "expected _ljs_to_boolean")
  assert(p:find("local function _ljs_fn"), "expected _ljs_fn")
  assert(p:find("local function _ljs_ctor"), "expected _ljs_ctor")
  assert(p:find("local function _ljs_call"), "expected _ljs_call")
  assert(p:find("local function _ljs_typeof"), "expected _ljs_typeof")
end)

it("preamble contains proto declarations", function()
  local p = ljs.preamble()
  assert(p:find("_ljs_object_prototype"), "expected _ljs_object_prototype")
  assert(p:find("_ljs_function_prototype"), "expected _ljs_function_prototype")
end)

it("preamble contains arrow_this init", function()
  local p = ljs.preamble()
  assert(p:find("local _ljs_arrow_this = _ljs_global"), "expected _ljs_arrow_this init")
end)

it("preamble contains runtime std lib", function()
  local p = ljs.preamble()
  assert(p:find("local Object"), "expected Object in runtime")
  assert(p:find("local console"), "expected console in runtime")
  assert(p:find("local Array"), "expected Array in runtime")
end)

it("preamble is idempotent (cached)", function()
  local p1 = ljs.preamble()
  local p2 = ljs.preamble()
  assert.are.equal(p2, p1)
end)

it("preamble ordering: proto before helpers before runtime", function()
  local p = ljs.preamble()
  local proto_pos = p:find("local _ljs_object_prototype", 1, true)
  local arrow_pos = p:find("local _ljs_arrow_this = _ljs_global", 1, true)
  local helper_pos = p:find("local function _ljs_to_int32", 1, true)
  local runtime_pos = p:find("local Object", 1, true)
  assert(proto_pos < arrow_pos, "proto before arrow_this")
  assert(arrow_pos < helper_pos, "arrow_this before helpers")
  assert(helper_pos < runtime_pos, "helpers before runtime")
end)

-- ============================================================================
-- ljs.emit()
-- ============================================================================

it("emit returns user code only", function()
  local ast = ljs.parse("let x = 42;")
  local code = ljs.emit(ast)
  assert(code ~= nil)
  assert(type(code) == "string")
  assert(#code > 0)
end)

it("emit does not contain helpers", function()
  local ast = ljs.parse("let x = 1 + 2;")
  local code = ljs.emit(ast)
  assert(not code:find("local function _ljs_add"), "emit should not contain helpers")
  assert(not code:find("local function _ljs_call"), "emit should not contain helpers")
  assert(not code:find("_ljs_object_prototype"), "emit should not contain proto")
end)

it("emit does not contain runtime std lib", function()
  local ast = ljs.parse("let x = 42;")
  local code = ljs.emit(ast)
  assert(not code:find("local Object"), "emit should not contain Object")
  assert(not code:find("local console"), "emit should not contain console")
end)

it("emit does not contain _ljs_arrow_this init", function()
  local ast = ljs.parse("let x = 42;")
  local code = ljs.emit(ast)
  assert(not code:find("local _ljs_arrow_this"), "emit should not contain arrow_this init")
end)

it("preamble + emit produces loadable Lua", function()
  local ast = ljs.parse("let x = 1 + 2;")
  local code = ljs.preamble() .. ljs.emit(ast)
  local fn = load(code)
  assert(fn ~= nil)
end)

it("multi-file pattern: one preamble + multiple emits", function()
  local ast1 = ljs.parse("let x = 42;")
  local ast2 = ljs.parse("let y = 10;")
  local code = ljs.preamble() .. ljs.emit(ast1) .. ljs.emit(ast2)
  local fn = load(code)
  assert(fn ~= nil)
end)

-- ============================================================================
-- ljs.run() — expression evaluation
-- ============================================================================

it("run returns expression result for single expression", function()
  local result, err = ljs.run("1 + 2")
  assert.are.equal(nil, err)
  assert.are.equal(3, result)
end)

it("run returns expression result with variables", function()
  local result, err = ljs.run("let x = 10; x + 3")
  assert.are.equal(nil, err)
  assert.are.equal(13, result)
end)

it("run returns nil when last statement is not an expression", function()
  local result, err = ljs.run("let x = 42;")
  assert.are.equal(nil, err)
  assert.are.equal(nil, result)
end)

it("run returns error on invalid source", function()
  local result, err = ljs.run("let x = ;")
  assert.are.equal(nil, result)
  assert(err ~= nil)
end)

it("run evaluates ternary expression", function()
  local result, err = ljs.run("true ? 1 : 0")
  assert.are.equal(nil, err)
  assert.are.equal(1, result)
end)

it("run evaluates typeof expression", function()
  local result, err = ljs.run("typeof 42")
  assert.are.equal(nil, err)
  assert.are.equal("number", result)
end)

it("run evaluates prefix increment", function()
  local result, err = ljs.run("let x = 5; ++x")
  assert.are.equal(nil, err)
  assert.are.equal(6, result)
end)

it("run evaluates postfix increment", function()
  local result, err = ljs.run("let x = 5; x++")
  assert.are.equal(nil, err)
  assert.are.equal(5, result)
end)

it("run evaluates delete expression", function()
  local result, err = ljs.run("let obj = {a: 1, b: 2}; delete obj.a")
  assert.are.equal(nil, err)
  assert.are.equal(true, result)
end)

-- ============================================================================
-- ljs.load() — compile to callable function
-- ============================================================================

it("load returns callable function", function()
  local fn, err = ljs.load("1 + 2")
  assert.are.equal(nil, err)
  assert(fn ~= nil, "expected function")
  assert.are.equal(3, fn())
end)

it("load function returns expression result", function()
  local fn, err = ljs.load("let x = 7; x * 3")
  assert.are.equal(nil, err)
  assert(fn ~= nil, "expected function")
  assert.are.equal(21, fn())
end)

it("load function returns JS function callable with args", function()
  local fn, err = ljs.load("function add(a, b) { return a + b; }\nadd")
  assert.are.equal(nil, err)
  assert(fn ~= nil, "expected function")
  local add = fn()
  assert(add ~= nil, "expected inner function")
  assert.are.equal(7, add(3, 4))
end)

it("load function returns JS arrow callable with args", function()
  local fn, err = ljs.load("let mul = (a, b) => a * b; mul")
  assert.are.equal(nil, err)
  assert(fn ~= nil, "expected function")
  local mul = fn()
  assert(mul ~= nil, "expected inner function")
  assert.are.equal(12, mul(3, 4))
end)

it("run returns JS function callable with args", function()
  local add, err = ljs.run("function add(a, b) { return a + b; }\nadd")
  assert.are.equal(nil, err)
  assert(add ~= nil, "expected function")
  assert.are.equal(7, add(3, 4))
end)

it("load returns error on invalid source", function()
  local fn, err = ljs.load("let x = ;")
  assert.are.equal(nil, fn)
  assert(err ~= nil)
end)

it("load returns error on invalid Lua output", function()
  local fn, err = ljs.load("class {")
  assert.are.equal(nil, fn)
  assert(err ~= nil)
end)

-- ============================================================================
-- Invariants
-- ============================================================================

it("invariant: run result equals load()() for expressions", function()
  local sources = {
    "1 + 2",
    "let x = 3; x + 4",
    "5 * 6 + 2",
    "true ? 10 : 20",
    "typeof 'hello'",
  }
  for _, src in ipairs(sources) do
    local run_result, run_err = ljs.run(src)
    local fn, load_err = ljs.load(src)
    assert.are.equal(nil, run_err, "run error for: " .. src)
    assert.are.equal(nil, load_err, "load error for: " .. src)
    assert(fn ~= nil, "expected function for: " .. src)
    assert.are.equal(fn(), run_result, "run != load()() for: " .. src)
  end
end)

it("invariant: transpile output is always loadable Lua", function()
  local sources = {
    "let x = 1;",
    "let x = 1; let y = 2; let z = x + y;",
    "function f(n) { return n * 2; }",
    "if (true) { let a = 1; } else { let b = 2; }",
    "while (false) { let a = 1; }",
    "for (let i = 0; i < 10; i = i + 1) { let a = i; }",
    "let arr = [1, 2, 3];",
    "let obj = {a: 1, b: 2};",
    "let x = true ? 1 : 0;",
    "try { let a = 1; } catch (e) { let b = 2; }",
    "switch (1) { case 1: break; default: let a = 1; }",
    "let f = (a, b) => { return a + b; };",
    "typeof 42",
    "let x = 5; x++",
    "let x = 5; ++x",
    "let obj = {a: 1}; delete obj.a",
  }
  for _, src in ipairs(sources) do
    local code, err = ljs.transpile(src)
    assert.are.equal(nil, err, "transpile error for: " .. src)
    assert(code ~= nil, "expected code for: " .. src)
    local fn, load_err = load(code)
    assert(fn ~= nil, "load error for: " .. src .. "\n  " .. tostring(load_err))
  end
end)

-- ============================================================================
-- ljs.format_error()
-- ============================================================================

it("format_error returns message with source context", function()
  local source = "let x = 1\nlet y = ;"
  local err = parser.make_parse_error("Unexpected token ;", 2, 9)
  local formatted = parser.format_error(err, source)
  assert(string.find(formatted, "let y = ;"), "should contain source line")
  assert(string.find(formatted, "^"), "should contain caret")
end)

it("format_error handles missing source", function()
  local err = parser.make_parse_error("test error", 1, 1)
  local formatted = parser.format_error(err, nil)
  assert.are.equal("test error", formatted)
end)

it("format_error handles line=0 errors", function()
  local err = parser.make_parse_error("internal error", 0, 0)
  local formatted = parser.format_error(err, "some source")
  assert.are.equal("internal error", formatted)
end)

it("format_error handles col=0 with valid line", function()
  local err = parser.make_parse_error("internal error", 1, 0)
  local formatted = parser.format_error(err, "let x = 1;")
  assert(string.find(formatted, "let x = 1;"), "should contain source line")
  assert(string.find(formatted, "^"), "should contain caret")
end)
