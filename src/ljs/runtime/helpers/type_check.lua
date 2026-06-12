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

local function _ljs_strict_write(name)
  -- Throw ReferenceError at runtime for strict mode undeclared assignment.
  -- Matches _ljs_ref error format so callers get a consistent ReferenceError object.
  error(
    setmetatable({ message = name .. " is not defined" }, { __index = ReferenceError.prototype }),
    0
  )
end

function _ljs_is_symbol(x)
  if type(x) ~= "table" then
    return false
  end
  return rawget(x, "_ljs_symbol_id") ~= nil
end

local function _ljs_typeof(x)
  if _ljs_is_undef(x) then
    return "undefined"
  elseif x == _ljs_null then
    return "object"
  elseif _ljs_is_symbol(x) then
    return "symbol"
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
