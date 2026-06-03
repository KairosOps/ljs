local function _ljs_instanceof(value, ctor)
  if type(ctor) ~= "table" or ctor == _ljs_null or _ljs_is_undef(ctor) then
    _ljs_type_error("Right-hand side of instanceof is not an object")
  end
  if not _ljs_is_function(ctor) then
    _ljs_type_error("Right-hand side of instanceof is not callable")
  end
  if type(value) ~= "table" then
    return false
  end
  local target = ctor.prototype
  if target == nil then
    return false
  end
  local proto = getmetatable(value)
  if proto then
    proto = proto.__index
    if type(proto) ~= "table" then
      proto = getmetatable(value).__ljs_proto
    end
  end
  while proto ~= nil do
    if proto == target then
      return true
    end
    local mt = getmetatable(proto)
    if mt then
      proto = mt.__index
      if type(proto) ~= "table" then
        proto = mt.__ljs_proto
      end
    else
      proto = nil
    end
  end
  return false
end
