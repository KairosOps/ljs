-- Object.prototype methods + Object constructor. Populates the root
-- _ljs_object_prototype declared in proto.lua, then creates the Object
-- constructor (via _ljs_ctor) and wires up Object.create.

local _ljs_internal_keys = {
  _ljs_raw = true,
  _ljs_data = true,
  _ljs_number_data = true,
  _ljs_string_data = true,
  _ljs_boolean_data = true,
  _ljs_date_data = true,
  _ljs_param_map = true,
}

_ljs_prop_descs = setmetatable({}, { __mode = "k" })

local function _ljs_get_desc(obj, lua_key)
  local descs = _ljs_prop_descs[obj]
  if not descs then
    return nil
  end
  return descs[lua_key]
end

function _ljs_set_desc(obj, lua_key, desc)
  local descs = _ljs_prop_descs[obj]
  if not descs then
    descs = {}
    _ljs_prop_descs[obj] = descs
  end
  descs[lua_key] = desc
end

local function _ljs_remove_desc(obj, lua_key)
  local descs = _ljs_prop_descs[obj]
  if descs then
    descs[lua_key] = nil
  end
end

local function _ljs_set_property(t, k, v)
  local d = _ljs_get_desc(t, k)
  if d then
    if d.set then
      if type(d.set) == "table" then
        local raw = rawget(d.set, "_ljs_raw")
        if raw then
          raw(t, v)
          return true
        end
      end
      d.set(t, v)
      return true
    end
    if d.get then
      -- Accessor without setter
      return false
    end
    -- Data descriptor
    if not d.writable then
      return false
    end
    local pm = rawget(t, "_ljs_param_map")
    if pm and pm[k] then
      pm[k].set(v)
    end
    d.value = v
    return true
  end
  return nil
end

function _ljs_put_strict(t, k, v)
  local result = _ljs_set_property(t, k, v)
  if result == true then
    return
  end
  if result == false then
    local d = _ljs_get_desc(t, k)
    if d and d.get then
      error(
        _ljs_type_error(
          "Cannot set property '"
            .. tostring(k)
            .. "' of object '#<Object>' which has only a getter"
        )
      )
    else
      error(
        _ljs_type_error(
          "Cannot assign to read only property '" .. tostring(k) .. "' of object '#<Object>'"
        )
      )
    end
  end
  -- No descriptor — check non-extensible
  local mt2 = getmetatable(t)
  if mt2 and rawget(mt2, "_ljs_nonextensible") then
    if rawget(t, k) == nil then
      error(_ljs_type_error("Cannot add property '" .. tostring(k) .. "' to non-extensible object"))
    end
    rawset(t, k, v)
    return
  end
  rawset(t, k, v)
end

