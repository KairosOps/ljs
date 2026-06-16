local transpile = require("ljs.transpile")
local parser = require("ljs.parser")
local assert = require("luassert")

local function transpile_js(js)
  local ast, err = parser.parse(js)
  if not ast then
    error("parse failed: " .. tostring(err))
  end
  local code, err2 = transpile.transpile(ast, {
    semantic_config = { mode = "runtime" },
  })
  if not code then
    error("transpile failed: " .. tostring(err2))
  end
  return code
end

local function exec_js(js)
  local code = transpile_js(js)
  local env = setmetatable({}, { __index = _G })
  local fn, load_err = load(code, js, "t", env)
  if not fn then
    error("load failed: " .. tostring(load_err) .. "\ncode:\n" .. code)
  end
  return fn()
end

local function eval_js(js_expr)
  return exec_js("return " .. js_expr .. ";")
end

local function assert_js(js_expr, expected, msg)
  assert.are.equal(expected, eval_js(js_expr), msg or js_expr)
end

return {
  transpile_js = transpile_js,
  exec_js = exec_js,
  eval_js = eval_js,
  assert_js = assert_js,
}
