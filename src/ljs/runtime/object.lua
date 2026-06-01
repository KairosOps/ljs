-- Object.prototype methods + Object constructor. Populates the root
-- _ljs_object_prototype declared in proto.lua, then creates the Object
-- constructor (via _ljs_ctor) and wires up Object.create.
--
-- hasOwnProperty uses rawget to check own properties only (no prototype chain walk).
_ljs_object_prototype.hasOwnProperty = _ljs_fn(function(_ljs_this, key)
  return rawget(_ljs_this, _ljs_index(key)) ~= nil
end)
_ljs_object_prototype.valueOf = _ljs_fn(function(_ljs_this)
  return _ljs_this
end)
_ljs_object_prototype.toLocaleString = _ljs_fn(function(_ljs_this)
  return _ljs_call_member(_ljs_this, "toString")
end)

local _ljs_internal_keys = { _ljs_raw = true, _ljs_data = true }

local _ljs_prop_descs = setmetatable({}, { __mode = "k" })

local function _ljs_get_desc(obj, lua_key)
  local descs = _ljs_prop_descs[obj]
  if not descs then
    return nil
  end
  return descs[lua_key]
end

local function _ljs_set_desc(obj, lua_key, desc)
  local descs = _ljs_prop_descs[obj]
  if not descs then
    descs = {}
    _ljs_prop_descs[obj] = descs
  end
  descs[lua_key] = desc
end

local function _ljs_install_descriptor_hooks(obj)
  local mt = getmetatable(obj)
  if not mt then
    mt = { __index = _ljs_object_prototype }
    setmetatable(obj, mt)
  end
  if mt._ljs_desc_hooks then
    return
  end
  mt._ljs_desc_hooks = true
  local orig_index = mt.__index
  local orig_newindex = mt.__newindex
  mt.__index = function(t, k)
    local d = _ljs_get_desc(t, k)
    if d then
      if d.get then
        local raw = rawget(d.get, "_ljs_raw")
        if raw then
          return raw(t)
        end
        return d.get(t)
      end
      if d.has_value then
        return d.value
      end
    end
    if type(orig_index) == "function" then
      return orig_index(t, k)
    elseif type(orig_index) == "table" then
      return orig_index[k]
    end
    return nil
  end
  mt.__newindex = function(t, k, v)
    local d = _ljs_get_desc(t, k)
    if d then
      if d.set then
        local raw = rawget(d.set, "_ljs_raw")
        if raw then
          raw(t, v)
          return
        end
        d.set(t, v)
        return
      end
      if d.has_value and not d.writable then
        return
      end
    end
    if orig_newindex then
      orig_newindex(t, k, v)
    else
      rawset(t, k, v)
    end
  end
end