_ljs_object_prototype.hasOwnProperty = _ljs_fn(function(_ljs_this, key)
  local lua_key = _ljs_index(key)
  _ljs_this = _ljs_to_object(_ljs_this)
  local sdata = rawget(_ljs_this, "_ljs_string_data")
  if sdata ~= nil then
    if lua_key == "length" then
      return true
    end
    if type(lua_key) == "number" and lua_key >= 1 and lua_key == math.floor(lua_key) then
      return lua_key <= utf8.len(sdata)
    end
  end
  if rawget(_ljs_this, lua_key) ~= nil then
    return true
  end
  return _ljs_get_desc(_ljs_this, lua_key) ~= nil
end)
_ljs_object_prototype.isPrototypeOf = _ljs_fn(function(_ljs_this, obj)
  if _ljs_is_nilish(obj) then
    return false
  end
  _ljs_this = _ljs_to_object(_ljs_this)
  local mt = getmetatable(obj)
  local proto
  if mt then
    proto = mt.__index
    if type(proto) ~= "table" then
      proto = mt.__ljs_proto
    end
  end
  while proto ~= nil do
    if proto == _ljs_this then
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
end)
_ljs_object_prototype.valueOf = _ljs_fn(function(_ljs_this)
  return _ljs_to_object(_ljs_this)
end)
_ljs_object_prototype.toLocaleString = _ljs_fn(function(_ljs_this)
  return _ljs_call_member(_ljs_this, "toString")
end)
function _ljs_install_descriptor_hooks(obj)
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
  if type(orig_index) == "table" then
    mt.__ljs_proto = orig_index
  end
  mt.__index = function(t, k)
    local pm = rawget(t, "_ljs_param_map")
    if pm then
      local mapping = pm[k]
      if mapping then
        return mapping.get()
      end
    end
    local d = _ljs_get_desc(t, k)
    if d then
      if d.get then
        if type(d.get) == "table" then
          local raw = rawget(d.get, "_ljs_raw")
          if raw then
            return raw(t)
          end
        end
        return d.get(t)
      end
      return d.value
    end
    if type(orig_index) == "function" then
      return orig_index(t, k)
    elseif type(orig_index) == "table" then
      return orig_index[k]
    end
    return nil
  end
  mt.__newindex = function(t, k, v)
    local result = _ljs_set_property(t, k, v)
    if result ~= nil then
      return -- true: succeeded, false: silently ignore (non-strict)
    end
    -- No descriptor — fallthrough
    local mt2 = getmetatable(t)
    if mt2 and rawget(mt2, "_ljs_nonextensible") then
      if rawget(t, k) == nil then
        error(
          _ljs_type_error("Cannot add property '" .. tostring(k) .. "' to non-extensible object")
        )
      end
      rawset(t, k, v)
      return
    end
    if orig_newindex then
      orig_newindex(t, k, v)
    else
      rawset(t, k, v)
    end
  end
end

function _ljs_map_param(args, lua_idx, getter, setter)
  local n = _ljs_get_desc(args, "length")
  if n then
    n = n.value
  end
  if type(n) ~= "number" or lua_idx > n then
    return
  end
  local pm = rawget(args, "_ljs_param_map")
  if not pm then
    pm = {}
    rawset(args, "_ljs_param_map", pm)
  end
  pm[lua_idx] = { get = getter, set = setter }
  rawset(args, lua_idx, nil)
  local desc = {
    value = getter(),
    writable = true,
    enumerable = true,
    configurable = true,
  }
  _ljs_set_desc(args, lua_idx, desc)
  _ljs_install_descriptor_hooks(args)
end

function _ljs_delete(obj, lua_key)
  if _ljs_is_nilish(obj) then
    error(_ljs_type_error("Cannot convert undefined or null to object"), 0)
  end
  if lua_key == "length" then
    if _ljs_instanceof(obj, Array) then
      return false
    end
    if rawget(obj, "_ljs_string_data") ~= nil then
      return false
    end
  end
  local d = _ljs_get_desc(obj, lua_key)
  if d then
    if not d.configurable then
      return false
    end
    _ljs_remove_desc(obj, lua_key)
  end
  local pm = rawget(obj, "_ljs_param_map")
  if pm then
    pm[lua_key] = nil
  end
  rawset(obj, lua_key, nil)
  return true
end

function _ljs_delete_strict(obj, lua_key)
  local result = _ljs_delete(obj, lua_key)
  if not result then
    error(
      _ljs_type_error("Cannot delete property '" .. tostring(lua_key) .. "' of " .. tostring(obj)),
      0
    )
  end
  return result
end

