local function _ljs_bind_this(thisArg)
  if thisArg == nil or thisArg == _ljs_null or thisArg == _ljs_undefined then
    return _ljs_global
  end
  local t = type(thisArg)
  if t == "number" or t == "string" or t == "boolean" then
    return _ljs_to_object(thisArg)
  end
  return thisArg
end

local function _ljs_call(fn, ...)
  if not _ljs_is_function(fn) then
    _ljs_type_error(_ljs_value_repr(fn) .. " is not a function")
  end
  if type(fn) == "table" then
    local raw = rawget(fn, "_ljs_raw")
    if raw then
      return raw(nil, ...)
    end
  end
  return fn(nil, ...)
end

local function _ljs_call_member(obj, key, ...)
  if _ljs_is_nilish(obj) then
    local desc = _ljs_is_undef(obj) and "undefined" or "null"
    _ljs_type_error("Cannot read properties of " .. desc .. " (reading '" .. tostring(key) .. "')")
  end
  local boxed = _ljs_to_object(obj)
  local method = boxed[key]
  if not _ljs_is_function(method) then
    _ljs_type_error(_ljs_value_repr(method) .. " is not a function")
  end
  if type(method) == "table" then
    local raw = rawget(method, "_ljs_raw")
    if raw then
      return raw(boxed, ...)
    end
  end
  return method(boxed, ...)
end

local function _ljs_call_this(fn, this_val, ...)
  if not _ljs_is_function(fn) then
    _ljs_type_error(_ljs_value_repr(fn) .. " is not a function")
  end
  if type(fn) == "table" then
    local raw = rawget(fn, "_ljs_raw")
    if raw then
      raw(this_val, ...)
      return this_val
    end
  end
  fn(this_val, ...)
  return this_val
end
