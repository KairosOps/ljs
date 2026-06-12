local function _ljs_eq(a, b)
  local a_is_null = (a == _ljs_null)
  local b_is_null = (b == _ljs_null)
  local a_is_undef = _ljs_is_undef(a)
  local b_is_undef = _ljs_is_undef(b)
  local ta = a_is_null and "null" or a_is_undef and "undefined" or _ljs_is_symbol(a) and "symbol" or type(a)
  local tb = b_is_null and "null" or b_is_undef and "undefined" or _ljs_is_symbol(b) and "symbol" or type(b)
  if ta == tb then
    if ta == "number" then
      if a ~= a or b ~= b then
        return false
      end
      return a == b
    end
    if ta == "undefined" then
      return true
    end
    return a == b
  end
  if (ta == "null" and tb == "undefined") or (ta == "undefined" and tb == "null") then
    return true
  end
  if ta == "number" and tb == "string" then
    return _ljs_eq(a, _ljs_str_to_num(b))
  end
  if ta == "string" and tb == "number" then
    return _ljs_eq(_ljs_str_to_num(a), b)
  end
  if ta == "boolean" then
    return _ljs_eq(a and 1 or 0, b)
  end
  if tb == "boolean" then
    return _ljs_eq(a, b and 1 or 0)
  end
  if (ta == "string" or ta == "number") and tb == "table" then
    return _ljs_eq(a, _ljs_to_primitive(b))
  end
  if ta == "table" and (tb == "string" or tb == "number") then
    return _ljs_eq(_ljs_to_primitive(a), b)
  end
  return false
end

local function _ljs_strict_eq(a, b)
  if a == b then
    return true
  end
  return (a == nil and b == _ljs_undefined) or (a == _ljs_undefined and b == nil)
end

local function _ljs_lt(a, b)
  if type(a) == "string" and type(b) == "string" then
    return a < b
  end
  return _ljs_to_number(a) < _ljs_to_number(b)
end

local function _ljs_gt(a, b)
  if type(a) == "string" and type(b) == "string" then
    return a > b
  end
  return _ljs_to_number(a) > _ljs_to_number(b)
end

local function _ljs_le(a, b)
  if type(a) == "string" and type(b) == "string" then
    return a <= b
  end
  return _ljs_to_number(a) <= _ljs_to_number(b)
end

local function _ljs_ge(a, b)
  if type(a) == "string" and type(b) == "string" then
    return a >= b
  end
  return _ljs_to_number(a) >= _ljs_to_number(b)
end
