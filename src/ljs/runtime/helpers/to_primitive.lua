local function _ljs_require_object_coercible(v)
  if _ljs_is_nilish(v) then
    local desc = _ljs_is_undef(v) and "undefined" or "null"
    _ljs_type_error("Cannot destructure property of " .. desc)
  end
end

local function _ljs_to_primitive(obj)
  local function _callable(v)
    if type(v) == "function" then
      return true
    end
    if type(v) == "table" then
      local mt = getmetatable(v)
      return mt and mt.__call ~= nil
    end
    return false
  end
  local function _ljs_invoke(fn, this_val)
    if type(fn) == "table" then
      local raw = rawget(fn, "_ljs_raw")
      if raw then
        return raw(this_val)
      end
    end
    return fn(this_val)
  end
  local val_of = obj.valueOf
  if _callable(val_of) then
    local result = _ljs_invoke(val_of, obj)
    if type(result) ~= "table" then
      return result
    end
  end
  local to_str = obj.toString
  if _callable(to_str) then
    local result = _ljs_invoke(to_str, obj)
    if type(result) ~= "table" then
      return result
    end
  end
  _ljs_type_error("Cannot convert object to primitive value")
end

local function _ljs_str_to_num(s)
  local t = s:match("^%s*(.-)%s*$")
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
  return tonumber(t) or (0 / 0)
end
