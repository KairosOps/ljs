local function _ljs_this_boolean_value(_ljs_this)
  if type(_ljs_this) == "boolean" then
    return _ljs_this
  end
  if type(_ljs_this) == "table" then
    local val = rawget(_ljs_this, "_ljs_boolean_data")
    if val ~= nil then
      return val
    end
  end
  _ljs_type_error("this is not a Boolean")
end

_ljs_boolean_prototype.toString = _ljs_fn(function(_ljs_this)
  local b = _ljs_this_boolean_value(_ljs_this)
  if b then
    return "true"
  end
  return "false"
end)
_ljs_boolean_prototype.valueOf = _ljs_fn(function(_ljs_this)
  return _ljs_this_boolean_value(_ljs_this)
end)

setmetatable(_ljs_boolean_prototype, { __index = _ljs_object_prototype })

local Boolean = _ljs_fn(function(_ljs_this, value)
  value = _ljs_to_boolean(value)
  if _ljs_this == nil then
    return value
  end
  _ljs_this._ljs_boolean_data = value
  return _ljs_this
end)
Boolean.prototype = _ljs_boolean_prototype
_ljs_boolean_prototype.constructor = Boolean
