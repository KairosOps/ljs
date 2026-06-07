local ljs = require("ljs.transpile")

local function try_transpile(js_code, meta)
  local ok, lua_code_or_err = pcall(ljs.transpile_source, js_code)
  if not ok then
    if meta and meta.negative and meta.negative.phase == "parse" then
      return "pass", nil, nil
    end
    local msg = type(lua_code_or_err) == "table"
        and tostring(lua_code_or_err.message or lua_code_or_err)
      or tostring(lua_code_or_err):match("^[^\n]*")
    return "error", msg, nil
  end

  local lua_code = lua_code_or_err
  if not lua_code then
    if meta and meta.negative and meta.negative.phase == "parse" then
      return "pass", nil, nil
    end
    return "error", "transpile returned nil", nil
  end

  if meta and meta.negative and meta.negative.phase == "parse" then
    return "fail", "expected parse error but transpilation succeeded", lua_code
  end

  return "ok", nil, lua_code
end

return {
  try_transpile = try_transpile,
}
