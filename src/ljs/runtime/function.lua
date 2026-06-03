-- Function.prototype: call, apply, toString. Wires _ljs_function_prototype into
-- the Object.prototype chain via __index so functions inherit Object methods too.
-- Function constructor parses/transpiles a dynamic function body per ECMA-262 §20.2.1.1.
_ljs_function_prototype.call = _ljs_fn(function(_ljs_this, thisArg, ...)
  local raw = rawget(_ljs_this, "_ljs_raw")
  if raw then
    return raw(thisArg, ...)
  end
  return _ljs_this(thisArg, ...)
end)
-- apply: uses args.length (not #args) because ljs arrays store length explicitly.
-- Falls back to no-args if args is nil.
_ljs_function_prototype.apply = _ljs_fn(function(_ljs_this, thisArg, args)
  local raw = rawget(_ljs_this, "_ljs_raw")
  if args == nil or args == _ljs_null or _ljs_is_undef(args) then
    if raw then
      return raw(thisArg)
    end
    return _ljs_this(thisArg)
  end
  local _unpack = unpack or table.unpack
  if raw then
    return raw(thisArg, _unpack(args, 1, args.length))
  end
  return _ljs_this(thisArg, _unpack(args, 1, args.length))
end)
-- toString: returns native-code representation matching Node.js behavior for
-- built-in functions. All ljs functions are Lua-native, so source text is
-- unavailable.
_ljs_function_prototype.toString = _ljs_fn(function(_ljs_this)
  return "function () { [native code] }"
end)
_ljs_function_prototype.bind = _ljs_fn(function(_ljs_this, thisArg, ...)
  if not _ljs_is_function(_ljs_this) then
    _ljs_type_error(_ljs_value_repr(_ljs_this) .. " is not a function")
  end
  local target = _ljs_this
  local boundArgs = { ... }
  local boundArgsCount = select("#", ...)
  local targetName = target.name or ""
  local boundName = "bound " .. targetName
  local boundFn = _ljs_fn(function(_, ...)
    local _unpack = unpack or table.unpack
    local args = {}
    for i = 1, boundArgsCount do
      args[#args + 1] = boundArgs[i]
    end
    for i = 1, select("#", ...) do
      args[#args + 1] = select(i, ...)
    end
    local raw = rawget(target, "_ljs_raw")
    if raw then
      return raw(thisArg, _unpack(args))
    end
    return target(thisArg, _unpack(args))
  end, boundName)
  local targetLen = target.length
  if type(targetLen) == "number" and targetLen >= 0 then
    rawset(boundFn, "length", math.max(math.floor(targetLen) - boundArgsCount, 0))
  else
    rawset(boundFn, "length", 0)
  end
  rawset(boundFn, "_ljs_bound_target", target)
  rawset(boundFn, "_ljs_bound_args", boundArgs)
  rawset(boundFn, "_ljs_bound_args_count", boundArgsCount)
  rawset(boundFn, "_ljs_bound_this", thisArg)
  return boundFn
end)
setmetatable(_ljs_function_prototype, {
  __call = function() end,
  __index = function(self, k)
    if k == "name" then
      return ""
    end
    if k == "length" then
      return 0
    end
    return _ljs_object_prototype[k]
  end,
  __newindex = function(self, k, v)
    if k == "name" or k == "length" then
      return
    end
    rawset(self, k, v)
  end,
  __ljs_proto = _ljs_object_prototype,
})

local _ljs_dynamic_env
local Function = _ljs_ctor(function(_ljs_this, ...)
  local args = { ... }
  local n = select("#", ...)
  local body_str = ""
  local params_str = ""
  if n >= 2 then
    body_str = _ljs_tostring(args[n])
    local parts = {}
    for i = 1, n - 1 do
      parts[#parts + 1] = _ljs_tostring(args[i])
    end
    params_str = table.concat(parts, ",")
  elseif n == 1 then
    body_str = _ljs_tostring(args[1])
  end
  local source = "return function anonymous(" .. params_str .. ") { " .. body_str .. " }"
  local parser = require("ljs.parser")
  local ast, err = parser.parse(source)
  if not ast then
    error(SyntaxError(tostring(err)), 0)
  end
  local transpile = require("ljs.transpile")
  local lua_code = transpile.emit(ast)
  if not _ljs_dynamic_env then
    _ljs_dynamic_env = setmetatable({
      _ljs_undefined = _ljs_undefined,
      _ljs_null = _ljs_null,
      _ljs_arrow_this = _ljs_arrow_this,
      _ljs_object_prototype = _ljs_object_prototype,
      _ljs_function_prototype = _ljs_function_prototype,
      _ljs_is_undef = _ljs_is_undef,
      _ljs_is_nilish = _ljs_is_nilish,
      _ljs_type_error = _ljs_type_error,
      _ljs_range_error = _ljs_range_error,
      _ljs_require_object_coercible = _ljs_require_object_coercible,
      _ljs_to_primitive = _ljs_to_primitive,
      _ljs_to_number = _ljs_to_number,
      _ljs_to_int32 = _ljs_to_int32,
      _ljs_to_float = _ljs_to_float,
      _ljs_neg = _ljs_neg,
      _ljs_to_boolean = _ljs_to_boolean,
      _ljs_fn = _ljs_fn,
      _ljs_to_object = _ljs_to_object,
      _ljs_iter_string = _ljs_iter_string,
      _ljs_tostring = _ljs_tostring,
      _ljs_add = _ljs_add,
      _ljs_sub = _ljs_sub,
      _ljs_mul = _ljs_mul,
      _ljs_div = _ljs_div,
      _ljs_pow = _ljs_pow,
      _ljs_bnot = _ljs_bnot,
      _ljs_band = _ljs_band,
      _ljs_bor = _ljs_bor,
      _ljs_bxor = _ljs_bxor,
      _ljs_shl = _ljs_shl,
      _ljs_shr = _ljs_shr,
      _ljs_usr = _ljs_usr,
      _ljs_mod = _ljs_mod,
      _ljs_typeof = _ljs_typeof,
      _ljs_is_function = _ljs_is_function,
      _ljs_is_constructor = _ljs_is_constructor,
      _ljs_value_repr = _ljs_value_repr,
      _ljs_call = _ljs_call,
      _ljs_call_member = _ljs_call_member,
      _ljs_get_proto = _ljs_get_proto,
      _ljs_set_proto = _ljs_set_proto,
      _ljs_object = _ljs_object,
      _ljs_object_create = _ljs_object_create,
      _ljs_ctor = _ljs_ctor,
      _ljs_new = _ljs_new,
      _ljs_arr_lit = _ljs_arr_lit,
      _ljs_arguments = _ljs_arguments,
      _ljs_call_this = _ljs_call_this,
      _ljs_instanceof = _ljs_instanceof,
      _ljs_for_in_keys = _ljs_for_in_keys,
      _ljs_str_to_num = _ljs_str_to_num,
      _ljs_super_call = _ljs_super_call,
      _ljs_spread_build = _ljs_spread_build,
      _ljs_unpack = _ljs_unpack,
      _ljs_rest = _ljs_rest,
      _ljs_eq = _ljs_eq,
      _ljs_strict_eq = _ljs_strict_eq,
      _ljs_lt = _ljs_lt,
      _ljs_gt = _ljs_gt,
      _ljs_le = _ljs_le,
      _ljs_ge = _ljs_ge,
      _ljs_has_property = _ljs_has_property,
      _ljs_index = _ljs_index,
      TypeError = TypeError,
      RangeError = RangeError,
      SyntaxError = SyntaxError,
      ReferenceError = ReferenceError,
      EvalError = EvalError,
      URIError = URIError,
      Math = Math,
      console = console,
      JSON = JSON,
      Object = Object,
      Function = Function,
      Array = Array,
      Number = Number,
      String = String,
      Boolean = Boolean,
      Error = Error,
      parseFloat = parseFloat,
      parseInt = parseInt,
      isNaN = isNaN,
      isFinite = isFinite,
      NaN = NaN,
      Infinity = Infinity,
      undefined = _ljs_undefined,
      null = _ljs_null,
    }, { __index = _G })
  end
  local fn, load_err = load(lua_code, "anonymous", "t", _ljs_dynamic_env)
  if not fn then
    error(SyntaxError(tostring(load_err)), 0)
  end
  return fn()
end, "Function", 1)
Function.prototype = _ljs_function_prototype
