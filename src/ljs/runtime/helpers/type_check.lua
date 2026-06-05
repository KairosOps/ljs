local function _ljs_is_undef(x)
  return x == nil or x == _ljs_undefined
end

local function _ljs_is_nilish(x)
  return x == nil or x == _ljs_null or x == _ljs_undefined
end

local function _ljs_ref(name, value)
  if value == nil then
    error(
      setmetatable({ message = name .. " is not defined" }, { __index = ReferenceError.prototype }),
      0
    )
  end
  return value
end

local function _ljs_typeof(x)
  if _ljs_is_undef(x) then
    return "undefined"
  elseif x == _ljs_null then
    return "object"
  elseif type(x) == "table" then
    local mt = getmetatable(x)
    if mt and mt.__call then
      return "function"
    end
    return "object"
  else
    return type(x)
  end
end
