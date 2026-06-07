local ljs = require("ljs.transpile")

local function try_transpile(js_code, meta)
  local results = { pcall(ljs.transpile_source, js_code) }
  local ok = results[1]
  if not ok then
    if meta and meta.negative and meta.negative.phase == "parse" then
      return "pass", nil, nil
    end
    local err_obj = results[2]
    local msg = type(err_obj) == "table"
        and tostring(err_obj.message or err_obj)
      or tostring(err_obj):match("^[^\n]*")
    return "error", msg, nil
  end

  local lua_code = results[2]
  if not lua_code then
    if meta and meta.negative and meta.negative.phase == "parse" then
      return "pass", nil, nil
    end
    local err_obj = results[3]
    local msg
    if err_obj then
      msg = type(err_obj) == "table"
          and tostring(err_obj.message or err_obj)
        or tostring(err_obj):match("^[^\n]*")
    end
    return "error", msg or "transpile returned nil", nil
  end

  if meta and meta.negative and meta.negative.phase == "parse" then
    return "fail", "expected parse error but transpilation succeeded", lua_code
  end

  return "ok", nil, lua_code
end

return {
  try_transpile = try_transpile,
}
