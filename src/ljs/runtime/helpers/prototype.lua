local function _ljs_get_proto(obj)
  if type(obj) ~= "table" then
    return _ljs_undefined
  end
  local mt = getmetatable(obj)
  if mt == nil then
    return _ljs_null
  end
  local proto = mt.__index
  if proto == _ljs_string_box_index then
    return _ljs_string_prototype
  end
  if type(proto) ~= "table" then
    proto = mt.__ljs_proto
  end
  if type(proto) ~= "table" then
    return _ljs_null
  end
  return proto
end

local function _ljs_set_proto(obj, value)
  if type(obj) ~= "table" then
    return value
  end
  local mt = getmetatable(obj)
  if mt == nil then
    return value
  end
  rawset(mt, "__ljs_proto", nil)
  if value == _ljs_null then
    rawset(mt, "__index", function(t, k)
      return _ljs_undefined
    end)
  elseif type(value) == "table" and not _ljs_is_undef(value) then
    rawset(mt, "__index", value)
  end
  return value
end

local function _ljs_object(t)
  return setmetatable(t, { __index = _ljs_object_prototype })
end

local function _ljs_object_ordered(keys, t)
  local obj = setmetatable(t, { __index = _ljs_object_prototype })
  rawset(obj, "_ljs_keys", keys)
  return obj
end

local function _ljs_object_create(_ljs_this, proto)
  if proto == nil or proto == _ljs_null then
    return setmetatable({}, {
      __index = function(t, k)
        return _ljs_undefined
      end,
    })
  end
  return setmetatable({}, { __index = proto })
end
