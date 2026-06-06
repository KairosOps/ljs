local function _ljs_neg(x)
  x = _ljs_to_number(x)
  if x == 0 then
    if 1 / x == math.huge then
      return -0.0
    end
    return 0.0
  end
  return -x
end

local function _ljs_add(a, b)
  if _ljs_is_symbol(a) or _ljs_is_symbol(b) then
    _ljs_type_error("Cannot convert a Symbol value to a number")
  end
  if type(a) == "table" and a ~= _ljs_null and not _ljs_is_undef(a) then
    a = _ljs_to_primitive(a)
  end
  if type(b) == "table" and b ~= _ljs_null and not _ljs_is_undef(b) then
    b = _ljs_to_primitive(b)
  end
  if type(a) == "string" or type(b) == "string" then
    return _ljs_tostring(a) .. _ljs_tostring(b)
  end
  return _ljs_to_float(_ljs_to_number(a)) + _ljs_to_float(_ljs_to_number(b))
end

local function _ljs_sub(a, b)
  return _ljs_to_float(_ljs_to_number(a)) - _ljs_to_float(_ljs_to_number(b))
end

local function _ljs_mul(a, b)
  return _ljs_to_float(_ljs_to_number(a)) * _ljs_to_float(_ljs_to_number(b))
end

local function _ljs_div(a, b)
  return _ljs_to_number(a) / _ljs_to_number(b)
end

local function _ljs_pow(a, b)
  a = _ljs_to_number(a)
  b = _ljs_to_number(b)
  if b ~= b then
    return 0 / 0
  end
  if (a == 1 or a == -1) and (b == math.huge or b == -math.huge) then
    return 0 / 0
  end
  return a ^ b
end
