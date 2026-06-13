local function _ljs_to_number(x)
  if x == _ljs_null then
    return 0
  end
  if _ljs_is_undef(x) then
    return 0 / 0
  end
  if _ljs_is_symbol(x) then
    _ljs_type_error("Cannot convert a Symbol value to a number")
  end
  local tx = type(x)
  if tx == "boolean" then
    return x and 1 or 0
  end
  if tx == "number" then
    return x
  end
  if tx == "string" then
    local t = x:match("^%s*(.-)%s*$")
    if t == "" then
      return 0
    end
    if t == "Infinity" or t == "+Infinity" then
      return math.huge
    end
    if t == "-Infinity" then
      return -math.huge
    end
    local s, p = t:match("^([+-]?)(0[bBoOxX])")
    if p then
      if s ~= "" then
        return 0 / 0
      end
      local lo = p:lower()
      local digits = t:sub(3)
      if digits == "" then
        return 0 / 0
      end
      if lo == "0x" then
        if not digits:match("^%x+$") then
          return 0 / 0
        end
        return tonumber(t)
      elseif lo == "0o" then
        if not digits:match("^[0-7]+$") then
          return 0 / 0
        end
        return tonumber(digits, 8)
      else
        if not digits:match("^[01]+$") then
          return 0 / 0
        end
        return tonumber(digits, 2)
      end
    end
    local n = tonumber(t)
    if n then
      if n == 0 and t:match("^%-") then
        return -1 / math.huge
      end
      return n
    end
    return 0 / 0
  end
  if tx == "table" then
    return _ljs_to_number(_ljs_to_primitive(x))
  end
  return 0 / 0
end

-- ECMA-262 §7.1.7 ToInt32 / §7.1.8 ToUint32.
-- Both go through ToIntegerOrInfinity (§7.1.5): NaN/+0/-0/+Inf/-Inf -> 0,
-- otherwise truncate toward zero (NOT math.floor). Then ToFixedSizeInteger
-- (§7.1.6): mod 2^32; +/-Inf -> 0; signed variant subtracts 2^32 if the
-- high bit is set.
local function _ljs_to_int32(x)
  x = _ljs_to_number(x)
  if x ~= x or x == 0 or x == math.huge or x == -math.huge then
    return 0
  end
  x = (x >= 0 and math.floor(x) or math.ceil(x)) % 0x100000000
  if x >= 0x80000000 then
    x = x - 0x100000000
  end
  return x
end

local function _ljs_to_uint32(x)
  x = _ljs_to_number(x)
  if x ~= x or x == 0 or x == math.huge or x == -math.huge then
    return 0
  end
  x = (x >= 0 and math.floor(x) or math.ceil(x)) % 0x100000000
  return x
end

local function _ljs_to_float(x)
  if math.type(x) == "integer" then
    return x * 1.0
  end
  return x
end

local function _ljs_to_boolean(x)
  if _ljs_is_nilish(x) then
    return false
  end
  if type(x) == "boolean" then
    return x
  end
  if type(x) == "number" then
    return x ~= 0 and x == x
  end
  if type(x) == "string" then
    return #x > 0
  end
  return true
end

local function _ljs_to_object(obj)
  if obj == nil or obj == _ljs_null or obj == _ljs_undefined then
    _ljs_type_error("Cannot convert undefined or null to object")
  end
  local t = type(obj)
  if t == "number" then
    return setmetatable({ _ljs_number_data = obj }, { __index = _ljs_number_prototype })
  end
  if t == "string" then
    return setmetatable(
      { _ljs_string_data = obj },
      { __index = _ljs_string_box_index or _ljs_string_prototype }
    )
  end
  if t == "boolean" then
    return setmetatable({ _ljs_boolean_data = obj }, { __index = _ljs_boolean_prototype })
  end
  if _ljs_is_symbol(obj) then
    local box = { _ljs_symbol_data = obj }
    local desc = rawget(obj, "_ljs_symbol_desc")
    if desc ~= nil then
      box.description = desc
    end
    return setmetatable(box, { __index = _ljs_symbol_prototype })
  end
  return obj
end

local function _ljs_iter_string(obj)
  if type(obj) ~= "string" then
    return _ljs_to_object(obj)
  end
  local cps = {}
  local i = 1
  while i <= #obj do
    local b = obj:byte(i)
    local len = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
    cps[#cps + 1] = obj:sub(i, i + len - 1)
    i = i + len
  end
  cps.length = #cps
  return cps
end

local function _ljs_tostring(x)
  if x == _ljs_null then
    return "null"
  elseif _ljs_is_undef(x) then
    return "undefined"
  elseif type(x) == "number" then
    return _ljs_number_to_string(x)
  elseif _ljs_is_symbol(x) then
    _ljs_type_error("Cannot convert a Symbol value to a string")
  elseif type(x) == "table" then
    return _ljs_tostring(_ljs_to_primitive(x, "string"))
  else
    return tostring(x)
  end
end

local function _ljs_to_length(x)
  if x == nil or _ljs_is_undef(x) then
    return 0
  end
  local n = _ljs_to_number(x)
  if n ~= n then
    return 0
  end
  if n == math.huge then
    return math.huge
  end
  if n == -math.huge then
    return 0
  end
  n = math.floor(n)
  if n < 0 then
    return 0
  end
  return n
end
