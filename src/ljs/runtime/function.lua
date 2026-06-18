-- Function.prototype: call, apply, toString. Wires _ljs_function_prototype into
-- the Object.prototype chain via __index so functions inherit Object methods too.
-- Function constructor parses/transpiles a dynamic function body per ECMA-262 §20.2.1.1.
_ljs_function_prototype.call = _ljs_fn(function(_ljs_this, thisArg, ...)
  local raw = rawget(_ljs_this, "_ljs_raw")
  if raw then
    return raw(thisArg, ...)
  end
  return _ljs_this(thisArg, ...)
end, "call", 1)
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
end, "apply", 2)
-- toString: returns native-code representation matching Node.js behavior for
-- built-in functions. All ljs functions are Lua-native, so source text is
-- unavailable.
_ljs_function_prototype.toString = _ljs_fn(function(_ljs_this)
  return "function () { [native code] }"
end, "toString", 0)
_ljs_function_prototype.bind = _ljs_fn(function(_ljs_this, thisArg, ...)
  if not _ljs_is_function(_ljs_this) then
    _ljs_type_error(_ljs_value_repr(_ljs_this) .. " is not a function")
  end
  local target = _ljs_this
  local boundArgs = { ... }
  local boundArgsCount = select("#", ...)
  local targetName = target.name or ""
  local boundName = "bound " .. targetName
  local targetLen = target.length
  local boundLen = 0
  if type(targetLen) == "number" and targetLen >= 0 then
    boundLen = math.max(math.floor(targetLen) - boundArgsCount, 0)
  end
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
  end, boundName, boundLen)
  rawset(boundFn, "_ljs_bound_target", target)
  rawset(boundFn, "_ljs_bound_args", boundArgs)
  rawset(boundFn, "_ljs_bound_args_count", boundArgsCount)
  rawset(boundFn, "_ljs_bound_this", thisArg)
  return boundFn
end, "bind", 1)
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
_ljs_set_desc(_ljs_function_prototype, "name", { value = "", writable = false, enumerable = false, configurable = true })
_ljs_set_desc(_ljs_function_prototype, "length", { value = 0, writable = false, enumerable = false, configurable = true })

-- ---------------------------------------------------------------------------
-- Property descriptors for Function.prototype method slots.
-- Per ES spec §20.2.3 + §18 (built-in objects rule), each method is a
-- non-enumerable, writable, configurable data property of Function.prototype.
-- The raw value stays in the table for direct lookup; the descriptor makes
-- Object.getOwnPropertyDescriptor / Object.keys report correct attributes.
-- ---------------------------------------------------------------------------
for _, _m in ipairs({ "call", "apply", "bind", "toString" }) do
  _ljs_set_desc(_ljs_function_prototype, _m, {
    value = rawget(_ljs_function_prototype, _m),
    writable = true,
    enumerable = false,
    configurable = true,
  })
end

local _ljs_dynamic_env
local _ljs_populate_dynamic_env
local Function
Function = _ljs_ctor(function(_ljs_this, ...)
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
  local _, perr = parser.parse_formal_parameters(params_str)
  if not _ then
    error(SyntaxError(tostring(perr)), 0)
  end
  local _, berr = parser.parse_function_body(body_str)
  if not _ then
    error(SyntaxError(tostring(berr)), 0)
  end
  local ast, err = parser.parse(source)
  if not ast then
    error(SyntaxError(tostring(err)), 0)
  end
  local transpile = require("ljs.transpile")
  local emit_ok, lua_code_or_err = pcall(transpile.emit, ast)
  if not emit_ok then
    error(SyntaxError(tostring(lua_code_or_err)), 0)
  end
  local lua_code = lua_code_or_err
  if not _ljs_dynamic_env then
    _ljs_dynamic_env = _ljs_populate_dynamic_env()
  end
  local fn, load_err = load(lua_code, "anonymous", "t", _ljs_dynamic_env)
  if not fn then
    error(SyntaxError(tostring(load_err)), 0)
  end
  return fn()
end, "Function", 1)
Function.prototype = _ljs_function_prototype
_ljs_function_prototype.constructor = Function
