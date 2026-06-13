local ljs = require("ljs.transpile")

local function format_err(err_obj)
  if type(err_obj) == "table" then
    return tostring(err_obj.message or err_obj)
  end
  return tostring(err_obj):match("^[^\n]*")
end

local function try_transpile(js_code, meta)
  local results = { pcall(ljs.transpile_source, js_code, { runtime_ref_check = true, preamble = false }) }
  local ok = results[1]
  if not ok then
    if meta and meta.negative and meta.negative.phase == "parse" then
      return "pass", nil, nil
    end
    local msg = format_err(results[2])
    return "error", msg, nil
  end

  local lua_code = results[2]
  if not lua_code then
    if meta and meta.negative and meta.negative.phase == "parse" then
      return "pass", nil, nil
    end
    local msg = results[3] and format_err(results[3]) or "transpile returned nil"
    return "error", msg, nil
  end

  if meta and meta.negative and meta.negative.phase == "parse" then
    return "fail", "expected parse error but transpilation succeeded", lua_code
  end

  return "ok", nil, lua_code
end

return {
  try_transpile = try_transpile,
}
