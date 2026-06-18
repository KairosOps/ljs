-- Array constructor + prototype methods + static methods.
-- Array constructor stores elements at 1-based indices and sets .length.
-- All methods follow the JS-ABI convention: first param is _ljs_this.

local function _ljs_iter_codepoints(s)
  local cps = {}
  local i = 1
  while i <= #s do
    local b = s:byte(i)
    local len = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
    cps[#cps + 1] = s:sub(i, i + len - 1)
    i = i + len
  end
  return cps
end

local function _ljs_arr_newindex(t, k, v)
  rawset(t, k, v)
  if type(k) == "number" and k == math.floor(k) and k > 0 then
    local len = rawget(t, "length")
    if len ~= nil and k > len then
      rawset(t, "length", k)
    end
  end
end

Array = _ljs_ctor(function(_ljs_this, ...)
  if _ljs_this == nil then
    return _ljs_new(Array, ...)
  end
  local mt = getmetatable(_ljs_this)
  mt.__newindex = _ljs_arr_newindex
  local n = select("#", ...)
  if n == 1 then
    local arg = select(1, ...)
    if type(arg) == "number" then
      local num = arg
      local int_len = math.floor(num)
      if int_len ~= num or int_len < 0 or int_len > 0xFFFFFFFF then
        _ljs_range_error("Invalid array length")
      end
      rawset(_ljs_this, "length", int_len)
    else
      rawset(_ljs_this, 1, arg)
      rawset(_ljs_this, "length", 1)
    end
  else
    for i = 1, n do
      rawset(_ljs_this, i, select(i, ...))
    end
    rawset(_ljs_this, "length", n)
  end
end, "Array", 1)
-- push supports multiple arguments (matching JS Array.prototype.push semantics).
Array.prototype.push = _ljs_fn(function(_ljs_this, ...)
  local O = _ljs_to_object(_ljs_this)
  local n = select("#", ...)
  local len = _ljs_to_length(O.length)
  for i = 1, n do
    rawset(O, len + i, select(i, ...))
  end
  rawset(O, "length", len + n)
  return len + n
end, "push", 1)
Array.prototype.pop = _ljs_fn(function(_ljs_this)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  if len == 0 then
    return _ljs_undefined
  end
  local val = O[len]
  rawset(O, len, nil)
  rawset(O, "length", len - 1)
  return val
end, "pop", 0)

-- ---------------------------------------------------------------------------
-- Array.prototype.map
-- ---------------------------------------------------------------------------
Array.prototype.map = _ljs_fn(function(_ljs_this, callbackFn, thisArg)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  if len > 0xFFFFFFFF then
    _ljs_range_error("Invalid array length")
  end
  local result = _ljs_new(Array)
  for i = 1, len do
    if _ljs_has_property(O, i) then
      local v = O[i]
      if v == nil then
        v = _ljs_undefined
      end
      local mapped = _ljs_call_member(callbackFn, "call", thisArg, v, i - 1, O)
      rawset(result, i, mapped)
    end
  end
  rawset(result, "length", len)
  return result
end, "map", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.forEach
-- ---------------------------------------------------------------------------
Array.prototype.forEach = _ljs_fn(function(_ljs_this, callbackFn, thisArg)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  for i = 1, len do
    if _ljs_has_property(O, i) then
      local v = O[i]
      if v == nil then
        v = _ljs_undefined
      end
      _ljs_call_member(callbackFn, "call", thisArg, v, i - 1, O)
    end
  end
  return _ljs_undefined
end, "forEach", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.filter
-- ---------------------------------------------------------------------------
Array.prototype.filter = _ljs_fn(function(_ljs_this, callbackFn, thisArg)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local result = _ljs_new(Array)
  local to = 1
  for i = 1, len do
    if _ljs_has_property(O, i) then
      local v = O[i]
      if v == nil then
        v = _ljs_undefined
      end
      local selected = _ljs_call_member(callbackFn, "call", thisArg, v, i - 1, O)
      if _ljs_to_boolean(selected) then
        rawset(result, to, v)
        to = to + 1
      end
    end
  end
  rawset(result, "length", to - 1)
  return result
end, "filter", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.reduce
-- ---------------------------------------------------------------------------
Array.prototype.reduce = _ljs_fn(function(_ljs_this, callbackFn, initialValue)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local accumulator
  local k = 1
  if initialValue ~= nil then
    accumulator = initialValue
  else
    if len == 0 then
      _ljs_type_error("Reduce of empty array with no initial value")
    end
    local found = false
    while k <= len do
      if _ljs_has_property(O, k) then
        local v = O[k]
        if v == nil then
          v = _ljs_undefined
        end
        accumulator = v
        found = true
        k = k + 1
        break
      end
      k = k + 1
    end
    if not found then
      _ljs_type_error("Reduce of empty array with no initial value")
    end
  end
  while k <= len do
    if _ljs_has_property(O, k) then
      local v = O[k]
      if v == nil then
        v = _ljs_undefined
      end
      accumulator = _ljs_call_member(callbackFn, "call", nil, accumulator, v, k - 1, O)
    end
    k = k + 1
  end
  return accumulator
end, "reduce", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.reduceRight
-- ---------------------------------------------------------------------------
Array.prototype.reduceRight = _ljs_fn(function(_ljs_this, callbackFn, initialValue)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local accumulator
  local k = len
  if initialValue ~= nil then
    accumulator = initialValue
  else
    if len == 0 then
      _ljs_type_error("Reduce of empty array with no initial value")
    end
    local found = false
    while k >= 1 do
      if _ljs_has_property(O, k) then
        local v = O[k]
        if v == nil then
          v = _ljs_undefined
        end
        accumulator = v
        found = true
        k = k - 1
        break
      end
      k = k - 1
    end
    if not found then
      _ljs_type_error("Reduce of empty array with no initial value")
    end
  end
  while k >= 1 do
    if _ljs_has_property(O, k) then
      local v = O[k]
      if v == nil then
        v = _ljs_undefined
      end
      accumulator = _ljs_call_member(callbackFn, "call", nil, accumulator, v, k - 1, O)
    end
    k = k - 1
  end
  return accumulator
end, "reduceRight", 1)

-- ---------------------------------------------------------------------------
-- Array Iterator Helper
-- ---------------------------------------------------------------------------
local function _ljs_array_iterator_next(_ljs_this)
  local arr = rawget(_ljs_this, "_iter_array")
  if arr == nil then
    return { value = _ljs_undefined, done = true }
  end
  local idx = rawget(_ljs_this, "_iter_index")
  local len = _ljs_to_length(arr.length)
  if idx >= len then
    rawset(_ljs_this, "_iter_array", nil)
    return { value = _ljs_undefined, done = true }
  end
  rawset(_ljs_this, "_iter_index", idx + 1)
  local kind = rawget(_ljs_this, "_iter_kind")
  if kind == "key" then
    return { value = idx, done = false }
  elseif kind == "value" then
    local v = arr[idx + 1]
    return { value = v == nil and _ljs_undefined or v, done = false }
  else
    local pair = _ljs_new(Array)
    rawset(pair, 1, idx)
    local ev = arr[idx + 1]
    rawset(pair, 2, ev == nil and _ljs_undefined or ev)
    rawset(pair, "length", 2)
    return { value = pair, done = false }
  end
end

local function _ljs_create_array_iterator(arr, kind)
  local it = {}
  rawset(it, "_iter_array", arr)
  rawset(it, "_iter_index", 0)
  rawset(it, "_iter_kind", kind)
  rawset(
    it,
    "next",
    _ljs_fn(function()
      return _ljs_array_iterator_next(it)
    end)
  )
  return it
end

-- ---------------------------------------------------------------------------
-- Array.prototype.keys
-- ---------------------------------------------------------------------------
Array.prototype.keys = _ljs_fn(function(_ljs_this)
  local O = _ljs_to_object(_ljs_this)
  return _ljs_create_array_iterator(O, "key")
end, "keys", 0)

-- ---------------------------------------------------------------------------
-- Array.prototype.values
-- ---------------------------------------------------------------------------
Array.prototype.values = _ljs_fn(function(_ljs_this)
  local O = _ljs_to_object(_ljs_this)
  return _ljs_create_array_iterator(O, "value")
end, "values", 0)

-- ---------------------------------------------------------------------------
-- Array.prototype.entries
-- ---------------------------------------------------------------------------
Array.prototype.entries = _ljs_fn(function(_ljs_this)
  local O = _ljs_to_object(_ljs_this)
  return _ljs_create_array_iterator(O, "key+value")
end, "entries", 0)

-- ---------------------------------------------------------------------------
-- FlattenIntoArray (shared by flat and flatMap)
-- ---------------------------------------------------------------------------
local function flatten_into_array(target, source, source_len, start, depth, mapper, thisArg)
  local target_idx = start
  for i = 1, source_len do
    if _ljs_has_property(source, i) then
      local v = source[i]
      if v == nil then
        v = _ljs_undefined
      end
      if mapper ~= nil then
        v = _ljs_call_member(mapper, "call", thisArg, v, i - 1, source)
      end
      if depth > 0 and _ljs_instanceof(v, Array) then
        local sub_len = _ljs_to_length(v.length)
        target_idx = flatten_into_array(target, v, sub_len, target_idx, depth - 1, nil, nil)
      else
        rawset(target, target_idx, v)
        target_idx = target_idx + 1
      end
    end
  end
  return target_idx
end

-- ---------------------------------------------------------------------------
-- Array.prototype.flat
-- ---------------------------------------------------------------------------
Array.prototype.flat = _ljs_fn(function(_ljs_this, depth_val)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local depth
  if depth_val == nil or _ljs_is_undef(depth_val) then
    depth = 1
  else
    local n = tonumber(depth_val)
    if n == nil or n ~= n then
      depth = 0
    elseif n == math.huge then
      depth = math.huge
    elseif n == -math.huge then
      depth = 0
    else
      depth = math.floor(n)
      if depth < 0 then
        depth = 0
      end
    end
  end
  local result = _ljs_new(Array)
  local final_idx = flatten_into_array(result, O, len, 1, depth, nil, nil)
  rawset(result, "length", final_idx - 1)
  return result
end, "flat", 0)

-- ---------------------------------------------------------------------------
-- Array.prototype.flatMap
-- ---------------------------------------------------------------------------
Array.prototype.flatMap = _ljs_fn(function(_ljs_this, mapperFunction, thisArg)
  if not _ljs_is_function(mapperFunction) then
    _ljs_type_error(_ljs_value_repr(mapperFunction) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local result = _ljs_new(Array)
  local final_idx = flatten_into_array(result, O, len, 1, 1, mapperFunction, thisArg)
  rawset(result, "length", final_idx - 1)
  return result
end, "flatMap", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.some
-- ---------------------------------------------------------------------------
Array.prototype.some = _ljs_fn(function(_ljs_this, callbackFn, thisArg)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  for i = 1, len do
    if _ljs_has_property(O, i) then
      local v = O[i]
      if v == nil then
        v = _ljs_undefined
      end
      local testResult = _ljs_call_member(callbackFn, "call", thisArg, v, i - 1, O)
      if _ljs_to_boolean(testResult) then
        return true
      end
    end
  end
  return false
end, "some", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.every
-- ---------------------------------------------------------------------------
Array.prototype.every = _ljs_fn(function(_ljs_this, callbackFn, thisArg)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  for i = 1, len do
    if _ljs_has_property(O, i) then
      local v = O[i]
      if v == nil then
        v = _ljs_undefined
      end
      local testResult = _ljs_call_member(callbackFn, "call", thisArg, v, i - 1, O)
      if not _ljs_to_boolean(testResult) then
        return false
      end
    end
  end
  return true
end, "every", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.slice
-- ---------------------------------------------------------------------------
Array.prototype.slice = _ljs_fn(function(_ljs_this, start_val, end_val)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local function to_int(v)
    if v == nil then
      return 0
    end
    local n = tonumber(v)
    if n == nil or n ~= n then
      return 0
    end
    return math.floor(n)
  end

  local relative_start = to_int(start_val)
  local k
  if relative_start < 0 then
    k = math.max(len + relative_start, 0)
  else
    k = math.min(relative_start, len)
  end

  local relative_end
  if end_val == nil then
    relative_end = len
  else
    relative_end = to_int(end_val)
  end
  local final_
  if relative_end < 0 then
    final_ = math.max(len + relative_end, 0)
  else
    final_ = math.min(relative_end, len)
  end

  local count = math.max(final_ - k, 0)
  if count > 0xFFFFFFFF then
    _ljs_range_error("Invalid array length")
  end

  local result = _ljs_new(Array)
  local ri = 1
  for i = k + 1, final_ do
    if _ljs_has_property(O, i) then
      rawset(result, ri, O[i])
    end
    ri = ri + 1
  end
  rawset(result, "length", count)
  return result
end, "slice", 2)

-- ---------------------------------------------------------------------------
-- Array.prototype.concat
-- ---------------------------------------------------------------------------
Array.prototype.concat = _ljs_fn(function(_ljs_this, ...)
  local O = _ljs_to_object(_ljs_this)
  local result = _ljs_new(Array)
  local next_idx = 1

  local function is_concat_spreadable(item)
    if type(item) ~= "table" or item == _ljs_null or _ljs_is_undef(item) then
      return false
    end
    local spreadable = item[Symbol.isConcatSpreadable]
    if not _ljs_is_undef(spreadable) then
      return _ljs_to_boolean(spreadable)
    end
    return _ljs_instanceof(item, Array)
  end

  local function append_item(item)
    if is_concat_spreadable(item) then
      local item_len = _ljs_to_length(item.length)
      for i = 1, item_len do
        if _ljs_has_property(item, i) then
          local v = item[i]
          if v == nil then
            v = _ljs_undefined
          end
          rawset(result, next_idx, v)
        end
        next_idx = next_idx + 1
      end
    else
      rawset(result, next_idx, item)
      next_idx = next_idx + 1
    end
  end

  append_item(O)

  local n = select("#", ...)
  for i = 1, n do
    append_item(select(i, ...))
  end

  rawset(result, "length", next_idx - 1)
  return result
end, "concat", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.at
-- ---------------------------------------------------------------------------
Array.prototype.at = _ljs_fn(function(_ljs_this, index_val)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local relative_index
  if index_val == nil then
    relative_index = 0
  else
    local n = tonumber(index_val)
    if n == nil or n ~= n then
      relative_index = 0
    elseif n == math.huge or n == -math.huge then
      relative_index = n
    else
      relative_index = n >= 0 and math.floor(n) or math.ceil(n)
    end
  end
  local k
  if relative_index >= 0 then
    k = relative_index
  else
    k = len + relative_index
  end
  if k < 0 or k >= len then
    return _ljs_undefined
  end
  local v = O[k + 1]
  if v == nil then
    v = _ljs_undefined
  end
  return v
end, "at", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.indexOf
-- ---------------------------------------------------------------------------
Array.prototype.indexOf = _ljs_fn(function(_ljs_this, searchElement, fromIndex)
  local O = _ljs_to_object(_ljs_this)
  if searchElement == nil then
    searchElement = _ljs_undefined
  end
  local len = _ljs_to_length(O.length)
  if len == 0 then
    return -1
  end
  local n
  if fromIndex == nil then
    n = 0
  else
    local num = _ljs_to_number(fromIndex)
    if num == nil or num ~= num then
      n = 0
    elseif num == math.huge then
      return -1
    elseif num == -math.huge then
      n = 0
    else
      n = num >= 0 and math.floor(num) or math.ceil(num)
    end
  end
  local k
  if n >= 0 then
    k = n
  else
    k = len + n
  end
  if k < 0 then
    k = 0
  end
  for i = k + 1, len do
    if _ljs_has_property(O, i) then
      local v = O[i]
      if v == nil then
        v = _ljs_undefined
      end
      if v == searchElement then
        return i - 1
      end
    end
  end
  return -1
end, "indexOf", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.lastIndexOf
-- ---------------------------------------------------------------------------
Array.prototype.lastIndexOf = _ljs_fn(function(_ljs_this, searchElement, fromIndex)
  local O = _ljs_to_object(_ljs_this)
  if searchElement == nil then
    searchElement = _ljs_undefined
  end
  local len = _ljs_to_length(O.length)
  if len == 0 then
    return -1
  end
  local n
  if fromIndex == nil then
    n = len - 1
  else
    local num = _ljs_to_number(fromIndex)
    if num == nil or num ~= num then
      n = 0
    elseif num == -math.huge then
      return -1
    elseif num == math.huge then
      n = len - 1
    else
      n = num >= 0 and math.floor(num) or math.ceil(num)
    end
  end
  local k
  if n >= 0 then
    k = math.min(n, len - 1)
  else
    k = len + n
  end
  for i = k + 1, 1, -1 do
    if _ljs_has_property(O, i) then
      local v = O[i]
      if v == nil then
        v = _ljs_undefined
      end
      if v == searchElement then
        return i - 1
      end
    end
  end
  return -1
end, "lastIndexOf", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.includes
-- ---------------------------------------------------------------------------
local function _ljs_same_value_zero(x, y)
  if x == y then
    return true
  end
  if type(x) == "number" and type(y) == "number" then
    if x ~= x and y ~= y then
      return true
    end
    return false
  end
  return (x == nil and y == _ljs_undefined) or (x == _ljs_undefined and y == nil)
end

Array.prototype.includes = _ljs_fn(function(_ljs_this, searchElement, fromIndex)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  if len == 0 then
    return false
  end
  local n
  if fromIndex == nil then
    n = 0
  else
    local num = _ljs_to_number(fromIndex)
    if num == nil or num ~= num then
      n = 0
    elseif num == math.huge then
      return false
    elseif num == -math.huge then
      n = 0
    else
      n = num >= 0 and math.floor(num) or math.ceil(num)
    end
  end
  local k
  if n >= 0 then
    k = n
  else
    k = len + n
  end
  if k < 0 then
    k = 0
  end
  for i = k + 1, len do
    local v = O[i]
    if _ljs_same_value_zero(searchElement, v) then
      return true
    end
  end
  return false
end, "includes", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.find
-- ---------------------------------------------------------------------------
Array.prototype.find = _ljs_fn(function(_ljs_this, callbackFn, thisArg)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  for i = 1, len do
    local v = O[i]
    if v == nil then
      v = _ljs_undefined
    end
    local testResult = _ljs_call_member(callbackFn, "call", thisArg, v, i - 1, O)
    if _ljs_to_boolean(testResult) then
      return v
    end
  end
  return _ljs_undefined
end, "find", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.findIndex
-- ---------------------------------------------------------------------------
Array.prototype.findIndex = _ljs_fn(function(_ljs_this, callbackFn, thisArg)
  if not _ljs_is_function(callbackFn) then
    _ljs_type_error(_ljs_value_repr(callbackFn) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  for i = 1, len do
    local v = O[i]
    if v == nil then
      v = _ljs_undefined
    end
    local testResult = _ljs_call_member(callbackFn, "call", thisArg, v, i - 1, O)
    if _ljs_to_boolean(testResult) then
      return i - 1
    end
  end
  return -1
end, "findIndex", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.reverse
-- ---------------------------------------------------------------------------
Array.prototype.reverse = _ljs_fn(function(_ljs_this)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local middle = math.floor(len / 2)
  local lower = 0
  while lower ~= middle do
    local upper = len - lower - 1
    local lower_lua = lower + 1
    local upper_lua = upper + 1
    local lower_exists = rawget(O, lower_lua) ~= nil
    local upper_exists = rawget(O, upper_lua) ~= nil
    if lower_exists and upper_exists then
      local lv = rawget(O, lower_lua)
      local uv = rawget(O, upper_lua)
      rawset(O, lower_lua, uv)
      rawset(O, upper_lua, lv)
    elseif not lower_exists and upper_exists then
      local uv = rawget(O, upper_lua)
      rawset(O, lower_lua, uv)
      rawset(O, upper_lua, nil)
    elseif lower_exists and not upper_exists then
      local lv = rawget(O, lower_lua)
      rawset(O, upper_lua, lv)
      rawset(O, lower_lua, nil)
    end
    lower = lower + 1
  end
  return O
end, "reverse", 0)

-- ---------------------------------------------------------------------------
-- Array.prototype.fill
-- ---------------------------------------------------------------------------
local function _to_integer_or_inf(v, default)
  if v == nil then
    return default or 0
  end
  local n = tonumber(v)
  if n == nil or n ~= n then
    return 0
  end
  if n == math.huge then
    return math.huge
  end
  if n == -math.huge then
    return -math.huge
  end
  return (n >= 0 and math.floor or math.ceil)(n)
end

Array.prototype.fill = _ljs_fn(function(_ljs_this, value, start_val, end_val)
  local O = _ljs_to_object(_ljs_this)
  if value == nil then
    value = _ljs_undefined
  end
  local len = _ljs_to_length(O.length)
  local relative_start = _to_integer_or_inf(start_val)
  local k
  if relative_start == -math.huge then
    k = 0
  elseif relative_start < 0 then
    k = math.max(len + relative_start, 0)
  else
    k = math.min(relative_start, len)
  end
  local relative_end
  if end_val == nil then
    relative_end = len
  else
    relative_end = _to_integer_or_inf(end_val)
  end
  local final_
  if relative_end == -math.huge then
    final_ = 0
  elseif relative_end < 0 then
    final_ = math.max(len + relative_end, 0)
  else
    final_ = math.min(relative_end, len)
  end
  for i = k + 1, final_ do
    rawset(O, i, value)
  end
  return O
end, "fill", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.copyWithin
-- ---------------------------------------------------------------------------
Array.prototype.copyWithin = _ljs_fn(function(_ljs_this, target, start, end_val)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local relativeTarget = _to_integer_or_inf(target)
  local to_
  if relativeTarget == -math.huge then
    to_ = 0
  elseif relativeTarget < 0 then
    to_ = math.max(len + relativeTarget, 0)
  else
    to_ = math.min(relativeTarget, len)
  end
  local relativeStart = _to_integer_or_inf(start)
  local from_
  if relativeStart == -math.huge then
    from_ = 0
  elseif relativeStart < 0 then
    from_ = math.max(len + relativeStart, 0)
  else
    from_ = math.min(relativeStart, len)
  end
  local relativeEnd
  if end_val == nil then
    relativeEnd = len
  else
    relativeEnd = _to_integer_or_inf(end_val)
  end
  local final_
  if relativeEnd == -math.huge then
    final_ = 0
  elseif relativeEnd < 0 then
    final_ = math.max(len + relativeEnd, 0)
  else
    final_ = math.min(relativeEnd, len)
  end
  local count = math.min(final_ - from_, len - to_)
  local direction
  if from_ < to_ and to_ < from_ + count then
    direction = -1
    from_ = from_ + count - 1
    to_ = to_ + count - 1
  else
    direction = 1
  end
  while count > 0 do
    local from_lua = from_ + 1
    local to_lua = to_ + 1
    local from_present = rawget(O, from_lua) ~= nil
    if from_present then
      rawset(O, to_lua, rawget(O, from_lua))
    else
      rawset(O, to_lua, nil)
    end
    from_ = from_ + direction
    to_ = to_ + direction
    count = count - 1
  end
  return O
end, "copyWithin", 2)

-- ---------------------------------------------------------------------------
-- Array.prototype.shift
-- ---------------------------------------------------------------------------
Array.prototype.shift = _ljs_fn(function(_ljs_this)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  if len == 0 then
    rawset(O, "length", 0)
    return _ljs_undefined
  end
  local first = rawget(O, 1)
  if first == nil then
    first = _ljs_undefined
  end
  for k = 2, len do
    local v = rawget(O, k)
    if v ~= nil then
      rawset(O, k - 1, v)
    else
      rawset(O, k - 1, nil)
    end
  end
  rawset(O, len, nil)
  rawset(O, "length", len - 1)
  return first
end, "shift", 0)

-- ---------------------------------------------------------------------------
-- Array.prototype.unshift
-- ---------------------------------------------------------------------------
Array.prototype.unshift = _ljs_fn(function(_ljs_this, ...)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local arg_count = select("#", ...)
  if arg_count > 0 then
    for k = len, 1, -1 do
      local v = rawget(O, k)
      if v ~= nil then
        rawset(O, k + arg_count, v)
      else
        rawset(O, k + arg_count, nil)
      end
    end
    for j = 1, arg_count do
      rawset(O, j, select(j, ...))
    end
  end
  rawset(O, "length", len + arg_count)
  return len + arg_count
end, "unshift", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.splice
-- ---------------------------------------------------------------------------
Array.prototype.splice = _ljs_fn(function(_ljs_this, start, deleteCount, ...)
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local relative_start = _to_integer_or_inf(start)
  local actual_start
  if relative_start == -math.huge then
    actual_start = 0
  elseif relative_start < 0 then
    actual_start = math.max(len + relative_start, 0)
  else
    actual_start = math.min(relative_start, len)
  end
  local item_count = select("#", ...)
  local actual_delete_count
  if start == nil then
    actual_delete_count = 0
  elseif deleteCount == nil then
    actual_delete_count = len - actual_start
  else
    local dc = _to_integer_or_inf(deleteCount)
    actual_delete_count = math.max(0, math.min(dc, len - actual_start))
  end
  if actual_delete_count > 0xFFFFFFFF then
    _ljs_range_error("Invalid array length")
  end
  local deleted = _ljs_new(Array)
  for k = 0, actual_delete_count - 1 do
    local v = rawget(O, actual_start + k + 1)
    if v ~= nil then
      rawset(deleted, k + 1, v)
    end
  end
  rawset(deleted, "length", actual_delete_count)
  if item_count < actual_delete_count then
    local k = actual_start
    while k < (len - actual_delete_count) do
      local from_val = rawget(O, k + actual_delete_count + 1)
      if from_val ~= nil then
        rawset(O, k + item_count + 1, from_val)
      else
        rawset(O, k + item_count + 1, nil)
      end
      k = k + 1
    end
    for k2 = len, len - actual_delete_count + item_count + 1, -1 do
      rawset(O, k2, nil)
    end
  elseif item_count > actual_delete_count then
    local k = len - actual_delete_count
    while k > actual_start do
      local from_val = rawget(O, k + actual_delete_count - 1 + 1)
      if from_val ~= nil then
        rawset(O, k + item_count - 1 + 1, from_val)
      else
        rawset(O, k + item_count - 1 + 1, nil)
      end
      k = k - 1
    end
  end
  for j = 1, item_count do
    rawset(O, actual_start + j, select(j, ...))
  end
  rawset(O, "length", len - actual_delete_count + item_count)
  return deleted
end, "splice", 2)

-- ---------------------------------------------------------------------------
-- Array.prototype.sort
-- ---------------------------------------------------------------------------
local function _merge_sort(items, compare)
  local n = #items
  if n <= 1 then
    return items
  end
  local mid = math.floor(n / 2)
  local left, right = {}, {}
  for i = 1, mid do
    left[i] = items[i]
  end
  for i = mid + 1, n do
    right[i - mid] = items[i]
  end
  left = _merge_sort(left, compare)
  right = _merge_sort(right, compare)
  local result = {}
  local li, ri, ri2 = 1, 1, 1
  while li <= #left and ri <= #right do
    if compare(left[li], right[ri]) <= 0 then
      result[ri2] = left[li]
      li = li + 1
    else
      result[ri2] = right[ri]
      ri = ri + 1
    end
    ri2 = ri2 + 1
  end
  while li <= #left do
    result[ri2] = left[li]
    li = li + 1
    ri2 = ri2 + 1
  end
  while ri <= #right do
    result[ri2] = right[ri]
    ri = ri + 1
    ri2 = ri2 + 1
  end
  return result
end

Array.prototype.sort = _ljs_fn(function(_ljs_this, comparator)
  if comparator ~= nil and not _ljs_is_function(comparator) then
    _ljs_type_error(_ljs_value_repr(comparator) .. " is not a function")
  end
  local O = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(O.length)
  local items = {}
  for k = 1, len do
    local v = rawget(O, k)
    if v ~= nil then
      items[#items + 1] = v
    end
  end
  local function _undef_cmp(x, y)
    if _ljs_is_undef(x) and _ljs_is_undef(y) then
      return 0
    end
    if _ljs_is_undef(x) then
      return 1
    end
    if _ljs_is_undef(y) then
      return -1
    end
    return nil
  end
  local compare
  if comparator ~= nil then
    compare = function(x, y)
      local u = _undef_cmp(x, y)
      if u then
        return u
      end
      local result = _ljs_call_member(comparator, "call", nil, x, y)
      local n = tonumber(result)
      if n == nil or n ~= n then
        return 0
      end
      return n
    end
  else
    compare = function(x, y)
      local u = _undef_cmp(x, y)
      if u then
        return u
      end
      local xs = _ljs_tostring(x)
      local ys = _ljs_tostring(y)
      if xs < ys then
        return -1
      end
      if ys < xs then
        return 1
      end
      return 0
    end
  end
  items = _merge_sort(items, compare)
  for j = 1, #items do
    rawset(O, j, items[j])
  end
  for j = #items + 1, len do
    rawset(O, j, nil)
  end
  return O
end, "sort", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.join
-- ---------------------------------------------------------------------------
-- Converts each element to a string (using tostring; nil/undefined → ""),
-- then concatenates with the given separator (default ",").
Array.prototype.join = _ljs_fn(function(_ljs_this, sep)
  local O = _ljs_to_object(_ljs_this)
  if _ljs_is_undef(sep) then
    sep = ","
  else
    sep = _ljs_tostring(sep)
  end
  local len = _ljs_to_length(O.length)
  if len == 0 then
    return ""
  end
  local parts = {}
  for i = 1, len do
    local v = O[i]
    if _ljs_is_nilish(v) then
      parts[i] = ""
    else
      parts[i] = _ljs_tostring(v)
    end
  end
  return table.concat(parts, sep)
end, "join", 1)

-- ---------------------------------------------------------------------------
-- Array.prototype.toString
-- ---------------------------------------------------------------------------
-- Per spec: calls .join(",") on this.
Array.prototype.toString = _ljs_fn(function(_ljs_this)
  local join = _ljs_to_object(_ljs_this).join
  if _ljs_typeof(join) == "function" then
    local raw = rawget(join, "_ljs_raw")
    if raw then
      return raw(_ljs_this, ",")
    end
    return join(_ljs_this, ",")
  end
  local ts_raw = rawget(_ljs_object_prototype.toString, "_ljs_raw")
  if ts_raw then
    return ts_raw(_ljs_this)
  end
  return _ljs_object_prototype.toString(_ljs_this)
end, "toString", 0)

Array.prototype.toLocaleString = _ljs_fn(function(_ljs_this)
  local array = _ljs_to_object(_ljs_this)
  local len = _ljs_to_length(array.length)
  local separator = ","
  local result = ""
  for i = 1, len do
    if i > 1 then
      result = result .. separator
    end
    local element = array[i]
    if not _ljs_is_nilish(element) then
      local element_str = _ljs_call_member(element, "toLocaleString")
      result = result .. _ljs_tostring(element_str)
    end
  end
  return result
end, "toLocaleString", 0)

-- ---------------------------------------------------------------------------
-- Array.isArray
-- ---------------------------------------------------------------------------
-- Array.isArray: checks via _ljs_instanceof so subclass instances return true.
-- Wrapped in _ljs_fn (no .prototype) since it's a static utility.
Array.isArray = _ljs_fn(function(_ljs_this, x)
  return _ljs_instanceof(x, Array)
end, "isArray", 1)

-- ---------------------------------------------------------------------------
-- Array.from
-- ---------------------------------------------------------------------------
Array.from = _ljs_fn(function(_ljs_this, source, mapFn, thisArg)
  if _ljs_is_nilish(source) then
    _ljs_type_error("Cannot convert undefined or null to object")
  end

  local mapping = false
  if mapFn ~= nil and mapFn ~= _ljs_undefined then
    if not _ljs_is_function(mapFn) then
      _ljs_type_error("Array.from: when provided, the second argument must be a function")
    end
    mapping = true
  end

  local arr = _ljs_new(Array)
  if type(source) == "string" then
    local cps = _ljs_iter_codepoints(source)
    for i = 1, #cps do
      local val = cps[i]
      if mapping then
        val = _ljs_call_member(mapFn, "call", thisArg, val, i - 1)
      end
      rawset(arr, i, val)
    end
    rawset(arr, "length", #cps)
    return arr
  end
  if type(source) == "table" then
    local len = _ljs_to_length(source.length)
    if len > 0xFFFFFFFF then
      _ljs_range_error("Invalid array length")
    end
    for i = 1, len do
      local val = source[i]
      if mapping then
        val = _ljs_call_member(mapFn, "call", thisArg, val, i - 1)
      end
      rawset(arr, i, val)
    end
    rawset(arr, "length", len)
    return arr
  end
  return arr
end, "from", 1)

-- ---------------------------------------------------------------------------
-- Array.of
-- ---------------------------------------------------------------------------
Array.of = _ljs_fn(function(_ljs_this, ...)
  return _ljs_arr_lit(...)
end, "of", 0)

-- ---------------------------------------------------------------------------
-- Property descriptors for Array.prototype methods.
-- Per ES spec §23.1.3 + §17 (built-in objects rule), each method is a
-- non-enumerable, writable, configurable data property of Array.prototype.
-- The raw value stays in the table for direct lookup; the descriptor makes
-- Object.getOwnPropertyDescriptor / Object.keys report correct attributes.
-- ---------------------------------------------------------------------------
for _, _m in ipairs({
  "at",
  "concat",
  "copyWithin",
  "entries",
  "every",
  "fill",
  "filter",
  "find",
  "findIndex",
  "flat",
  "flatMap",
  "forEach",
  "includes",
  "indexOf",
  "join",
  "keys",
  "lastIndexOf",
  "map",
  "pop",
  "push",
  "reduce",
  "reduceRight",
  "reverse",
  "shift",
  "slice",
  "some",
  "sort",
  "splice",
  "toLocaleString",
  "toString",
  "unshift",
  "values",
}) do
  _ljs_set_desc(Array.prototype, _m, {
    value = rawget(Array.prototype, _m),
    writable = true,
    enumerable = false,
    configurable = true,
  })
end

-- ---------------------------------------------------------------------------
-- Array.prototype.constructor descriptor.
-- Per ES spec §23.1.3.3 + §18, this is a non-enumerable, writable,
-- configurable data property whose value is the Array constructor.
-- (The table literal in _ljs_ctor registers no descriptor, hence the bug.)
-- ---------------------------------------------------------------------------
_ljs_set_desc(Array.prototype, "constructor", {
  value = Array,
  writable = true,
  enumerable = false,
  configurable = true,
})

-- ---------------------------------------------------------------------------
-- Array.prototype.length descriptor.
-- Per ES spec §23.1.3, the Array prototype object itself "has a length property
-- whose initial value is +0 and whose attributes are
-- { writable:true, enumerable:false, configurable:false }".
-- We set both the raw value (so direct lookup returns 0) and the descriptor
-- (so Object.getOwnPropertyDescriptor reports correct attributes).
-- ---------------------------------------------------------------------------
rawset(Array.prototype, "length", 0)
_ljs_set_desc(Array.prototype, "length", {
  value = 0,
  writable = true,
  enumerable = false,
  configurable = false,
})

-- ---------------------------------------------------------------------------
-- Property descriptors for Array static method slots.
-- Per ES spec §23.1.2 + §18, each static is a non-enumerable, writable,
-- configurable data property of the Array constructor.
-- ---------------------------------------------------------------------------
for _, _m in ipairs({ "isArray", "from", "of" }) do
  _ljs_set_desc(Array, _m, {
    value = rawget(Array, _m),
    writable = true,
    enumerable = false,
    configurable = true,
  })
end