local function _ljs_own_keys(obj)
  local keys = {}
  if _ljs_instanceof(obj, Array) then
    local len = obj.length or 0
    for i = 1, len do
      if rawget(obj, i) ~= nil then
        keys[#keys + 1] = tostring(i - 1)
      end
    end
  else
    local num_keys = {}
    local str_keys = {}
    for k in pairs(obj) do
      if type(k) == "number" and k >= 1 then
        num_keys[#num_keys + 1] = k
      elseif type(k) == "string" and not _ljs_internal_keys[k] then
        str_keys[#str_keys + 1] = k
      end
    end
    table.sort(num_keys)
    for i = 1, #num_keys do
      local k = num_keys[i]
      if math.floor(k) == k then
        keys[#keys + 1] = tostring(k - 1)
      else
        keys[#keys + 1] = tostring(k)
      end
    end
    for i = 1, #str_keys do
      keys[#keys + 1] = str_keys[i]
    end
  end
  return keys
end

local function _ljs_own_entries(obj)
  local entries = {}
  if _ljs_instanceof(obj, Array) then
    local len = obj.length or 0
    for i = 1, len do
      if rawget(obj, i) ~= nil then
        entries[#entries + 1] = { tostring(i - 1), rawget(obj, i) }
      end
    end
  else
    local num_entries = {}
    local str_entries = {}
    for k in pairs(obj) do
      if type(k) == "number" and k >= 1 then
        num_entries[#num_entries + 1] = { k, rawget(obj, k) }
      elseif type(k) == "string" and not _ljs_internal_keys[k] then
        str_entries[#str_entries + 1] = { k, rawget(obj, k) }
      end
    end
    table.sort(num_entries, function(a, b)
      return a[1] < b[1]
    end)
    for i = 1, #num_entries do
      local k = num_entries[i][1]
      local js_key
      if math.floor(k) == k then
        js_key = tostring(k - 1)
      else
        js_key = tostring(k)
      end
      entries[#entries + 1] = { js_key, num_entries[i][2] }
    end
    for i = 1, #str_entries do
      entries[#entries + 1] = str_entries[i]
    end
  end
  return entries
end

local Object = _ljs_ctor(function(_ljs_this, value)
  if not _ljs_is_nilish(value) then
    return _ljs_to_object(value)
  end
  if _ljs_this ~= nil then
    return _ljs_this
  end
  return setmetatable({}, { __index = _ljs_object_prototype })
end)
Object.prototype = _ljs_object_prototype
Object.prototype.constructor = Object
Object.create = _ljs_fn(_ljs_object_create)

Object.keys = _ljs_fn(function(_ljs_this, obj)
  if _ljs_is_nilish(obj) then
    _ljs_type_error("Cannot convert " .. _ljs_value_repr(obj) .. " to object")
  end
  local o = _ljs_to_object(obj)
  local keyList = _ljs_own_keys(o)
  local result = _ljs_new(Array)
  for i, k in ipairs(keyList) do
    rawset(result, i, k)
  end
  rawset(result, "length", #keyList)
  return result
end)

Object.values = _ljs_fn(function(_ljs_this, obj)
  if _ljs_is_nilish(obj) then
    _ljs_type_error("Cannot convert " .. _ljs_value_repr(obj) .. " to object")
  end
  local o = _ljs_to_object(obj)
  local entries = _ljs_own_entries(o)
  local result = _ljs_new(Array)
  for i, e in ipairs(entries) do
    rawset(result, i, e[2])
  end
  rawset(result, "length", #entries)
  return result
end)

Object.entries = _ljs_fn(function(_ljs_this, obj)
  if _ljs_is_nilish(obj) then
    _ljs_type_error("Cannot convert " .. _ljs_value_repr(obj) .. " to object")
  end
  local o = _ljs_to_object(obj)
  local entries = _ljs_own_entries(o)
  local result = _ljs_new(Array)
  for i, e in ipairs(entries) do
    local pair = _ljs_new(Array)
    rawset(pair, 1, e[1])
    rawset(pair, 2, e[2])
    rawset(pair, "length", 2)
    rawset(result, i, pair)
  end
  rawset(result, "length", #entries)
  return result
end)

Object.assign = _ljs_fn(function(_ljs_this, target, ...)
  if _ljs_is_nilish(target) then
    _ljs_type_error("Cannot convert " .. _ljs_value_repr(target) .. " to object")
  end
  local to = _ljs_to_object(target)
  local n = select("#", ...)
  if n == 0 then
    return to
  end
  for i = 1, n do
    local source = select(i, ...)
    if not _ljs_is_nilish(source) then
      local from = _ljs_to_object(source)
      local entries = _ljs_own_entries(from)
      for _, e in ipairs(entries) do
        rawset(to, e[1], e[2])
      end
    end
  end
  return to
end)

Object.is = _ljs_fn(function(_ljs_this, x, y)
  if type(x) == "number" and type(y) == "number" then
    if x ~= x and y ~= y then
      return true
    end
    if x == 0 and y == 0 then
      return (1 / x == 1 / y)
    end
    return x == y
  end
  if x == y then
    return true
  end
  return (x == nil and y == _ljs_undefined) or (x == _ljs_undefined and y == nil)
end)

Object.getOwnPropertyNames = _ljs_fn(function(_ljs_this, obj)
  if _ljs_is_nilish(obj) then
    _ljs_type_error("Cannot convert " .. _ljs_value_repr(obj) .. " to object")
  end
  local o = _ljs_to_object(obj)
  local keyList = _ljs_own_keys(o)
  local result = _ljs_new(Array)
  for i, k in ipairs(keyList) do
    rawset(result, i, k)
  end
  rawset(result, "length", #keyList)
  return result
end)

Object.freeze = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" then
    return obj
  end
  if obj == _ljs_null then
    return obj
  end
  local mt = getmetatable(obj)
  local new_mt = {}
  if mt then
    for k, v in pairs(mt) do
      new_mt[k] = v
    end
  end
  new_mt.__newindex = function(_, k, v)
    _ljs_type_error("Cannot assign to property '" .. tostring(k) .. "' of frozen object")
  end
  new_mt._ljs_integrity = "frozen"
  setmetatable(obj, new_mt)
  return obj
end)

Object.isFrozen = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" then
    return true
  end
  local mt = getmetatable(obj)
  return mt and mt._ljs_integrity == "frozen" or false
end)

Object.seal = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" then
    return obj
  end
  if obj == _ljs_null then
    return obj
  end
  local mt = getmetatable(obj)
  local new_mt = {}
  if mt then
    for k, v in pairs(mt) do
      new_mt[k] = v
    end
  end
  new_mt.__newindex = function(_, k, v)
    _ljs_type_error("Cannot add property '" .. tostring(k) .. "' to sealed object")
  end
  new_mt._ljs_integrity = "sealed"
  setmetatable(obj, new_mt)
  return obj
end)

Object.isSealed = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" then
    return true
  end
  local mt = getmetatable(obj)
  return mt and (mt._ljs_integrity == "sealed" or mt._ljs_integrity == "frozen") or false
end)

Object.getPrototypeOf = _ljs_fn(function(_ljs_this, obj)
  if _ljs_is_nilish(obj) then
    _ljs_type_error("Cannot convert " .. _ljs_value_repr(obj) .. " to object")
  end
  local o = _ljs_to_object(obj)
  local mt = getmetatable(o)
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
end)

Object.setPrototypeOf = _ljs_fn(function(_ljs_this, obj, proto)
  if _ljs_is_nilish(obj) then
    _ljs_type_error("Object.setPrototypeOf called on null or undefined")
  end
  if proto ~= _ljs_null and (type(proto) ~= "table" or proto == _ljs_undefined) then
    _ljs_type_error(
      "Object.prototype.setPrototypeOf called on "
        .. _ljs_value_repr(proto)
        .. ", expected Object or null"
    )
  end
  if type(obj) ~= "table" then
    return obj
  end
  local mt = getmetatable(obj)
  local current = _ljs_null
  if mt then
    current = mt.__index
    if type(current) ~= "table" then
      current = mt.__ljs_proto
    end
    if type(current) ~= "table" then
      current = _ljs_null
    end
  end
  if current == proto then
    return obj
  end
  if mt and type(mt.__newindex) == "function" then
    _ljs_type_error("Cannot set prototype of non-extensible object")
  end
  if type(proto) == "table" then
    local cursor = proto
    while cursor ~= nil and cursor ~= _ljs_null do
      if cursor == obj then
        _ljs_type_error("Cyclic prototype chain detected")
      end
      local cmt = getmetatable(cursor)
      if not cmt then
        break
      end
      local next_proto = cmt.__index
      if type(next_proto) ~= "table" then
        next_proto = cmt.__ljs_proto
      end
      if type(next_proto) ~= "table" then
        break
      end
      cursor = next_proto
    end
  end
  if mt then
    rawset(mt, "__ljs_proto", nil)
    if proto == _ljs_null then
      rawset(mt, "__index", function(t, k)
        return _ljs_undefined
      end)
    else
      rawset(mt, "__index", proto)
    end
  else
    if proto == _ljs_null then
      setmetatable(obj, {
        __index = function(t, k)
          return _ljs_undefined
        end,
      })
    else
      setmetatable(obj, { __index = proto })
    end
  end
  return obj
end)

Object.defineProperty = _ljs_fn(function(_ljs_this, obj, prop, descriptor)
  if type(obj) ~= "table" or obj == _ljs_null or obj == _ljs_undefined then
    _ljs_type_error("Object.defineProperty called on non-object")
  end
  local lua_key = _ljs_index(prop)
  local is_accessor = rawget(descriptor, "get") ~= nil or rawget(descriptor, "set") ~= nil
  local desc = {}
  if is_accessor then
    local getter = rawget(descriptor, "get")
    if getter ~= nil and getter ~= _ljs_undefined then
      if not _ljs_is_function(getter) then
        _ljs_type_error("getter must be a function")
      end
      desc.get = getter
    end
    local setter = rawget(descriptor, "set")
    if setter ~= nil and setter ~= _ljs_undefined then
      if not _ljs_is_function(setter) then
        _ljs_type_error("setter must be a function")
      end
      desc.set = setter
    end
    desc.enumerable = rawget(descriptor, "enumerable")
    desc.configurable = rawget(descriptor, "configurable")
    rawset(obj, lua_key, nil)
  else
    local val = rawget(descriptor, "value")
    if val ~= nil then
      desc.value = val
      desc.has_value = true
    else
      desc.has_value = true
      desc.value = rawget(obj, lua_key)
    end
    desc.writable = rawget(descriptor, "writable")
    if desc.writable == nil then
      desc.writable = false
    end
    desc.enumerable = rawget(descriptor, "enumerable")
    desc.configurable = rawget(descriptor, "configurable")
    if not desc.writable then
      rawset(obj, lua_key, nil)
    else
      rawset(obj, lua_key, desc.value)
    end
  end
  if desc.enumerable == nil then
    desc.enumerable = false
  end
  if desc.configurable == nil then
    desc.configurable = false
  end
  _ljs_set_desc(obj, lua_key, desc)
  _ljs_install_descriptor_hooks(obj)
  return obj
end)

Object.getOwnPropertyDescriptor = _ljs_fn(function(_ljs_this, obj, prop)
  if _ljs_is_nilish(obj) then
    _ljs_type_error("Cannot convert " .. _ljs_value_repr(obj) .. " to object")
  end
  local o = _ljs_to_object(obj)
  local lua_key = _ljs_index(prop)
  local d = _ljs_get_desc(o, lua_key)
  if not d then
    if rawget(o, lua_key) ~= nil then
      local result = _ljs_object({})
      rawset(result, "value", rawget(o, lua_key))
      rawset(result, "writable", true)
      rawset(result, "enumerable", true)
      rawset(result, "configurable", true)
      return result
    end
    return _ljs_undefined
  end
  local result = _ljs_object({})
  if d.get or d.set then
    rawset(result, "get", d.get or _ljs_undefined)
    rawset(result, "set", d.set or _ljs_undefined)
    rawset(result, "enumerable", d.enumerable)
    rawset(result, "configurable", d.configurable)
  else
    rawset(result, "value", d.value)
    rawset(result, "writable", d.writable)
    rawset(result, "enumerable", d.enumerable)
    rawset(result, "configurable", d.configurable)
  end
  return result
end)
