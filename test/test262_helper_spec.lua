local t262x = require("test.helpers.test262_transpile")
local ljs = require("ljs")

-- try_transpile now returns user code only (preamble=false, #968); load it
-- against a fresh runtime env to execute.
local function load_with_env(lua_code)
  local env = ljs.load_runtime()()
  return load(lua_code, nil, "t", env)
end

describe("try_transpile error handling", function()
  it("preserves parse error message instead of generic 'transpile returned nil'", function()
    local status, detail = t262x.try_transpile("let x = ;")
    assert.are.equal("error", status)
    assert.is_not_nil(detail:match("Unexpected token"))
    assert.are.equal(nil, detail:match("transpile returned nil"))
  end)

  it("transpiled code throws ReferenceError for undeclared variables (runtime_ref_check)", function()
    local status, _, lua_code = t262x.try_transpile("undeclaredVar + 1;")
    assert.are.equal("ok", status, "transpile should succeed")
    local fn, load_err = load_with_env(lua_code)
    assert.is_not_nil(fn, "load failed: " .. tostring(load_err))
    local ok, err = pcall(fn)
    assert.is_false(ok, "expected runtime error for undeclared variable")
    local err_name = type(err) == "table" and err.name or "not a table"
    assert.are.equal("ReferenceError", err_name, "expected ReferenceError, got: " .. tostring(err_name))
  end)

  it("transpiled user code runs against a runtime env (preamble isolation, #968)", function()
    -- Sanity: try_transpile output has no preamble but runs against a fresh env.
    local status, _, lua_code = t262x.try_transpile("var x = 2 + 3;")
    assert.are.equal("ok", status)
    assert.is_nil(lua_code:find("local function _ljs_add", 1, true), "should not contain preamble")
    local fn, load_err = load_with_env(lua_code)
    assert.is_not_nil(fn, "load failed: " .. tostring(load_err))
    local ok, err = pcall(fn)
    assert(ok, "expected execution to succeed, got: " .. tostring(err))
  end)
end)
