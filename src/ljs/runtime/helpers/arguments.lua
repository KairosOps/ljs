local function _ljs_make_args(...)
  local args = _ljs_object({})
  local n = select("#", ...)
  for i = 1, n do
    local val = select(i, ...)
    args[i] = val
    _ljs_set_desc(args, i, {
      value = val,
      writable = true,
      enumerable = true,
      configurable = true,
    })
  end
  _ljs_set_desc(args, "length", {
    value = n,
    writable = true,
    enumerable = false,
    configurable = true,
  })
  return args
end

local function _ljs_arguments(callee, ...)
  local args = _ljs_make_args(...)
  _ljs_set_desc(args, "callee", {
    value = callee,
    writable = true,
    enumerable = false,
    configurable = true,
  })
  _ljs_install_descriptor_hooks(args)
  return args
end

local function _ljs_arguments_strict(...)
  local args = _ljs_make_args(...)
  _ljs_set_desc(args, "callee", {
    get = function()
      _ljs_type_error(
        "'caller', 'callee', and 'arguments' properties may not be accessed on strict mode functions or the arguments objects for calls to them"
      )
    end,
    set = function()
      _ljs_type_error(
        "'caller', 'callee', and 'arguments' properties may not be accessed on strict mode functions or the arguments objects for calls to them"
      )
    end,
    enumerable = false,
    configurable = false,
  })
  _ljs_install_descriptor_hooks(args)
  return args
end

local function _ljs_spread_build(...)
  local result = {}
  result.n = 0
  local nargs = select("#", ...)
  local i = 1
  while i <= nargs do
    local val = select(i, ...)
    local is_spread = select(i + 1, ...)
    if is_spread then
      if _ljs_is_nilish(val) then
        _ljs_type_error("val is not iterable")
      end
      local vt = type(val)
      if vt == "string" then
        for j = 1, #val do
          result.n = result.n + 1
          result[result.n] = val:sub(j, j)
        end
      else
        for j = 1, val.length do
          result.n = result.n + 1
          result[result.n] = val[j]
        end
      end
    else
      result.n = result.n + 1
      result[result.n] = val
    end
    i = i + 2
  end
  return result
end

local function _ljs_unpack(arr)
  return table.unpack(arr, 1, arr.n)
end

local function _ljs_rest(obj, excluded)
  local result = {}
  for k, v in pairs(obj) do
    local skip = false
    for _, e in ipairs(excluded) do
      if k == e then
        skip = true
        break
      end
    end
    if not skip then
      result[k] = v
    end
  end
  return setmetatable(result, { __index = _ljs_object_prototype })
end

local function _ljs_object_spread(target, source)
  if _ljs_is_nilish(source) then
    return target
  end
  if type(source) == "string" then
    for i = 1, #source do
      rawset(target, i, source:sub(i, i))
    end
    return target
  end
  if type(source) ~= "table" then
    return target -- primitives (number, boolean, etc.) have no own enumerable properties
  end
  for k, v in pairs(source) do
    if type(k) == "string" then
      local descs = _ljs_prop_descs[source]
      if not descs or not descs[k] or descs[k].enumerable ~= false then
        rawset(target, k, v)
      end
    end
  end
  return target
end
