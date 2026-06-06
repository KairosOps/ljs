local function _ljs_is_function(x)
  if type(x) == "function" then
    return true
  end
  if type(x) == "table" then
    local raw = rawget(x, "_ljs_raw")
    if raw then
      return true
    end
    local mt = getmetatable(x)
    if mt and mt.__call then
      return true
    end
  end
  return false
end

local function _ljs_is_constructor(x)
  if type(x) == "table" then
    local raw = rawget(x, "_ljs_raw")
    if raw then
      if rawget(x, "prototype") then
        return true
      end
      local bound_target = rawget(x, "_ljs_bound_target")
      if bound_target then
        return _ljs_is_constructor(bound_target)
      end
    end
  end
  return false
end

local function _ljs_value_repr(x)
  if _ljs_is_undef(x) then
    return "undefined"
  elseif x == _ljs_null then
    return "null"
  elseif type(x) == "number" then
    if x ~= x then
      return "NaN"
    end
    if x == math.huge then
      return "Infinity"
    end
    if x == -math.huge then
      return "-Infinity"
    end
    return tostring(x)
  elseif type(x) == "string" then
    return string.format("%q", x)
  elseif type(x) == "boolean" then
    return tostring(x)
  elseif _ljs_is_symbol(x) then
    local desc = rawget(x, "_ljs_symbol_desc")
    if desc then
      return "Symbol(" .. desc .. ")"
    end
    return "Symbol()"
  elseif type(x) == "table" then
    local raw = rawget(x, "_ljs_raw")
    if raw then
      return "[Function]"
    end
    return "{(intermediate value)}"
  else
    return tostring(x)
  end
end
