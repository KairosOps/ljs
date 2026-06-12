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

local function _ljs_strict_write(name, value)
  -- Throw ReferenceError at runtime for strict mode undeclared assignment.
  -- Per ECMA-262 §6.2.5.6 PutValue step 2: if IsUnresolvableReference and strict, throw.
  -- Only throws if the value is nil (truly unresolvable); if it's available through
  -- the scope chain (e.g., eval inheriting caller's scope), the assignment proceeds.
  if value == nil then
    error(
      setmetatable({ message = name .. " is not defined" }, { __index = ReferenceError.prototype }),
      0
    )
  end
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
