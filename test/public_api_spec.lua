local ljs = require("ljs")
local parser = require("ljs.parser")

describe("ljs.parse()", function()
  it("parse returns ast on valid source", function()
    local ast, err = ljs.parse("let x = 42;")
    assert.is_not_nil(ast)
    assert.are.equal("Program", ast.type)
    assert.are.equal(1, #ast.body)
    assert.are.equal(nil, err)
  end)

  it("parse returns error on invalid source", function()
    local ast, err = ljs.parse("let x = ;")
    assert.are.equal(nil, ast)
    assert.is_not_nil(err)
  end)
end)

describe("ljs.parse_tokens()", function()
  it("parse_tokens accepts pre-built token array", function()
    local tokens = parser.tokenize("let x = 1;")
    assert.is_not_nil(tokens)
    local ast, err = ljs.parse_tokens(tokens)
    assert.is_not_nil(ast)
    assert.are.equal("Program", ast.type)
    assert.are.equal(nil, err)
  end)
end)

describe("ljs.tokenize()", function()
  it("tokenize returns tokens on valid source", function()
    local tokens, err = ljs.tokenize("let x = 1;")
    assert.is_not_nil(tokens)
    assert(#tokens > 0)
    assert.are.equal(nil, err)
    assert.are.equal("let", tokens[1].type)
  end)
end)

describe("ljs.transpile()", function()
  it("transpile returns Lua code on valid source", function()
    local code, err = ljs.transpile("let x = 42;")
    assert.is_not_nil(code)
    assert.are.equal(nil, err)
    -- Verify it's loadable Lua
    local fn, load_err = load(code)
    assert.is_not_nil(fn)
  end)

  it("transpile returns error on invalid source", function()
    local code, err = ljs.transpile("let x = ;")
    assert.are.equal(nil, code)
    assert.is_not_nil(err)
  end)

  it("transpile script mode: no implicit return", function()
    local code, err = ljs.transpile("1 + 2")
    assert.are.equal(nil, err)
    assert.is_not_nil(code)
    local fn = load(code)
    assert.is_not_nil(fn)
    local ok, result = pcall(fn)
    assert(ok, "expected pcall success, got: " .. tostring(result))
    assert.are.equal(nil, result, "script mode should not implicitly return")
  end)
end)

describe("ljs.transpile_ast()", function()
  it("transpile_ast accepts parsed AST", function()
    local ast, err = ljs.parse("let x = 5;")
    local code = ljs.transpile_ast(ast)
    assert.is_not_nil(code)
    local fn = load(code)
    assert.is_not_nil(fn)
  end)

  it("transpile_ast equals preamble + emit", function()
    local ast = ljs.parse("let x = 1 + 2;")
    local expected = ljs.preamble() .. ljs.emit(ast)
    local actual = ljs.transpile_ast(ast)
    assert.are.equal(expected, actual)
  end)
end)

describe("ljs.preamble()", function()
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
end)

describe("ljs.load_runtime() — preamble env factory", function()
  it("load_runtime returns a function (thunk)", function()
    local make_env = ljs.load_runtime()
    assert.are.equal("function", type(make_env))
  end)

  it("calling the thunk returns a table (env)", function()
    local make_env = ljs.load_runtime()
    local env = make_env()
    assert.are.equal("table", type(env))
  end)

  it("two thunk calls return different env tables", function()
    local make_env = ljs.load_runtime()
    local env1 = make_env()
    local env2 = make_env()
    assert.are_not.equal(env1, env2)
  end)

  it("env contains _ljs_* runtime identifiers and JS globals", function()
    local env = ljs.load_runtime()()
    assert.are.equal("function", type(env._ljs_add))
    assert.are.equal("table", type(env.Object))
    assert.are.equal("table", type(env._ljs_global))
  end)

  it("env._ljs_global differs across calls (isolation)", function()
    local make_env = ljs.load_runtime()
    local env1 = make_env()
    local env2 = make_env()
    assert.are_not.equal(env1._ljs_global, env2._ljs_global)
  end)

  it("user code loaded with env executes correctly", function()
    local env = ljs.load_runtime()()
    local fn = load("return _ljs_add(2, 3)", nil, "t", env)
    assert.is_not_nil(fn)
    assert.are.equal(5, fn())
  end)
end)

describe("opts.preamble = false — emit user code without preamble", function()
  it("transpile with preamble=false omits the preamble", function()
    local code = ljs.transpile("var x = 1;", { preamble = false })
    assert.is_not_nil(code)
    assert(not code:find("local function _ljs_add", 1, true), "should not contain preamble")
  end)

  it("transpile with preamble=false still contains user code", function()
    local code = ljs.transpile("var x = 1;", { preamble = false })
    assert.is_not_nil(code)
    assert.are_not.equal(nil, code:find("x = 1", 1, true), "should contain user code")
  end)

  it("transpile default still includes the preamble (backward compat)", function()
    local code = ljs.transpile("var x = 1;")
    assert.is_not_nil(code)
    assert.is_not_nil(code:find("local function _ljs_add", 1, true), "should contain preamble")
  end)

  it("transpile_ast default still includes the preamble", function()
    local ast = ljs.parse("var x = 1;")
    local code = ljs.transpile_ast(ast)
    assert.is_not_nil(code:find("local function _ljs_add", 1, true), "should contain preamble")
  end)

  it("user code without preamble runs against a fresh env", function()
    local code = ljs.transpile("return 1 + 2", { preamble = false, mode = "eval" })
    local env = ljs.load_runtime()()
    local fn = load(code, nil, "t", env)
    assert.is_not_nil(fn)
    assert.are.equal(3, fn())
  end)

  it("isolation: prototype mutation in one env does not leak to another", function()
    local make_env = ljs.load_runtime()
    local env1 = make_env()
    local env2 = make_env()
    local code = ljs.transpile(
      "Object.prototype.evil = 1",
      { preamble = false, mode = "eval" }
    )
    local fn = load(code, nil, "t", env1)
    assert.is_not_nil(fn)
    fn()
    -- env1's Object.prototype received the mutation.
    assert.are.equal(1, rawget(env1.Object.prototype, "evil"))
    -- env2's Object.prototype is independent: no leak. (rawget bypasses the
    -- prototype's __index which would otherwise return _ljs_undefined.)
    assert.are.equal(nil, rawget(env2.Object.prototype, "evil"))
  end)
end)

describe("ljs.emit()", function()
  it("emit returns user code only", function()
    local ast = ljs.parse("let x = 42;")
    local code = ljs.emit(ast)
    assert.is_not_nil(code)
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
    assert.is_not_nil(fn)
  end)

  it("multi-file pattern: one preamble + multiple emits", function()
    local ast1 = ljs.parse("let x = 42;")
    local ast2 = ljs.parse("let y = 10;")
    local code = ljs.preamble() .. ljs.emit(ast1) .. ljs.emit(ast2)
    local fn = load(code)
    assert.is_not_nil(fn)
  end)
end)

describe("ljs.run() — expression evaluation", function()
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
    assert.is_not_nil(err)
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
end)

describe("ljs.load() — compile to callable function", function()
  it("load returns callable function", function()
    local fn, err = ljs.load("1 + 2")
    assert.are.equal(nil, err)
    assert.is_not_nil(fn)
    assert.are.equal(3, fn())
  end)

  it("load function returns expression result", function()
    local fn, err = ljs.load("let x = 7; x * 3")
    assert.are.equal(nil, err)
    assert.is_not_nil(fn)
    assert.are.equal(21, fn())
  end)

  it("load function returns JS function callable with args", function()
    local fn, err = ljs.load("function add(a, b) { return a + b; }\nadd")
    assert.are.equal(nil, err)
    assert.is_not_nil(fn)
    local add = fn()
    assert.is_not_nil(add)
    assert.are.equal(7, add(3, 4))
  end)

  it("load function returns JS arrow callable with args", function()
    local fn, err = ljs.load("let mul = (a, b) => a * b; mul")
    assert.are.equal(nil, err)
    assert.is_not_nil(fn)
    local mul = fn()
    assert.is_not_nil(mul)
    assert.are.equal(12, mul(3, 4))
  end)

  it("run returns JS function callable with args", function()
    local add, err = ljs.run("function add(a, b) { return a + b; }\nadd")
    assert.are.equal(nil, err)
    assert.is_not_nil(add)
    assert.are.equal(7, add(3, 4))
  end)

  it("load returns error on invalid source", function()
    local fn, err = ljs.load("let x = ;")
    assert.are.equal(nil, fn)
    assert.is_not_nil(err)
  end)

  it("load returns error on invalid Lua output", function()
    local fn, err = ljs.load("class {")
    assert.are.equal(nil, fn)
    assert.is_not_nil(err)
  end)
end)

describe("Invariants", function()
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
      assert.is_not_nil(fn)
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
      assert.is_not_nil(code)
      local fn, load_err = load(code)
      assert.is_not_nil(fn)
    end
  end)
end)

describe("ljs.format_error()", function()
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
end)
