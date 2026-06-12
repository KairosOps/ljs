local function _ljs_fn(fn, name, len)
  local _name = name or ""
  local _len = len or 0
  local t = setmetatable({}, {
    __call = function(_, ...)
      return fn(nil, ...)
    end,
    __index = function(self, k)
      if k == "name" then
        return _name
      end
      if k == "length" then
        return _len
      end
      return _ljs_function_prototype[k]
    end,
    __newindex = function(self, k, v)
      if k == "name" or k == "length" then
        return
      end
      rawset(self, k, v)
    end,
    __ljs_proto = _ljs_function_prototype,
  })
  rawset(t, "_ljs_raw", fn)
  _ljs_set_desc(t, "name", { value = _name, writable = false, enumerable = false, configurable = true })
  _ljs_set_desc(t, "length", { value = _len, writable = false, enumerable = false, configurable = true })
  return t
end

local function _ljs_arrow_fn(fn, name, len)
  local _name = name or ""
  local _len = len or 0
  local t = setmetatable({}, {
    __call = function(_, ...)
      return fn(nil, ...)
    end,
    __index = function(self, k)
      if k == "caller" or k == "arguments" then
        _ljs_type_error(
          "'caller' and 'arguments' are restricted function properties that cannot be accessed in this context"
        )
      end
      if k == "name" then
        return _name
      end
      if k == "length" then
        return _len
      end
      return _ljs_function_prototype[k]
    end,
    __newindex = function(self, k, v)
      if k == "caller" or k == "arguments" then
        _ljs_type_error(
          "'caller' and 'arguments' are restricted function properties that cannot be accessed in this context"
        )
      end
      if k == "name" or k == "length" then
        return
      end
      rawset(self, k, v)
    end,
    __ljs_proto = _ljs_function_prototype,
  })
  rawset(t, "_ljs_raw", fn)
  _ljs_set_desc(t, "name", { value = _name, writable = false, enumerable = false, configurable = true })
  _ljs_set_desc(t, "length", { value = _len, writable = false, enumerable = false, configurable = true })
  return t
end

local function _ljs_ctor(fn, name, len)
  local ctor = _ljs_fn(fn, name, len)
  ctor.prototype = setmetatable({ constructor = ctor }, { __index = _ljs_object_prototype })
  return ctor
end
