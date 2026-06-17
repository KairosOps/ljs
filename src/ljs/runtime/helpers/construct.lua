local function _ljs_new(ctor, ...)
  if not _ljs_is_constructor(ctor) then
    _ljs_type_error(_ljs_value_repr(ctor) .. " is not a constructor")
  end
  local bound_target = rawget(ctor, "_ljs_bound_target")
  if bound_target then
    local _unpack = unpack or table.unpack
    local bound_args = rawget(ctor, "_ljs_bound_args") or {}
    local bound_args_count = rawget(ctor, "_ljs_bound_args_count") or 0
    local all_args = {}
    for i = 1, bound_args_count do
      all_args[#all_args + 1] = bound_args[i]
    end
    for i = 1, select("#", ...) do
      all_args[#all_args + 1] = select(i, ...)
    end
    return _ljs_new(bound_target, _unpack(all_args))
  end
  local proto = ctor.prototype
  local instance = setmetatable({}, { __index = proto })
  local raw = rawget(ctor, "_ljs_raw")
  local result
  if raw then
    result = raw(instance, ...)
  else
    result = ctor(instance, ...)
  end
  if type(result) == "table" and not _ljs_is_undef(result) and result ~= _ljs_null then
    return result
  end
  return instance
end

local function _ljs_arr_lit(...)
  local _t = _ljs_new(Array)
  local _n = select("#", ...)
  for _i = 1, _n do
    rawset(_t, _i, select(_i, ...))
  end
  rawset(_t, "_ljs_len", _n)
  return _t
end
