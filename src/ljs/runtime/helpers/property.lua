local function _ljs_index(k)
  if type(k) == "string" then
    local n = tonumber(k)
    if n and math.floor(n) == n and n >= 0 and tostring(n) == k then
      return n + 1
    end
    return k
  end
  if type(k) == "number" then
    if math.floor(k) == k and k >= 0 then
      return k + 1
    end
    return _ljs_tostring(k)
  end
  if type(k) == "table" and not _ljs_is_symbol(k) then
    -- ECMA-262 §7.1.20 ToPropertyKey: ToPrimitive(key, "string") then ToString
    return _ljs_index(_ljs_tostring(_ljs_to_primitive(k, "string")))
  end
  return k
end

local function _ljs_has_property(obj, key)
  if type(obj) ~= "table" or obj == _ljs_null or _ljs_is_undef(obj) then
    _ljs_type_error(
      "Cannot use 'in' operator to search for " .. tostring(key) .. " in " .. _ljs_value_repr(obj)
    )
  end
  local current = obj
  while current ~= nil do
    if rawget(current, key) ~= nil then
      return true
    end
    local mt = getmetatable(current)
    if mt == nil then
      break
    end
    local idx = mt.__index
    if type(idx) == "table" then
      current = idx
    else
      if type(idx) == "function" then
        local val = idx(current, key)
        if val ~= nil and val ~= _ljs_undefined then
          return true
        end
      end
      local proto = mt.__ljs_proto
      if type(proto) ~= "table" then
        break
      end
      current = proto
    end
  end
  return false
end