local function _ljs_own_keys(obj, enumerable_only)
  local keys = {}
  local seen = {}
  if _ljs_instanceof(obj, Array) then
    local len = obj.length or 0
    for i = 1, len do
      local d = _ljs_get_desc(obj, i)
      local has_raw = rawget(obj, i) ~= nil
      if (has_raw or d) and not seen[i] then
        seen[i] = true
        if not (d and enumerable_only and not d.enumerable) then
          keys[#keys + 1] = tostring(i - 1)
        end
      end
    end
    for k in pairs(obj) do
      if type(k) == "string" and k ~= "length" and not _ljs_internal_keys[k] and not seen[k] then
        seen[k] = true
        local d = _ljs_get_desc(obj, k)
        if not (d and enumerable_only and not d.enumerable) then
          keys[#keys + 1] = k
        end
      end
    end
    local descs = _ljs_prop_descs[obj]
    if descs then
      for k, d in pairs(descs) do
        if not seen[k] then
          if type(k) == "string" and k ~= "length" and not _ljs_internal_keys[k] then
            if not (enumerable_only and not d.enumerable) then
              keys[#keys + 1] = k
            end
          end
        end
      end
    end
  else
    local mt = getmetatable(obj)
    local ordered = mt and mt.__ljs_keys
    if ordered then
      -- Source-order enumeration (e.g. groups object on a RegExp match result,
      -- or an object literal whose keys preserve insertion order). Numeric-index
      -- keys still come first per spec §7.1.3 OrdinaryOwnPropertyKeys.
      local num_keys = {}
      local seen_num = {}
      for _, k in ipairs(ordered) do
        local lk = _ljs_index(k)
        if type(lk) == "number" and lk >= 1 then
          seen_num[lk] = true
          num_keys[#num_keys + 1] = lk
        end
      end
      for k in pairs(obj) do
        if not seen_num[k] and type(k) == "number" and k >= 1 then
          local d = _ljs_get_desc(obj, k)
          if not (d and enumerable_only and not d.enumerable) then
            seen_num[k] = true
            num_keys[#num_keys + 1] = k
          end
        end
      end
      local descs = _ljs_prop_descs[obj]
      if descs then
        for k, d in pairs(descs) do
          if not seen_num[k] and type(k) == "number" and k >= 1 then
            if not (enumerable_only and not d.enumerable) then
              seen_num[k] = true
              num_keys[#num_keys + 1] = k
            end
          end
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
      local seen_str = {}
      for _, k in ipairs(ordered) do
        local lk = _ljs_index(k)
        if type(lk) ~= "number" then
          if rawget(obj, lk) ~= nil then
            local d = _ljs_get_desc(obj, lk)
            if not (d and enumerable_only and not d.enumerable) then
              seen_str[k] = true
              keys[#keys + 1] = k
            end
          elseif descs and descs[lk] and not (enumerable_only and not descs[lk].enumerable) then
            -- Key was added via Object.defineProperty and isn't a raw field.
            seen_str[k] = true
            keys[#keys + 1] = k
          end
        end
      end
      -- Append any string keys added after object-literal creation that aren't
      -- in __ljs_keys (via direct assignment or Object.defineProperty), sorted
      -- for determinism (no source order is recoverable for these).
      local extra_str = {}
      for k in pairs(obj) do
        if not seen_str[k] and type(k) == "string" and not _ljs_internal_keys[k] then
          local d = _ljs_get_desc(obj, k)
          if not (d and enumerable_only and not d.enumerable) then
            extra_str[#extra_str + 1] = k
          end
        end
      end
      if descs then
        for k, d in pairs(descs) do
          if not seen_str[k] and type(k) == "string" and not _ljs_internal_keys[k] then
            if not (enumerable_only and not d.enumerable) then
              extra_str[#extra_str + 1] = k
            end
          end
        end
      end
      table.sort(extra_str)
      for i = 1, #extra_str do
        keys[#keys + 1] = extra_str[i]
      end
    else
      local num_keys = {}
      local str_keys = {}
      for k in pairs(obj) do
        if not seen[k] then
          seen[k] = true
          local d = _ljs_get_desc(obj, k)
          if not (d and enumerable_only and not d.enumerable) then
            if type(k) == "number" and k >= 1 then
              num_keys[#num_keys + 1] = k
            elseif type(k) == "string" and not _ljs_internal_keys[k] then
              str_keys[#str_keys + 1] = k
            end
          end
        end
      end
      local descs = _ljs_prop_descs[obj]
      if descs then
        for k, d in pairs(descs) do
          if not seen[k] then
            if not (enumerable_only and not d.enumerable) then
              if type(k) == "number" and k >= 1 then
                num_keys[#num_keys + 1] = k
              elseif type(k) == "string" and not _ljs_internal_keys[k] then
                str_keys[#str_keys + 1] = k
              end
            end
            seen[k] = true
          end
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
      table.sort(str_keys)
      for i = 1, #str_keys do
        keys[#keys + 1] = str_keys[i]
      end
    end
  end
  return keys
end

local function _ljs_own_entries(obj, enumerable_only)
  local function get_own_value(o, lua_key, d)
    if d then
      local pm = rawget(o, "_ljs_param_map")
      if pm and pm[lua_key] then
        return pm[lua_key].get()
      end
      if d.get then
        if type(d.get) == "table" then
          local raw = rawget(d.get, "_ljs_raw")
          if raw then
            return raw(o)
          end
        end
        return d.get(o)
      end
      return d.value
    end
    return rawget(o, lua_key)
  end

  local entries = {}
  local seen = {}
  if _ljs_instanceof(obj, Array) then
    local len = obj.length or 0
    for i = 1, len do
      local d = _ljs_get_desc(obj, i)
      local has_raw = rawget(obj, i) ~= nil
      if (has_raw or d) and not seen[i] then
        seen[i] = true
        if not (d and enumerable_only and not d.enumerable) then
          entries[#entries + 1] = { tostring(i - 1), get_own_value(obj, i, d) }
        end
      end
    end
    for k in pairs(obj) do
      if type(k) == "string" and k ~= "length" and not _ljs_internal_keys[k] and not seen[k] then
        seen[k] = true
        local d = _ljs_get_desc(obj, k)
        if not (d and enumerable_only and not d.enumerable) then
          entries[#entries + 1] = { k, get_own_value(obj, k, d) }
        end
      end
    end
    local descs = _ljs_prop_descs[obj]
    if descs then
      for k, d in pairs(descs) do
        if not seen[k] then
          if type(k) == "string" and k ~= "length" and not _ljs_internal_keys[k] then
            if not (enumerable_only and not d.enumerable) then
              entries[#entries + 1] = { k, get_own_value(obj, k, d) }
            end
          end
        end
      end
    end
  else
    local num_entries = {}
    local str_entries = {}
    for k in pairs(obj) do
      if not seen[k] then
        seen[k] = true
        local d = _ljs_get_desc(obj, k)
        if not (d and enumerable_only and not d.enumerable) then
          if type(k) == "number" and k >= 1 then
            num_entries[#num_entries + 1] = { k, get_own_value(obj, k, d) }
          elseif type(k) == "string" and not _ljs_internal_keys[k] then
            str_entries[#str_entries + 1] = { k, get_own_value(obj, k, d) }
          end
        end
      end
    end
    local descs = _ljs_prop_descs[obj]
    if descs then
      for k, d in pairs(descs) do
        if not seen[k] then
          if not (enumerable_only and not d.enumerable) then
            if type(k) == "number" and k >= 1 then
              num_entries[#num_entries + 1] = { k, get_own_value(obj, k, d) }
            elseif type(k) == "string" and not _ljs_internal_keys[k] then
              str_entries[#str_entries + 1] = { k, get_own_value(obj, k, d) }
            end
          end
          seen[k] = true
        end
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
    table.sort(str_entries, function(a, b)
      return a[1] < b[1]
    end)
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
  local keyList = _ljs_own_keys(o, true)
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
  local entries = _ljs_own_entries(o, true)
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
  local entries = _ljs_own_entries(o, true)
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
      local entries = _ljs_own_entries(from, true)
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
  local keyList = _ljs_own_keys(o, false)
  local result = _ljs_new(Array)
  for i, k in ipairs(keyList) do
    rawset(result, i, k)
  end
  rawset(result, "length", #keyList)
  return result
end)

Object.freeze = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" or obj == _ljs_null or obj == _ljs_undefined then
    return obj
  end
  local keys = {}
  for k in pairs(obj) do
    if not _ljs_internal_keys[k] then
      keys[#keys + 1] = k
    end
  end
  for _, k in ipairs(keys) do
    local d = _ljs_get_desc(obj, k)
    if d then
      d.writable = false
      d.configurable = false
    else
      local v = rawget(obj, k)
      _ljs_set_desc(obj, k, {
        value = v,
        writable = false,
        enumerable = true,
        configurable = false,
        has_value = true,
      })
      rawset(obj, k, nil)
    end
  end
  local descs = _ljs_prop_descs[obj]
  if descs then
    for k, d in pairs(descs) do
      if not _ljs_internal_keys[k] then
        d.writable = false
        d.configurable = false
      end
    end
  end
  _ljs_install_descriptor_hooks(obj)
  local mt = getmetatable(obj)
  mt._ljs_nonextensible = true
  mt._ljs_integrity = "frozen"
  return obj
end)

Object.isFrozen = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" or obj == _ljs_null or obj == _ljs_undefined then
    return true
  end
  local mt = getmetatable(obj)
  if not mt or not rawget(mt, "_ljs_nonextensible") then
    return false
  end
  for k in pairs(obj) do
    if not _ljs_internal_keys[k] then
      local d = _ljs_get_desc(obj, k)
      if not d then
        return false
      end
      if d.configurable then
        return false
      end
      if not (d.get or d.set) and d.writable then
        return false
      end
    end
  end
  local descs = _ljs_prop_descs[obj]
  if descs then
    for k, d in pairs(descs) do
      if not _ljs_internal_keys[k] then
        if d.configurable then
          return false
        end
        if not (d.get or d.set) and d.writable then
          return false
        end
      end
    end
  end
  return true
end)

Object.seal = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" or obj == _ljs_null or obj == _ljs_undefined then
    return obj
  end
  local keys = {}
  for k in pairs(obj) do
    if not _ljs_internal_keys[k] then
      keys[#keys + 1] = k
    end
  end
  for _, k in ipairs(keys) do
    local d = _ljs_get_desc(obj, k)
    if d then
      d.configurable = false
    else
      local v = rawget(obj, k)
      _ljs_set_desc(obj, k, {
        value = v,
        writable = true,
        enumerable = true,
        configurable = false,
        has_value = true,
      })
      rawset(obj, k, nil)
    end
  end
  local descs = _ljs_prop_descs[obj]
  if descs then
    for k, d in pairs(descs) do
      if not _ljs_internal_keys[k] then
        d.configurable = false
      end
    end
  end
  _ljs_install_descriptor_hooks(obj)
  local mt = getmetatable(obj)
  mt._ljs_nonextensible = true
  mt._ljs_integrity = "sealed"
  return obj
end)

Object.isSealed = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" or obj == _ljs_null or obj == _ljs_undefined then
    return true
  end
  local mt = getmetatable(obj)
  if not mt or not rawget(mt, "_ljs_nonextensible") then
    return false
  end
  for k in pairs(obj) do
    if not _ljs_internal_keys[k] then
      local d = _ljs_get_desc(obj, k)
      if not d or d.configurable then
        return false
      end
    end
  end
  local descs = _ljs_prop_descs[obj]
  if descs then
    for k, d in pairs(descs) do
      if not _ljs_internal_keys[k] then
        if d.configurable then
          return false
        end
      end
    end
  end
  return true
end)

Object.preventExtensions = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" or obj == _ljs_null or obj == _ljs_undefined then
    return obj
  end
  _ljs_install_descriptor_hooks(obj)
  local mt = getmetatable(obj)
  mt._ljs_nonextensible = true
  return obj
end)

Object.isExtensible = _ljs_fn(function(_ljs_this, obj)
  if type(obj) ~= "table" or obj == _ljs_null or obj == _ljs_undefined then
    return false
  end
  local mt = getmetatable(obj)
  return not (mt and rawget(mt, "_ljs_nonextensible"))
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
  if mt and rawget(mt, "_ljs_nonextensible") then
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

  local has_get = rawget(descriptor, "get") ~= nil
  local has_set = rawget(descriptor, "set") ~= nil
  local has_value = rawget(descriptor, "value") ~= nil
  local has_writable = rawget(descriptor, "writable") ~= nil
  local is_accessor_input = has_get or has_set
  local is_data_input = has_value or has_writable

  if is_accessor_input and is_data_input then
    _ljs_type_error(
      "Invalid property descriptor: cannot both have accessors and be a data descriptor"
    )
  end

  local pm = rawget(obj, "_ljs_param_map")
  local mapped = pm and pm[lua_key]

  local old = _ljs_get_desc(obj, lua_key)
  local mt = getmetatable(obj)
  if not old and rawget(obj, lua_key) == nil and mt and rawget(mt, "_ljs_nonextensible") then
    error(
      _ljs_type_error("Cannot add property '" .. tostring(prop) .. "' to non-extensible object")
    )
  end

  local is_accessor
  if is_accessor_input then
    is_accessor = true
  elseif is_data_input then
    is_accessor = false
  elseif old then
    is_accessor = (old.get ~= nil or old.set ~= nil)
  else
    is_accessor = false
  end

  local desc = {}
  if is_accessor then
    if has_get then
      local getter = rawget(descriptor, "get")
      if getter ~= _ljs_undefined then
        if not _ljs_is_function(getter) then
          _ljs_type_error("getter must be a function")
        end
        desc.get = getter
      end
    elseif old and old.get then
      desc.get = old.get
    end

    if has_set then
      local setter = rawget(descriptor, "set")
      if setter ~= _ljs_undefined then
        if not _ljs_is_function(setter) then
          _ljs_type_error("setter must be a function")
        end
        desc.set = setter
      end
    elseif old and old.set then
      desc.set = old.set
    end

    desc.enumerable = rawget(descriptor, "enumerable")
    if desc.enumerable == nil then
      desc.enumerable = old and old.enumerable or false
    end
    desc.configurable = rawget(descriptor, "configurable")
    if desc.configurable == nil then
      desc.configurable = old and old.configurable or false
    end
  else
    if has_value then
      desc.value = rawget(descriptor, "value")
    elseif mapped then
      desc.value = mapped.get()
    elseif old and old.has_value then
      desc.value = old.value
    else
      desc.value = rawget(obj, lua_key)
    end
    desc.has_value = true

    if has_writable then
      desc.writable = rawget(descriptor, "writable")
    elseif old then
      desc.writable = old.writable
    else
      desc.writable = false
    end

    desc.enumerable = rawget(descriptor, "enumerable")
    if desc.enumerable == nil then
      desc.enumerable = old and old.enumerable or false
    end
    desc.configurable = rawget(descriptor, "configurable")
    if desc.configurable == nil then
      desc.configurable = old and old.configurable or false
    end
  end

  if old and not old.configurable then
    if desc.configurable then
      _ljs_type_error("Cannot reconfigure non-configurable property '" .. tostring(prop) .. "'")
    end
    if desc.enumerable ~= old.enumerable then
      _ljs_type_error(
        "Cannot change enumerability of non-configurable property '" .. tostring(prop) .. "'"
      )
    end
    local old_is_acc = old.get ~= nil or old.set ~= nil
    local new_is_acc = desc.get ~= nil or desc.set ~= nil
    if old_is_acc ~= new_is_acc then
      _ljs_type_error("Cannot change type of non-configurable property '" .. tostring(prop) .. "'")
    end
    if not old_is_acc then
      if old.writable == false and desc.writable then
        _ljs_type_error(
          "Cannot make non-configurable non-writable property writable '" .. tostring(prop) .. "'"
        )
      end
      if old.writable == false and desc.value ~= old.value then
        _ljs_type_error(
          "Cannot change value of non-configurable non-writable property '" .. tostring(prop) .. "'"
        )
      end
    else
      if desc.get and desc.get ~= old.get then
        _ljs_type_error(
          "Cannot reconfigure getter of non-configurable property '" .. tostring(prop) .. "'"
        )
      end
      if desc.set and desc.set ~= old.set then
        _ljs_type_error(
          "Cannot reconfigure setter of non-configurable property '" .. tostring(prop) .. "'"
        )
      end
    end
  end

  if mapped then
    if is_accessor_input then
      pm[lua_key] = nil
    else
      if has_value then
        mapped.set(rawget(descriptor, "value"))
      end
      if has_writable and rawget(descriptor, "writable") == false then
        pm[lua_key] = nil
      end
    end
  end

  rawset(obj, lua_key, nil)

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
  local pm = rawget(o, "_ljs_param_map")
  local is_mapped = pm and pm[lua_key]
  local result = _ljs_object({})
  if is_mapped then
    rawset(result, "value", pm[lua_key].get())
    rawset(result, "writable", d.writable)
    rawset(result, "enumerable", d.enumerable)
    rawset(result, "configurable", d.configurable)
  elseif d.get or d.set then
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
