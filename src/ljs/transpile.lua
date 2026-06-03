--- Transpiler: AST → Lua source via codegen.
-- Depends on `ljs.codegen` for all Lua syntax construction; never concatenates
-- raw Lua keywords/operators itself. Depends on `ljs.parser` only via the
-- public API (`M.transpile_source`).
--
-- Architecture:
--   JS source → [Parser] → AST → [this module] → cg.* calls → [Codegen] → Lua source
--
-- The transpiler decides WHAT to emit based on the AST node type.
-- Codegen decides HOW to format it as Lua source text.
-- See docs/ARCHITECTURE.md § "Transpiler boundary rule" for the full contract.
--
-- Key design decisions:
--   - All JS functions receive a hidden `_ljs_this` first parameter (JS-ABI).
--   - `this` compiles to `_ljs_arrow_this`, which is saved from `_ljs_this`
--     (regular functions) or captured via closure (arrow functions).
--   - `goto`/`labels` are used for `continue` (Lua has no `continue` keyword).
--   - `switch` is lowered to chained `if/elseif` wrapped in a single-iteration
--     `for` loop so `break` exits the switch without leaving the enclosing loop.
--   - `try/catch/finally` is lowered to `pcall` with manual rethrow for
--     finally-only blocks.
--   - Expression-context constructs that need statements (ternary, ++/--) are
--     wrapped in IIFEs; statement-context versions avoid the IIFE overhead.
local M = {}

local cg = require("ljs.codegen")
local ast = require("ljs.ast")

local LUA_RESERVED = cg.LUA_RESERVED

--- Read a runtime template file from the runtime/ directory.
-- Uses debug.getinfo to resolve the path relative to this source file,
-- so it works regardless of the working directory.
-- @param name (string) Runtime file name without extension (e.g. "proto", "object")
-- @return (string) File content with trailing newline
-- @error "cannot open runtime file: <path>" if the file doesn't exist
local function read_runtime(name)
  local info = debug.getinfo(1, "S")
  local dir = info.source:gsub("^@", ""):match("^(.*/)")
  local path = dir .. "runtime/" .. name .. ".lua"
  local f = io.open(path, "r")
  if not f then
    error("cannot open runtime file: " .. path)
  end
  local content = f:read("*a")
  f:close()
  return content .. "\n"
end

-- ============================================================================
-- Runtime helpers (emitted unconditionally in every preamble).
-- These are the JS-ABI runtime functions that support operator semantics,
-- prototype chains, and constructor mechanics. All 46 are always emitted
-- regardless of whether the source code uses them — no tree-shaking pass.
-- See docs/ARCHITECTURE.md § "Runtime call ABI" and "Constructors".
-- ============================================================================

local HELPERS = {}

HELPERS._ljs_is_undef = [[local function _ljs_is_undef(x)
  return x == nil or x == _ljs_undefined
end]]

HELPERS._ljs_is_nilish = [[local function _ljs_is_nilish(x)
  return x == nil or x == _ljs_null or x == _ljs_undefined
end]]

HELPERS._ljs_require_object_coercible = [[local function _ljs_require_object_coercible(v)
  if _ljs_is_nilish(v) then
    local desc = _ljs_is_undef(v) and "undefined" or "null"
    _ljs_type_error("Cannot destructure property of " .. desc)
  end
end]]

HELPERS._ljs_to_int32 = [[local function _ljs_to_int32(x)
  x = _ljs_to_number(x)
  if x ~= x then return 0 end
  x = math.floor(x) % 0x100000000
  if x >= 0x80000000 then x = x - 0x100000000 end
  return x
end]]

HELPERS._ljs_to_number = [[local function _ljs_to_number(x)
  if x == _ljs_null then
    return 0
  end
  if _ljs_is_undef(x) then
    return 0 / 0
  end
  local tx = type(x)
  if tx == "boolean" then
    return x and 1 or 0
  end
  if tx == "number" then
    return x
  end
  if tx == "string" then
    local t = x:match("^%s*(.-)%s*$")
    if t == "" then
      return 0
    end
    if t == "Infinity" or t == "+Infinity" then
      return math.huge
    end
    if t == "-Infinity" then
      return -math.huge
    end
    local s, p = t:match("^([+-]?)(0[bBoOxX])")
    if p then
      if s ~= "" then return 0 / 0 end
      local lo = p:lower()
      local digits = t:sub(3)
      if digits == "" then return 0 / 0 end
      if lo == "0x" then
        if not digits:match("^%x+$") then return 0 / 0 end
        return tonumber(t)
      elseif lo == "0o" then
        if not digits:match("^[0-7]+$") then return 0 / 0 end
        return tonumber(digits, 8)
      else
        if not digits:match("^[01]+$") then return 0 / 0 end
        return tonumber(digits, 2)
      end
    end
    local n = tonumber(t)
    if n then
      if n == 0 and t:match("^%-") then
        return -1 / math.huge
      end
      return n
    end
    return 0 / 0
  end
  if tx == "table" then
    return _ljs_to_number(_ljs_to_primitive(x))
  end
  return 0 / 0
end]]

HELPERS._ljs_neg = [[local function _ljs_neg(x)
  x = _ljs_to_number(x)
  if x == 0 then
    if 1/x == math.huge then return -0.0 end
    return 0.0
  end
  return -x
end]]

HELPERS._ljs_to_float = [[local function _ljs_to_float(x)
  if math.type(x) == "integer" then return x * 1.0 end
  return x
end]]

HELPERS._ljs_to_boolean = [[local function _ljs_to_boolean(x)
  if _ljs_is_nilish(x) then
    return false
  end
  if type(x) == "boolean" then
    return x
  end
  if type(x) == "number" then
    return x ~= 0 and x == x
  end
  if type(x) == "string" then
    return #x > 0
  end
  return true
end]]

HELPERS._ljs_tostring = [[local function _ljs_tostring(x)
  if x == _ljs_null then return "null"
  elseif _ljs_is_undef(x) then return "undefined"
  elseif type(x) == "number" then
    return _ljs_number_to_string(x)
  elseif type(x) == "table" then
    return _ljs_tostring(_ljs_to_primitive(x))
  else return tostring(x) end
end]]

HELPERS._ljs_add = [[local function _ljs_add(a, b)
  if type(a) == "table" and a ~= _ljs_null and not _ljs_is_undef(a) then
    a = _ljs_to_primitive(a)
  end
  if type(b) == "table" and b ~= _ljs_null and not _ljs_is_undef(b) then
    b = _ljs_to_primitive(b)
  end
  if type(a) == "string" or type(b) == "string" then
    return _ljs_tostring(a) .. _ljs_tostring(b)
  end
  return _ljs_to_float(_ljs_to_number(a)) + _ljs_to_float(_ljs_to_number(b))
end]]

HELPERS._ljs_sub = [[local function _ljs_sub(a, b)
  return _ljs_to_float(_ljs_to_number(a)) - _ljs_to_float(_ljs_to_number(b))
end]]

HELPERS._ljs_mul = [[local function _ljs_mul(a, b)
  return _ljs_to_float(_ljs_to_number(a)) * _ljs_to_float(_ljs_to_number(b))
end]]

HELPERS._ljs_div = [[local function _ljs_div(a, b)
  return _ljs_to_number(a) / _ljs_to_number(b)
end]]

HELPERS._ljs_pow = [[local function _ljs_pow(a, b)
  a = _ljs_to_number(a)
  b = _ljs_to_number(b)
  if b ~= b then return 0 / 0 end
  if (a == 1 or a == -1) and (b == math.huge or b == -math.huge) then return 0 / 0 end
  return a ^ b
end]]

HELPERS._ljs_bnot = [[local function _ljs_bnot(x)
  return -_ljs_to_int32(x) - 1
end]]

HELPERS._ljs_band = [[local function _ljs_band(a, b)
  a = math.floor(_ljs_to_number(a)) % 0x100000000
  b = math.floor(_ljs_to_number(b)) % 0x100000000
  local r, m = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then r = r + m end
    a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
  end
  return _ljs_to_int32(r)
end]]

HELPERS._ljs_bor = [[local function _ljs_bor(a, b)
  a = math.floor(_ljs_to_number(a)) % 0x100000000
  b = math.floor(_ljs_to_number(b)) % 0x100000000
  local r, m = 0, 1
  while a > 0 or b > 0 do
    if a % 2 == 1 or b % 2 == 1 then r = r + m end
    a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
  end
  return _ljs_to_int32(r)
end]]

HELPERS._ljs_bxor = [[local function _ljs_bxor(a, b)
  local an = _ljs_to_number(a)
  if an ~= an then an = 0 else an = math.floor(an) % 0x100000000 end
  a = an
  local bn = _ljs_to_number(b)
  if bn ~= bn then bn = 0 else bn = math.floor(bn) % 0x100000000 end
  b = bn
  local r, m = 0, 1
  while a > 0 or b > 0 do
    if a % 2 ~= b % 2 then r = r + m end
    a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
  end
  return _ljs_to_int32(r)
end]]

HELPERS._ljs_shl = [[local function _ljs_shl(a, b)
  a = _ljs_to_int32(a)
  local bn = _ljs_to_number(b)
  if bn ~= bn then return a end
  b = math.floor(bn) % 32
  if b == 0 then return a end
  return _ljs_to_int32(a * 2^b)
end]]

HELPERS._ljs_shr = [[local function _ljs_shr(a, b)
  a = _ljs_to_int32(a)
  local bn = _ljs_to_number(b)
  if bn ~= bn then return a end
  b = math.floor(bn) % 32
  if b == 0 then return a end
  return math.floor(a / 2^b)
end]]

HELPERS._ljs_usr = [[local function _ljs_usr(a, b)
  local an = _ljs_to_number(a)
  if an ~= an then an = 0 else an = math.floor(an) % 0x100000000 end
  a = an
  local bn = _ljs_to_number(b)
  if bn ~= bn then b = 0 else b = math.floor(bn) % 32 end
  if b == 0 then return a end
  return math.floor(a / 2^b)
end]]

HELPERS._ljs_mod = [[local function _ljs_mod(n, d)
  if n ~= n or d ~= d then return 0/0 end
  if n == math.huge or n == -math.huge then return 0/0 end
  if d == math.huge or d == -math.huge then return n end
  if d == 0 then return 0/0 end
  if n == 0 then return n end
  local q = n / d
  local t = q >= 0 and math.floor(q) or math.ceil(q)
  local r = n - t * d
  if r == 0 and 1/n < 0 then return -0.0 end
  return r
end]]

HELPERS._ljs_index = [[local function _ljs_index(k)
  if type(k) == "string" then
    local n = tonumber(k)
    if n and math.floor(n) == n and n >= 0 and tostring(n) == k then
      return n + 1
    end
    return k
  end
  if type(k) == "number" then
    if math.floor(k) == k and k >= 0 then
      return k + 1
    end
    return _ljs_tostring(k)
  end
  return k
end]]

-- typeof per §13.5.3: nil (undefined) → "undefined", _ljs_null → "object".
HELPERS._ljs_typeof = [[local function _ljs_typeof(x)
  if _ljs_is_undef(x) then return "undefined"
  elseif x == _ljs_null then return "object"
  elseif type(x) == "table" then
    local mt = getmetatable(x)
    if mt and mt.__call then return "function" end
    return "object"
  else return type(x) end
end]]

-- Check if a value can be called as a function (has [[Call]] internal method).
-- Returns true if value is a function or table with _ljs_raw or __call metamethod.
HELPERS._ljs_is_function = [[local function _ljs_is_function(x)
  if type(x) == "function" then return true end
  if type(x) == "table" then
    local raw = rawget(x, "_ljs_raw")
    if raw then return true end
    local mt = getmetatable(x)
    if mt and mt.__call then return true end
  end
  return false
end]]

-- Check if a value can be used as a constructor (has [[Construct]] internal method).
-- In our implementation, constructors are wrapped by _ljs_ctor and have .prototype.
-- Bound functions are constructors if their target is a constructor.
HELPERS._ljs_is_constructor = [[local function _ljs_is_constructor(x)
  if type(x) == "table" then
    local raw = rawget(x, "_ljs_raw")
    if raw then
      if rawget(x, "prototype") then return true end
      local bound_target = rawget(x, "_ljs_bound_target")
      if bound_target then return _ljs_is_constructor(bound_target) end
    end
  end
  return false
end]]

-- Get a string representation of a value for error messages (similar to Node.js).
-- Returns a representation suitable for use in "X is not a function" style errors.
HELPERS._ljs_value_repr = [[local function _ljs_value_repr(x)
  if _ljs_is_undef(x) then return "undefined"
  elseif x == _ljs_null then return "null"
  elseif type(x) == "number" then
    if x ~= x then return "NaN" end
    if x == math.huge then return "Infinity" end
    if x == -math.huge then return "-Infinity" end
    return tostring(x)
  elseif type(x) == "string" then
    return string.format("%q", x)
  elseif type(x) == "boolean" then
    return tostring(x)
  elseif type(x) == "table" then
    local raw = rawget(x, "_ljs_raw")
    if raw then return "[Function]" end
    return "{(intermediate value)}"
  else
    return tostring(x)
  end
end]]

-- Direct call: f(a,b) → _ljs_call(f,a,b). Passes nil as _ljs_this (no receiver).
-- Throws TypeError if fn is not callable.
HELPERS._ljs_type_error = [[local function _ljs_type_error(msg)
  error(setmetatable({ message = msg }, { __index = TypeError.prototype }), 0)
end]]

HELPERS._ljs_range_error = [[local function _ljs_range_error(msg)
  error(setmetatable({ message = msg }, { __index = RangeError.prototype }), 0)
end]]

HELPERS._ljs_for_in_keys = [[local function _ljs_for_in_keys(obj)
  local keys = {}
  if type(obj) == "string" then
    local len = #obj
    for i = 1, len do
      keys[i] = tostring(i - 1)
    end
    return keys
  end
  if type(obj) ~= "table" then
    return keys
  end
  if _ljs_instanceof(obj, Array) then
    local len = obj.length or 0
    for i = 1, len do
      if rawget(obj, i) ~= nil then
        keys[#keys + 1] = tostring(i - 1)
      end
    end
  else
    local data = rawget(obj, "_ljs_string_data")
    if type(data) == "string" then
      local mt = getmetatable(obj)
      if mt and (mt.__index == _ljs_string_box_index or mt.__index == _ljs_string_prototype) then
        local len = #data
        for i = 1, len do
          keys[#keys + 1] = tostring(i - 1)
        end
        local descs = _ljs_prop_descs[obj]
        for k in pairs(obj) do
          if type(k) == "string" and k ~= "_ljs_string_data" then
            local d = descs and descs[k]
            if not (d and d.enumerable == false) then
              keys[#keys + 1] = k
            end
          end
        end
        return keys
      end
    end
    local descs = _ljs_prop_descs[obj]
    for k in pairs(obj) do
      if type(k) == "string" then
        local d = descs and descs[k]
        if not (d and d.enumerable == false) then
          keys[#keys + 1] = k
        end
      end
    end
  end
  return keys
end]]

HELPERS._ljs_call = [[local function _ljs_call(fn, ...)
  if not _ljs_is_function(fn) then
    _ljs_type_error(_ljs_value_repr(fn) .. " is not a function")
  end
  if type(fn) == "table" then
    local raw = rawget(fn, "_ljs_raw")
    if raw then return raw(nil, ...) end
  end
  return fn(nil, ...)
end]]

-- ES2026 §7.1.19 ToObject: boxes primitives into wrapper objects for property access.
HELPERS._ljs_to_object = [[local function _ljs_to_object(obj)
  local t = type(obj)
  if t == "number" then
    return setmetatable({ _ljs_number_data = obj }, { __index = _ljs_number_prototype })
  end
  if t == "string" then
    return setmetatable({ _ljs_string_data = obj }, { __index = _ljs_string_box_index or _ljs_string_prototype })
  end
  if t == "boolean" then
    return setmetatable({ _ljs_boolean_data = obj }, { __index = _ljs_boolean_prototype })
  end
  return obj
end]]

HELPERS._ljs_iter_string = [[local function _ljs_iter_string(obj)
  if type(obj) ~= "string" then
    return _ljs_to_object(obj)
  end
  local cps = {}
  local i = 1
  while i <= #obj do
    local b = obj:byte(i)
    local len = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
    cps[#cps + 1] = obj:sub(i, i + len - 1)
    i = i + len
  end
  cps.length = #cps
  return cps
end]]

-- Method call: obj.m(a,b) → _ljs_call_member(obj,"m",a,b). Passes obj as _ljs_this.
-- Throws TypeError on null/undefined per RequireObjectCoercible (§7.2.1).
-- Boxes primitives via _ljs_to_object before property lookup.
-- Throws TypeError if method is not callable.
HELPERS._ljs_call_member = [[local function _ljs_call_member(obj, key, ...)
  if _ljs_is_nilish(obj) then
    local desc = _ljs_is_undef(obj) and "undefined" or "null"
    _ljs_type_error("Cannot read properties of " .. desc .. " (reading '" .. tostring(key) .. "')")
  end
  local boxed = _ljs_to_object(obj)
  local method = boxed[key]
  if not _ljs_is_function(method) then
    _ljs_type_error(_ljs_value_repr(method) .. " is not a function")
  end
  if type(method) == "table" then
    local raw = rawget(method, "_ljs_raw")
    if raw then return raw(boxed, ...) end
  end
  return method(boxed, ...)
end]]

HELPERS._ljs_get_proto = [[local function _ljs_get_proto(obj)
  if type(obj) ~= "table" then return _ljs_undefined end
  local mt = getmetatable(obj)
  if mt == nil then return _ljs_null end
  local proto = mt.__index
  if proto == _ljs_string_box_index then
    return _ljs_string_prototype
  end
  if type(proto) ~= "table" then
    proto = mt.__ljs_proto
  end
  if type(proto) ~= "table" then return _ljs_null end
  return proto
end]]

HELPERS._ljs_set_proto = [[local function _ljs_set_proto(obj, value)
  if type(obj) ~= "table" then return value end
  local mt = getmetatable(obj)
  if mt == nil then return value end
  rawset(mt, "__ljs_proto", nil)
  if value == _ljs_null then
    rawset(mt, "__index", function(t, k) return _ljs_undefined end)
  elseif type(value) == "table" and not _ljs_is_undef(value) then
    rawset(mt, "__index", value)
  end
  return value
end]]

-- Wraps a table with Object.prototype as __index. Used for all object literals.
HELPERS._ljs_object = [[local function _ljs_object(t)
  return setmetatable(t, { __index = _ljs_object_prototype })
end]]

HELPERS._ljs_object_create = [[local function _ljs_object_create(_ljs_this, proto)
  if proto == nil or proto == _ljs_null then
    return setmetatable({}, { __index = function(t, k) return _ljs_undefined end })
  end
  return setmetatable({}, {__index = proto})
end]]

-- Wraps a plain Lua function as a callable table with Function.prototype chain.
-- Used for arrow functions and method shorthand — no .prototype property.
HELPERS._ljs_fn = [[local function _ljs_fn(fn, name, len)
  local _name = name or ""
  local _len = len or 0
  local t = setmetatable({}, {
    __call = function(_, ...)
      return fn(nil, ...)
    end,
    __index = function(self, k)
      if k == "name" then return _name end
      if k == "length" then return _len end
      return _ljs_function_prototype[k]
    end,
    __newindex = function(self, k, v)
      if k == "name" then return end
      if k == "length" then return end
      rawset(self, k, v)
    end,
    __ljs_proto = _ljs_function_prototype,
  })
  rawset(t, "_ljs_raw", fn)
  return t
end]]

-- Wraps a function as a constructor: callable table + .prototype inheriting
-- from _ljs_object_prototype. Used for FunctionDeclaration, FunctionExpression,
-- and class constructors.
HELPERS._ljs_ctor = [[local function _ljs_ctor(fn, name, len)
  local ctor = _ljs_fn(fn, name, len)
  ctor.prototype = setmetatable({ constructor = ctor }, { __index = _ljs_object_prototype })
  return ctor
end]]

-- new Foo(args) → creates instance with Foo.prototype chain, calls ctor.
-- If ctor returns a table, that table is returned instead of the instance
-- (matching JS constructor return semantics).
-- For bound functions, delegates to the target constructor with prepended bound args.
-- Throws TypeError if ctor is not a constructor.
HELPERS._ljs_new = [[local function _ljs_new(ctor, ...)
  if not _ljs_is_constructor(ctor) then
    _ljs_type_error(_ljs_value_repr(ctor) .. " is not a constructor")
  end
  local bound_target = rawget(ctor, "_ljs_bound_target")
  if bound_target then
    local _unpack = unpack or table.unpack
    local bound_args = rawget(ctor, "_ljs_bound_args") or {}
    local bound_args_count = rawget(ctor, "_ljs_bound_args_count") or 0
    local all_args = {}
    for i = 1, bound_args_count do all_args[#all_args + 1] = bound_args[i] end
    for i = 1, select("#", ...) do all_args[#all_args + 1] = select(i, ...) end
    return _ljs_new(bound_target, _unpack(all_args))
  end
  local proto = ctor.prototype
  local instance = setmetatable({}, {__index = proto})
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
end]]

HELPERS._ljs_arr_lit = [[local function _ljs_arr_lit(...)
  local _t = _ljs_new(Array)
  local _n = select("#", ...)
  for _i = 1, _n do
    rawset(_t, _i, select(_i, ...))
  end
  rawset(_t, "length", _n)
  return _t
end]]

HELPERS._ljs_call_this = [[local function _ljs_call_this(fn, this_val, ...)
  if not _ljs_is_function(fn) then
    _ljs_type_error(_ljs_value_repr(fn) .. " is not a function")
  end
  if type(fn) == "table" then
    local raw = rawget(fn, "_ljs_raw")
    if raw then raw(this_val, ...); return this_val end
  end
  fn(this_val, ...)
  return this_val
end]]

HELPERS._ljs_arguments = [[local function _ljs_arguments(callee, ...)
  local args = _ljs_object({})
  local n = select("#", ...)
  for i = 1, n do
    args[i] = select(i, ...)
  end
  _ljs_set_desc(args, "length", {
    value = n, writable = true, enumerable = false, configurable = true
  })
  _ljs_set_desc(args, "callee", {
    value = callee, writable = true, enumerable = false, configurable = true
  })
  _ljs_install_descriptor_hooks(args)
  return args
end]]

HELPERS._ljs_spread_build = [[local function _ljs_spread_build(...)
  local result = {}
  result.n = 0
  local nargs = select('#', ...)
  local i = 1
  while i <= nargs do
    local val = select(i, ...)
    local is_spread = select(i + 1, ...)
    if is_spread then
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
end]]

HELPERS._ljs_unpack = [[local function _ljs_unpack(arr)
  return table.unpack(arr, 1, arr.n)
end]]

HELPERS._ljs_rest = [[local function _ljs_rest(obj, excluded)
  local result = {}
  for k, v in pairs(obj) do
    local skip = false
    for _, e in ipairs(excluded) do
      if k == e then skip = true; break end
    end
    if not skip then result[k] = v end
  end
  return setmetatable(result, { __index = _ljs_object_prototype })
end]]

HELPERS._ljs_instanceof = [[local function _ljs_instanceof(value, ctor)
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
end]]

-- super.method() → looks up proto[key] and calls with the current instance.
HELPERS._ljs_super_call = [[local function _ljs_super_call(proto, key, this_val, ...)
  local method = proto[key]
  if type(method) == "table" then
    local raw = rawget(method, "_ljs_raw")
    if raw then return raw(this_val, ...) end
  end
  return method(this_val, ...)
end]]

-- ToPrimitive per §7.1.1: OrdinaryToPrimitive with hint=number.
-- Tries valueOf first, then toString. Returns first primitive result.
-- Throws TypeError if neither returns a primitive.
-- Per §7.1.1.1 step 3.b: only calls method if IsCallable is true.
HELPERS._ljs_to_primitive = [[local function _ljs_to_primitive(obj)
  local function _callable(v)
    if type(v) == "function" then return true end
    if type(v) == "table" then
      local mt = getmetatable(v)
      return mt and mt.__call ~= nil
    end
    return false
  end
  local function _ljs_invoke(fn, this_val)
    if type(fn) == "table" then
      local raw = rawget(fn, "_ljs_raw")
      if raw then return raw(this_val) end
    end
    return fn(this_val)
  end
  local val_of = obj.valueOf
  if _callable(val_of) then
    local result = _ljs_invoke(val_of, obj)
    if type(result) ~= "table" then return result end
  end
  local to_str = obj.toString
  if _callable(to_str) then
    local result = _ljs_invoke(to_str, obj)
    if type(result) ~= "table" then return result end
  end
  _ljs_type_error("Cannot convert object to primitive value")
end]]

-- StringToNumber per §7.1.4.1: converts a JS string to a number.
-- Lua's tonumber() doesn't handle "", whitespace-only, "Infinity".
HELPERS._ljs_str_to_num = [[local function _ljs_str_to_num(s)
  local t = s:match("^%s*(.-)%s*$")
  if t == "" then return 0 end
  if t == "Infinity" or t == "+Infinity" then return math.huge end
  if t == "-Infinity" then return -math.huge end
  local s, p = t:match("^([+-]?)(0[bBoOxX])")
  if p then
    if s ~= "" then return 0 / 0 end
    local lo = p:lower()
    local digits = t:sub(3)
    if digits == "" then return 0 / 0 end
    if lo == "0x" then
      if not digits:match("^%x+$") then return 0 / 0 end
      return tonumber(t)
    elseif lo == "0o" then
      if not digits:match("^[0-7]+$") then return 0 / 0 end
      return tonumber(digits, 8)
    else
      if not digits:match("^[01]+$") then return 0 / 0 end
      return tonumber(digits, 2)
    end
  end
  return tonumber(t) or (0 / 0)
end]]

-- IsLooselyEqual per §7.2.13. Handles == operator semantics.
-- Lua representation: nil = JS undefined, _ljs_null = JS null,
-- number/string/boolean/table = JS Number/String/Boolean/Object.
-- Depends on _ljs_to_primitive and _ljs_str_to_num (must be emitted first).
HELPERS._ljs_eq = [[local function _ljs_eq(a, b)
  local a_is_null = (a == _ljs_null)
  local b_is_null = (b == _ljs_null)
  local a_is_undef = _ljs_is_undef(a)
  local b_is_undef = _ljs_is_undef(b)
  local ta = a_is_null and "null" or a_is_undef and "undefined" or type(a)
  local tb = b_is_null and "null" or b_is_undef and "undefined" or type(b)
  if ta == tb then
    if ta == "number" then
      if a ~= a or b ~= b then return false end
      return a == b
    end
    if ta == "undefined" then return true end
    return a == b
  end
  if (ta == "null" and tb == "undefined") or (ta == "undefined" and tb == "null") then
    return true
  end
  if ta == "number" and tb == "string" then
    return _ljs_eq(a, _ljs_str_to_num(b))
  end
  if ta == "string" and tb == "number" then
    return _ljs_eq(_ljs_str_to_num(a), b)
  end
  if ta == "boolean" then
    return _ljs_eq(a and 1 or 0, b)
  end
  if tb == "boolean" then
    return _ljs_eq(a, b and 1 or 0)
  end
  if (ta == "string" or ta == "number") and tb == "table" then
    return _ljs_eq(a, _ljs_to_primitive(b))
  end
  if ta == "table" and (tb == "string" or tb == "number") then
    return _ljs_eq(_ljs_to_primitive(a), b)
  end
  return false
end]]

HELPERS._ljs_strict_eq = [[local function _ljs_strict_eq(a, b)
  if a == b then return true end
  return (a == nil and b == _ljs_undefined) or (a == _ljs_undefined and b == nil)
end]]

HELPERS._ljs_lt = [[local function _ljs_lt(a, b)
  if type(a) == "string" and type(b) == "string" then
    return a < b
  end
  return _ljs_to_number(a) < _ljs_to_number(b)
end]]

HELPERS._ljs_gt = [[local function _ljs_gt(a, b)
  if type(a) == "string" and type(b) == "string" then
    return a > b
  end
  return _ljs_to_number(a) > _ljs_to_number(b)
end]]

HELPERS._ljs_le = [[local function _ljs_le(a, b)
  if type(a) == "string" and type(b) == "string" then
    return a <= b
  end
  return _ljs_to_number(a) <= _ljs_to_number(b)
end]]

HELPERS._ljs_ge = [[local function _ljs_ge(a, b)
  if type(a) == "string" and type(b) == "string" then
    return a >= b
  end
  return _ljs_to_number(a) >= _ljs_to_number(b)
end]]

HELPERS._ljs_has_property = [[local function _ljs_has_property(obj, key)
  if type(obj) ~= "table" or obj == _ljs_null or _ljs_is_undef(obj) then
    _ljs_type_error("Cannot use 'in' operator to search for " .. tostring(key) .. " in " .. _ljs_value_repr(obj))
  end
  local current = obj
  while current ~= nil do
    if rawget(current, key) ~= nil then
      return true
    end
    local mt = getmetatable(current)
    if mt == nil then break end
    local idx = mt.__index
    if type(idx) == "table" then
      current = idx
    else
      if type(idx) == "function" then
        local val = idx(current, key)
        if val ~= nil and val ~= _ljs_undefined then return true end
      end
      local proto = mt.__ljs_proto
      if type(proto) ~= "table" then break end
      current = proto
    end
  end
  return false
end]]

-- ============================================================================
-- Section 3: Continue detection helper
-- ============================================================================

--- Check whether an AST subtree contains a ContinueStatement.
-- Stops at loop and function boundaries (each loop handles its own continue).
-- @param node (table|nil) AST node
-- @return (boolean) true if a ContinueStatement exists in the subtree
local function has_continue(node)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_CONTINUE_STATEMENT then
    return true
  end
  if
    node.type == ast.TYPE_WHILE_STATEMENT
    or node.type == ast.TYPE_FOR_OF_STATEMENT
    or node.type == ast.TYPE_FOR_IN_STATEMENT
    or node.type == ast.TYPE_FOR_STATEMENT
    or node.type == ast.TYPE_DO_WHILE_STATEMENT
  then
    return false
  end
  if
    node.type == ast.TYPE_FUNCTION_DECLARATION
    or node.type == ast.TYPE_FUNCTION_EXPRESSION
    or node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return false
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if has_continue(v) then
        return true
      end
    end
  end
  return false
end

local function has_continue_for(node, loop_labels)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_CONTINUE_STATEMENT then
    if node.label then
      for _, lbl in ipairs(loop_labels) do
        if lbl == node.label then
          return true
        end
      end
      return false
    end
    return true
  end
  if
    node.type == ast.TYPE_WHILE_STATEMENT
    or node.type == ast.TYPE_FOR_OF_STATEMENT
    or node.type == ast.TYPE_FOR_IN_STATEMENT
    or node.type == ast.TYPE_FOR_STATEMENT
    or node.type == ast.TYPE_DO_WHILE_STATEMENT
  then
    if #loop_labels == 0 then
      return false
    end
    for _, v in pairs(node) do
      if type(v) == "table" then
        if has_continue_for(v, loop_labels) then
          return true
        end
      end
    end
    return false
  end
  if
    node.type == ast.TYPE_FUNCTION_DECLARATION
    or node.type == ast.TYPE_FUNCTION_EXPRESSION
    or node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return false
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if has_continue_for(v, loop_labels) then
        return true
      end
    end
  end
  return false
end

local function body_ends_unconditionally(node)
  if not node or type(node) ~= "table" then
    return false
  end
  local stmts
  if node.type == ast.TYPE_BLOCK_STATEMENT then
    stmts = node.body
  else
    stmts = { node }
  end
  if not stmts or #stmts == 0 then
    return false
  end
  local last = stmts[#stmts]
  return last.type == ast.TYPE_BREAK_STATEMENT
    or last.type == ast.TYPE_RETURN_STATEMENT
    or last.type == ast.TYPE_THROW_STATEMENT
end

local function body_references_arguments(node)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_IDENTIFIER and node.name == "arguments" then
    return true
  end
  if node.type == ast.TYPE_FUNCTION_DECLARATION or node.type == ast.TYPE_FUNCTION_EXPRESSION then
    return false
  end
  if node.type == ast.TYPE_MEMBER_EXPRESSION and not node.computed then
    return body_references_arguments(node.object)
  end
  if node.type == ast.TYPE_PROPERTY and not node.computed then
    return body_references_arguments(node.value)
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if body_references_arguments(v) then
        return true
      end
    end
  end
  return false
end

local function references_identifier(node, name)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_IDENTIFIER and node.name == name then
    return true
  end
  if
    node.type == ast.TYPE_FUNCTION_DECLARATION
    or node.type == ast.TYPE_FUNCTION_EXPRESSION
    or node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return false
  end
  if node.type == ast.TYPE_MEMBER_EXPRESSION and not node.computed then
    return references_identifier(node.object, name)
  end
  if node.type == ast.TYPE_PROPERTY and not node.computed then
    return references_identifier(node.value, name)
  end
  if node.type == ast.TYPE_CATCH_CLAUSE then
    if node.param and node.param.name == name then
      return false
    end
    return references_identifier(node.body, name)
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if references_identifier(v, name) then
        return true
      end
    end
  end
  return false
end
local function extract_binding_names(target, out)
  out = out or {}
  if not target then
    return out
  end
  if target.type == ast.TYPE_IDENTIFIER then
    out[#out + 1] = target.name
  elseif target.type == ast.TYPE_OBJECT_PATTERN then
    for _, prop in ipairs(target.properties) do
      if prop.type == ast.TYPE_REST_ELEMENT then
        extract_binding_names(prop.argument, out)
      else
        extract_binding_names(prop.value, out)
      end
    end
  elseif target.type == ast.TYPE_ARRAY_PATTERN then
    for _, elem in ipairs(target.elements) do
      extract_binding_names(elem, out)
    end
  elseif target.type == ast.TYPE_ASSIGNMENT_PATTERN then
    extract_binding_names(target.left, out)
  elseif target.type == ast.TYPE_REST_ELEMENT then
    extract_binding_names(target.argument, out)
  end
  return out
end

local function check_sequential_tdz(pattern, not_initialized)
  if not pattern or type(pattern) ~= "table" then
    return
  end
  if pattern.type == ast.TYPE_ASSIGNMENT_PATTERN then
    for name, _ in pairs(not_initialized) do
      if references_identifier(pattern.right, name) then
        error("ReferenceError: Cannot access '" .. name .. "' before initialization", 0)
      end
    end
    check_sequential_tdz(pattern.left, not_initialized)
    for _, n in ipairs(extract_binding_names(pattern.left)) do
      not_initialized[n] = nil
    end
  elseif pattern.type == ast.TYPE_OBJECT_PATTERN then
    for _, prop in ipairs(pattern.properties) do
      local target = prop.type == ast.TYPE_REST_ELEMENT and prop.argument or prop.value
      check_sequential_tdz(target, not_initialized)
      for _, n in ipairs(extract_binding_names(target)) do
        not_initialized[n] = nil
      end
    end
  elseif pattern.type == ast.TYPE_ARRAY_PATTERN then
    for _, elem in ipairs(pattern.elements) do
      if elem then
        check_sequential_tdz(elem, not_initialized)
        for _, n in ipairs(extract_binding_names(elem)) do
          not_initialized[n] = nil
        end
      end
    end
  elseif pattern.type == ast.TYPE_REST_ELEMENT then
    check_sequential_tdz(pattern.argument, not_initialized)
    for _, n in ipairs(extract_binding_names(pattern.argument)) do
      not_initialized[n] = nil
    end
  end
end

local function scope_shadows_name(node, name)
  if node.type == ast.TYPE_BLOCK_STATEMENT then
    for _, s in ipairs(node.body) do
      if s.type == ast.TYPE_VARIABLE_DECLARATION and s.kind ~= "var" then
        for _, d in ipairs(s.declarations) do
          local names = extract_binding_names(d.name)
          for _, n in ipairs(names) do
            if n == name then
              return true
            end
          end
        end
      end
    end
    return false
  end
  if node.type == ast.TYPE_FOR_STATEMENT then
    if
      node.init
      and node.init.type == ast.TYPE_VARIABLE_DECLARATION
      and node.init.kind ~= "var"
    then
      for _, d in ipairs(node.init.declarations) do
        local names = extract_binding_names(d.name)
        for _, n in ipairs(names) do
          if n == name then
            return true
          end
        end
      end
    end
    return false
  end
  if node.type == ast.TYPE_FOR_OF_STATEMENT or node.type == ast.TYPE_FOR_IN_STATEMENT then
    if node.left.type == ast.TYPE_VARIABLE_DECLARATION and node.left.kind ~= "var" then
      for _, d in ipairs(node.left.declarations) do
        local names = extract_binding_names(d.name)
        for _, n in ipairs(names) do
          if n == name then
            return true
          end
        end
      end
    end
    return false
  end
  if node.type == ast.TYPE_SWITCH_STATEMENT then
    for _, c in ipairs(node.cases) do
      for _, s in ipairs(c.consequent) do
        if s.type == ast.TYPE_VARIABLE_DECLARATION and s.kind ~= "var" then
          for _, d in ipairs(s.declarations) do
            local names = extract_binding_names(d.name)
            for _, n in ipairs(names) do
              if n == name then
                return true
              end
            end
          end
        end
      end
    end
    return false
  end
  return false
end

local function references_identifier_scope_aware(node, name)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_IDENTIFIER and node.name == name then
    return true
  end
  if
    node.type == ast.TYPE_FUNCTION_DECLARATION
    or node.type == ast.TYPE_FUNCTION_EXPRESSION
    or node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return false
  end
  if node.type == ast.TYPE_VARIABLE_DECLARATOR then
    return node.init and references_identifier_scope_aware(node.init, name) or false
  end
  if node.type == ast.TYPE_MEMBER_EXPRESSION and not node.computed then
    return references_identifier_scope_aware(node.object, name)
  end
  if node.type == ast.TYPE_PROPERTY and not node.computed then
    return references_identifier_scope_aware(node.value, name)
  end
  if node.type == ast.TYPE_CATCH_CLAUSE then
    if node.param and node.param.name == name then
      return false
    end
    return references_identifier_scope_aware(node.body, name)
  end
  if scope_shadows_name(node, name) then
    return false
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if references_identifier_scope_aware(v, name) then
        return true
      end
    end
  end
  return false
end
-- that would cross a pcall function boundary.
-- Stops at loop boundaries (for break/continue) and function boundaries.
-- @param node (table|nil) AST node
-- @param in_switch (boolean|nil) true when inside a SwitchStatement (break exits switch, not loop)
-- @return (table|nil) { break, continue, return } flags, or nil if none
local function detect_control_flow(node, in_switch)
  if not node or type(node) ~= "table" then
    return nil
  end
  local t = node.type
  if t == ast.TYPE_BREAK_STATEMENT then
    if in_switch then
      return nil
    end
    local result = { break_ = true }
    if node.label then
      result.break_labeled = { [node.label] = true }
    else
      result.break_unlabeled = true
    end
    return result
  end
  if t == ast.TYPE_CONTINUE_STATEMENT then
    local result = { continue_ = true }
    if node.label then
      result.continue_labeled = { [node.label] = true }
    else
      result.continue_unlabeled = true
    end
    return result
  end
  if t == ast.TYPE_RETURN_STATEMENT then
    return { return_ = true }
  end
  if
    t == ast.TYPE_WHILE_STATEMENT
    or t == ast.TYPE_FOR_OF_STATEMENT
    or t == ast.TYPE_FOR_IN_STATEMENT
    or t == ast.TYPE_FOR_STATEMENT
    or t == ast.TYPE_DO_WHILE_STATEMENT
  then
    return nil
  end
  if
    t == ast.TYPE_FUNCTION_DECLARATION
    or t == ast.TYPE_FUNCTION_EXPRESSION
    or t == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return nil
  end
  local child_in_switch = in_switch or t == ast.TYPE_SWITCH_STATEMENT
  local result = nil
  for _, v in pairs(node) do
    if type(v) == "table" then
      local inner = detect_control_flow(v, child_in_switch)
      if inner then
        if not result then
          result = {}
        end
        if inner.break_ then
          result.break_ = true
        end
        if inner.continue_ then
          result.continue_ = true
        end
        if inner.return_ then
          result.return_ = true
        end
        if inner.break_unlabeled then
          result.break_unlabeled = true
        end
        if inner.continue_unlabeled then
          result.continue_unlabeled = true
        end
        if inner.break_labeled then
          result.break_labeled = result.break_labeled or {}
          for lbl in pairs(inner.break_labeled) do
            result.break_labeled[lbl] = true
          end
        end
        if inner.continue_labeled then
          result.continue_labeled = result.continue_labeled or {}
          for lbl in pairs(inner.continue_labeled) do
            result.continue_labeled[lbl] = true
          end
        end
      end
    end
  end
  return result
end

local DUMMY_TOKEN = { line = 0, col = 0 }

--- Deep-clone an AST subtree, replacing break/continue/return with throw-sentinel.
-- Stops at loop boundaries (for break/continue) and function boundaries.
-- @param node (table|nil) AST node
-- @param in_switch (boolean|nil) true when inside a SwitchStatement (break exits switch, not loop)
-- @return (table|nil) transformed node
local function transform_control_flow(node, in_switch)
  if not node or type(node) ~= "table" then
    return node
  end
  local t = node.type
  if t == ast.TYPE_BREAK_STATEMENT then
    if in_switch then
      return node
    end
    local props = {
      ast.property(
        ast.identifier("_ljs_cf", DUMMY_TOKEN),
        ast.string_literal("break", DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      ),
    }
    if node.label then
      props[#props + 1] = ast.property(
        ast.identifier("_ljs_lbl", DUMMY_TOKEN),
        ast.string_literal(node.label, DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      )
    end
    return ast.throw_statement(ast.object_expression(props, DUMMY_TOKEN), DUMMY_TOKEN)
  end
  if t == ast.TYPE_CONTINUE_STATEMENT then
    local props = {
      ast.property(
        ast.identifier("_ljs_cf", DUMMY_TOKEN),
        ast.string_literal("continue", DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      ),
    }
    if node.label then
      props[#props + 1] = ast.property(
        ast.identifier("_ljs_lbl", DUMMY_TOKEN),
        ast.string_literal(node.label, DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      )
    end
    return ast.throw_statement(ast.object_expression(props, DUMMY_TOKEN), DUMMY_TOKEN)
  end
  if t == ast.TYPE_RETURN_STATEMENT then
    local props = {
      ast.property(
        ast.identifier("_ljs_cf", DUMMY_TOKEN),
        ast.string_literal("return", DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      ),
    }
    if node.argument then
      props[#props + 1] =
        ast.property(ast.identifier("_ljs_v", DUMMY_TOKEN), node.argument, false, DUMMY_TOKEN)
    end
    return ast.throw_statement(ast.object_expression(props, DUMMY_TOKEN), DUMMY_TOKEN)
  end
  if
    t == ast.TYPE_WHILE_STATEMENT
    or t == ast.TYPE_FOR_OF_STATEMENT
    or t == ast.TYPE_FOR_IN_STATEMENT
    or t == ast.TYPE_FOR_STATEMENT
    or t == ast.TYPE_DO_WHILE_STATEMENT
  then
    return node
  end
  if
    t == ast.TYPE_FUNCTION_DECLARATION
    or t == ast.TYPE_FUNCTION_EXPRESSION
    or t == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return node
  end
  local child_in_switch = in_switch or t == ast.TYPE_SWITCH_STATEMENT
  local copy = {}
  for k, v in pairs(node) do
    if type(v) == "table" then
      copy[k] = transform_control_flow(v, child_in_switch)
    else
      copy[k] = v
    end
  end
  return copy
end

--- Generate post-pcall sentinel check code.
-- Checks if pcall error is a control-flow sentinel and re-emits it.
-- @param indent (number) indentation level
-- @return (string) Lua code for sentinel handling
local function sentinel_handler(indent, err_var, cf, rethrow, ctx)
  err_var = err_var or "err"
  local outer_test = cg.binop(
    "and",
    cg.binop("==", cg.call("type", { err_var }), cg.string("table")),
    cg.call("rawget", { err_var, cg.string("_ljs_cf") })
  )
  local inner_body = ""
  if cf.break_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("break")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      if cf.break_unlabeled then
        local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop(
              "and",
              cg.binop("==", cf_val, cg.string("break")),
              cg.binop("==", lbl_val, cg.nil_val())
            ),
            cg.break_stmt(indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
      if cf.break_labeled then
        local targets_map = ctx._label_targets or {}
        for label in pairs(cf.break_labeled) do
          local targets = targets_map[label]
          if targets then
            local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
            inner_body = inner_body
              .. cg.if_stmt(
                cg.binop(
                  "and",
                  cg.binop("==", cf_val, cg.string("break")),
                  cg.binop("==", lbl_val, cg.string(label))
                ),
                cg.goto_stmt(targets.brk, indent + 2),
                nil,
                nil,
                indent + 1
              )
          end
        end
      end
      if not cf.break_unlabeled and not cf.break_labeled then
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop("==", cf_val, cg.string("break")),
            cg.break_stmt(indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
    end
  end
  if cf.continue_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("continue")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      if cf.continue_unlabeled then
        local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop(
              "and",
              cg.binop("==", cf_val, cg.string("continue")),
              cg.binop("==", lbl_val, cg.nil_val())
            ),
            cg.goto_stmt("_continue", indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
      if cf.continue_labeled then
        local targets_map = ctx._label_targets or {}
        for label in pairs(cf.continue_labeled) do
          local targets = targets_map[label]
          if targets then
            local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
            inner_body = inner_body
              .. cg.if_stmt(
                cg.binop(
                  "and",
                  cg.binop("==", cf_val, cg.string("continue")),
                  cg.binop("==", lbl_val, cg.string(label))
                ),
                cg.goto_stmt(targets.cont, indent + 2),
                nil,
                nil,
                indent + 1
              )
          end
        end
      end
      if not cf.continue_unlabeled and not cf.continue_labeled then
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop("==", cf_val, cg.string("continue")),
            cg.goto_stmt("_continue", indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
    end
  end
  if cf.return_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("return")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("return")),
          cg.return_stmt(cg.call("rawget", { err_var, cg.string("_ljs_v") }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    end
  end
  if rethrow then
    inner_body = inner_body .. cg.expr_stmt(cg.call("error", { err_var, "0" }), indent + 1)
  end
  return cg.if_stmt(outer_test, inner_body, nil, nil, indent)
end
-- ============================================================================

-- ============================================================================
-- Scope tracking (lexical variable declarations).
-- Scopes are a stack of sets; used only for tracking declared names,
-- not for Lua `local` emission (that's handled structurally by emit).
-- ============================================================================

local function scope_push(ctx)
  ctx.scopes[#ctx.scopes + 1] = {}
end

local function scope_pop(ctx)
  ctx.scopes[#ctx.scopes] = nil
end

local function scope_declare(ctx, name, kind)
  local scope = ctx.scopes[#ctx.scopes]
  local existing = scope[name]
  if existing then
    if not (existing == "var" and kind == "var") then
      error("SyntaxError: Identifier '" .. name .. "' has already been declared", 0)
    end
  end
  scope[name] = kind or "let"
end

local function scope_lookup(ctx, name)
  for i = #ctx.scopes, 1, -1 do
    local k = ctx.scopes[i][name]
    if k then
      return k
    end
  end
  return nil
end

local function check_assign(ctx, name)
  local kind = scope_lookup(ctx, name)
  if kind == "const" then
    error("TypeError: Assignment to constant variable '" .. name .. "'", 0)
  end
  if kind == "immutable_fn" then
    return false
  end
  return true
end

-- gen[node_type] handles expression-context emission.
-- gen_stmt[node_type] handles statement-context emission for types that
-- produce different code when used as a statement (e.g. UpdateExpression
-- avoids IIFE overhead in statement context).
local gen = {}
local gen_stmt = {}

--- Compute the Lua string key for a class method definition.
-- Identifier keys use `.name`; literal keys use `.value`.
-- @param m (table) MethodDefinition AST node
-- @return (string) Lua expression for the key (always a cg.string result)
local function method_key(m)
  if m.key.type == ast.TYPE_IDENTIFIER then
    return cg.string(m.key.name)
  end
  return cg.string(m.key.value)
end

local function is_proto_member(node)
  if not node.computed and node.property.name == "__proto__" then
    return true
  end
  if
    node.computed
    and node.property.type == ast.TYPE_STRING_LITERAL
    and node.property.value == "__proto__"
  then
    return true
  end
  return false
end

--- Dispatch to the type-specific emitter for the given AST node.
-- @param node (table) AST node with a `type` field
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context {eval_mode, super_stack, scopes}
-- @return (string) Lua source fragment
local function emit(node, indent, ctx)
  return gen[node.type](node, indent, ctx)
end

--- Emit a sequence of statements, concatenating their output.
-- @param stmts (table) Array of AST statement nodes
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context
-- @return (string) Concatenated Lua source
local function collect_var_names(node, names)
  if node.type == ast.TYPE_VARIABLE_DECLARATION then
    for _, decl in ipairs(node.declarations) do
      extract_binding_names(decl.name, names)
    end
  end
end

local function needs_semi_before(prev, code, indent)
  if #prev == 0 or #code == 0 then
    return false
  end
  local p = prev
  if p:sub(-1) == "\n" then
    p = p:sub(1, -2)
  end
  local prev_last = p:match("(%S)$")
  if not prev_last then
    return false
  end
  if not (prev_last:match("[%w%)%]']") or prev_last == '"') then
    return false
  end
  local first_sig = code:match("^%s*(%S)")
  return first_sig == "("
end

local function maybe_insert_semi(prev, code, indent)
  if needs_semi_before(prev, code, indent) then
    return cg.pad(indent) .. ";\n" .. code
  end
  return code
end

local function emit_body(stmts, indent, ctx)
  local func_decls = {}
  for _, s in ipairs(stmts) do
    if s.type == ast.TYPE_FUNCTION_DECLARATION then
      func_decls[#func_decls + 1] = s
    end
  end
  for i, s in ipairs(stmts) do
    if s.type == ast.TYPE_VARIABLE_DECLARATION and s.kind ~= "var" then
      for _, decl in ipairs(s.declarations) do
        local names = extract_binding_names(decl.name)
        for _, n in ipairs(names) do
          for j = 1, i - 1 do
            if references_identifier_scope_aware(stmts[j], n) then
              error("ReferenceError: Cannot access '" .. n .. "' before initialization", 0)
            end
          end
        end
      end
    end
  end
  if #func_decls == 0 then
    local parts = {}
    for _, s in ipairs(stmts) do
      local code = emit(s, indent, ctx)
      if #parts > 0 then
        code = maybe_insert_semi(parts[#parts], code, indent)
      end
      parts[#parts + 1] = code
    end
    return table.concat(parts)
  end
  local func_names = {}
  for _, s in ipairs(func_decls) do
    func_names[s.name] = true
  end
  local var_names = {}
  for _, s in ipairs(stmts) do
    if s.type ~= ast.TYPE_FUNCTION_DECLARATION then
      collect_var_names(s, var_names)
    end
  end
  local parts = {}
  local all_fwd = {}
  for name, _ in pairs(func_names) do
    all_fwd[#all_fwd + 1] = name
  end
  for _, name in ipairs(var_names) do
    if not func_names[name] then
      all_fwd[#all_fwd + 1] = name
    end
  end
  if #all_fwd > 0 then
    table.sort(all_fwd)
    parts[#parts + 1] = cg.local_decl(table.concat(all_fwd, ", "), nil, indent)
    local scope = ctx.scopes[#ctx.scopes]
    for _, name in ipairs(all_fwd) do
      scope[name] = func_names[name] and "__fwd_func" or "__fwd_var"
    end
  end
  for _, s in ipairs(func_decls) do
    local code = emit(s, indent, ctx)
    parts[#parts + 1] = code
  end
  for _, s in ipairs(stmts) do
    if s.type ~= ast.TYPE_FUNCTION_DECLARATION then
      local code = emit(s, indent, ctx)
      if #parts > 0 then
        code = maybe_insert_semi(parts[#parts], code, indent)
      end
      parts[#parts + 1] = code
    end
  end
  return table.concat(parts)
end

--- Emit a JS function (FunctionExpression/ArrowFunctionExpression/ctor) as a Lua
--- function expression.
-- Prepends `_ljs_this` to the parameter list (JS-ABI hidden-this convention).
-- Emits `local _ljs_arrow_this = _ljs_this` (regular) or `= _ljs_arrow_this`
-- (arrow) at the top of the body so that `this` resolves correctly:
--   - Regular functions: saves the received `_ljs_this` for inner arrows.
--   - Arrow functions: captures the enclosing scope's `_ljs_arrow_this` via
--     closure, matching JS lexical-this semantics.
-- @param fn_node (table) AST FunctionExpression or ArrowFunctionExpression
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context
-- @param extra_scope_names (table|nil) Additional names to declare in scope
--   (used for class expression self-references like the class name inside its body)
-- @return (string) Lua function expression string
local fresh_tmp
local emit_destructure
local emit_block_body
local emit_controlled_body

local function param_name(p)
  if p.type == ast.TYPE_IDENTIFIER then
    return p.name
  elseif p.type == ast.TYPE_ASSIGNMENT_PATTERN then
    return p.left.name
  elseif p.type == ast.TYPE_REST_ELEMENT then
    return p.argument.name
  end
  return nil
end

local function expected_arg_count(params)
  local count = 0
  for _, p in ipairs(params) do
    if p.type == ast.TYPE_REST_ELEMENT then
      break
    end
    if p.type == ast.TYPE_ASSIGNMENT_PATTERN then
      break
    end
    count = count + 1
  end
  return count
end

local function is_pattern(p)
  return p.type == ast.TYPE_ARRAY_PATTERN or p.type == ast.TYPE_OBJECT_PATTERN
end

local function prepare_for_loop_lhs(node)
  local decl_name = node.left.type == ast.TYPE_VARIABLE_DECLARATION
      and node.left.declarations[1].name
    or node.left
  local pattern_lhs = is_pattern(decl_name)
  local var_name
  if node.left.type == ast.TYPE_VARIABLE_DECLARATION then
    if not pattern_lhs then
      var_name = decl_name.name
      if references_identifier(node.right, var_name) then
        error("ReferenceError: Cannot access '" .. var_name .. "' before initialization", 0)
      end
    end
  elseif not pattern_lhs then
    var_name = node.left.name
  end
  return decl_name, pattern_lhs, var_name
end

local function emit_fn(fn_node, indent, ctx, extra_scope_names, unique_params, callee_ref)
  local params = { "_ljs_this" }
  local has_rest = false
  local destructuring_params = {}
  local all_simple_params = #fn_node.params > 0
  for _, p in ipairs(fn_node.params) do
    if p.type ~= ast.TYPE_IDENTIFIER then
      all_simple_params = false
      break
    end
  end
  local needs_varargs = body_references_arguments(fn_node.body) and all_simple_params
  for i, p in ipairs(fn_node.params) do
    if p.type == ast.TYPE_REST_ELEMENT then
      has_rest = true
    elseif is_pattern(p) then
      local tmp = fresh_tmp()
      params[#params + 1] = tmp
      destructuring_params[i] = { pattern = p, tmp = tmp }
    elseif p.type == ast.TYPE_ASSIGNMENT_PATTERN and is_pattern(p.left) then
      local tmp = fresh_tmp()
      params[#params + 1] = tmp
      destructuring_params[i] = { pattern = p.left, tmp = tmp, default = p.right }
    elseif not needs_varargs then
      local raw = param_name(p)
      if raw then
        params[#params + 1] = cg.mangle_ident(raw)
      end
    end
  end
  if has_rest or needs_varargs then
    params[#params + 1] = "..."
  elseif body_references_arguments(fn_node.body) then
    params[#params + 1] = "..."
  end
  scope_push(ctx)
  if extra_scope_names then
    for _, name in ipairs(extra_scope_names) do
      scope_declare(ctx, name, "let")
    end
  end
  if fn_node.name then
    if fn_node.type == ast.TYPE_FUNCTION_EXPRESSION then
      scope_declare(ctx, fn_node.name, "immutable_fn")
    else
      scope_declare(ctx, fn_node.name, "let")
    end
  end
  local has_arguments_param = false
  for _, p in ipairs(fn_node.params) do
    local name = param_name(p)
    if name == "arguments" then
      has_arguments_param = true
    end
    if name then
      if all_simple_params and not unique_params then
        ctx.scopes[#ctx.scopes][name] = "let"
      else
        scope_declare(ctx, name, "let")
      end
    end
  end
  local needs_arguments = body_references_arguments(fn_node.body)
    and not has_arguments_param
    and fn_node.type ~= ast.TYPE_ARROW_FUNCTION_EXPRESSION
  if needs_arguments then
    scope_declare(ctx, "arguments", "let")
  end
  local body = emit_block_body(fn_node.body, indent, ctx)
  local preamble = ""
  if fn_node.name and callee_ref then
    local shadowed = false
    for _, p in ipairs(fn_node.params) do
      if param_name(p) == fn_node.name then
        shadowed = true
        break
      end
    end
    if not shadowed then
      preamble = preamble .. cg.local_decl(cg.mangle_ident(fn_node.name), callee_ref, indent + 1)
    end
  end
  if needs_varargs then
    for i, p in ipairs(fn_node.params) do
      local raw = param_name(p)
      if raw then
        local pname = cg.mangle_ident(raw)
        preamble = preamble
          .. cg.local_decl(pname, "select(" .. tostring(i) .. ", ...)", indent + 1)
      end
    end
  end
  for _, p in ipairs(fn_node.params) do
    if
      p.type ~= ast.TYPE_REST_ELEMENT
      and not is_pattern(p)
      and p.type ~= ast.TYPE_ASSIGNMENT_PATTERN
    then
      local raw = param_name(p)
      if raw then
        local pname = cg.mangle_ident(raw)
        preamble = preamble
          .. cg.if_stmt(
            pname .. " == nil",
            cg.expr_stmt(cg.binop("=", pname, "_ljs_undefined"), indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
    end
  end
  for _, p in ipairs(fn_node.params) do
    if p.type == ast.TYPE_REST_ELEMENT then
      preamble = preamble
        .. cg.local_decl(p.argument.name, cg.call("_ljs_arr_lit", { "..." }), indent + 1)
    elseif p.type == ast.TYPE_ASSIGNMENT_PATTERN and not is_pattern(p.left) then
      local pname = cg.mangle_ident(p.left.name)
      local default_code = emit(p.right, indent + 1, ctx)
      preamble = preamble
        .. cg.if_stmt(
          "_ljs_is_undef(" .. pname .. ")",
          cg.expr_stmt(cg.binop("=", pname, default_code), indent + 2),
          nil,
          nil,
          indent + 1
        )
    end
  end
  for _, entry in pairs(destructuring_params) do
    if entry.default then
      local default_code = emit(entry.default, indent + 1, ctx)
      preamble = preamble
        .. cg.if_stmt(
          "_ljs_is_undef(" .. entry.tmp .. ")",
          cg.expr_stmt(cg.binop("=", entry.tmp, default_code), indent + 2),
          nil,
          nil,
          indent + 1
        )
    end
    local out = {}
    emit_destructure(entry.pattern, entry.tmp, indent + 1, ctx, out)
    for _, line in ipairs(out) do
      preamble = preamble .. line
    end
  end
  if needs_arguments then
    preamble = preamble
      .. cg.local_decl(
        "arguments",
        cg.call("_ljs_arguments", { callee_ref or "nil", "..." }),
        indent + 1
      )
    if all_simple_params then
      local seen = {}
      for i = #fn_node.params, 1, -1 do
        local p = fn_node.params[i]
        if p.type == ast.TYPE_IDENTIFIER and not seen[p.name] then
          seen[p.name] = true
          local mangled = cg.mangle_ident(p.name)
          preamble = preamble
            .. cg.expr_stmt(
              cg.call("_ljs_map_param", {
                "arguments",
                tostring(i),
                "function() return " .. mangled .. " end",
                "function(_ljs_v) " .. mangled .. " = _ljs_v end",
              }),
              indent + 1
            )
        end
      end
    end
  end
  local save_src = fn_node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION and "_ljs_arrow_this"
    or "_ljs_this"
  local stmts = fn_node.body.body
  local last = stmts[#stmts]
  local trailing = ""
  if not last or last.type ~= ast.TYPE_RETURN_STATEMENT then
    trailing = cg.return_stmt("_ljs_undefined", indent + 1)
  end
  local fn_indent = indent + 1
  local arrow_decl = cg.local_decl("_ljs_arrow_this", save_src, fn_indent)
  local parts = { arrow_decl }
  if #preamble > 0 then
    parts[#parts + 1] = maybe_insert_semi(parts[#parts], preamble, fn_indent)
  end
  if #body > 0 then
    parts[#parts + 1] = maybe_insert_semi(table.concat(parts), body, fn_indent)
  end
  parts[#parts + 1] = trailing
  body = table.concat(parts)
  scope_pop(ctx)
  return cg.fn_expr(cg.join(params), body, indent)
end

local function is_elseif_chain(node)
  if node.type == ast.TYPE_IF_STATEMENT then
    return true
  end
  if
    node.type == ast.TYPE_BLOCK_STATEMENT
    and #node.body == 1
    and node.body[1].type == ast.TYPE_IF_STATEMENT
  then
    return true
  end
  return false
end

--- Collect if/elseif/else parts from a JS AST if-else chain.
-- @param node (table) JS IfStatement node
-- @param indent (number) Indentation level
-- @param scopes (table) Transpilation context
-- @return (string) test, (string) then_body, (table|nil) elseifs, (string|nil) else_body
local function collect_if_chain(node, indent, ctx)
  local test = cg.call("_ljs_to_boolean", { emit(node.test, indent, ctx) })
  local body = emit_controlled_body(node.consequent, indent, ctx)
  local elseifs = {}
  local else_body = nil

  local alternate = node.alternate
  while alternate do
    if is_elseif_chain(alternate) then
      local inner = alternate.type == ast.TYPE_IF_STATEMENT and alternate or alternate.body[1]
      elseifs[#elseifs + 1] = {
        test = cg.call("_ljs_to_boolean", { emit(inner.test, indent, ctx) }),
        body = emit_controlled_body(inner.consequent, indent, ctx),
      }
      alternate = inner.alternate
    else
      else_body = emit_controlled_body(alternate, indent, ctx)
      break
    end
  end

  return test, body, elseifs, else_body
end

-- === Program ===

gen.Program = function(node, indent, ctx)
  scope_push(ctx)
  local body = node.body

  -- In eval mode the last expression is returned as the program's value.
  if ctx.eval_mode and #body > 0 and body[#body].type == ast.TYPE_EXPRESSION_STATEMENT then
    local prefix = {}
    for i = 1, #body - 1 do
      prefix[#prefix + 1] = body[i]
    end
    local code = emit_body(prefix, indent, ctx)
    local last_expr = emit(body[#body].expression, indent, ctx)
    code = code .. cg.return_expr(last_expr, indent)
    scope_pop(ctx)
    return code
  end

  local code = emit_body(body, indent, ctx)
  scope_pop(ctx)
  return code
end

-- === Literals ===

gen.NumberLiteral = function(node)
  return cg.number(node.value)
end

gen.StringLiteral = function(node)
  return cg.string(node.value)
end

gen.BooleanLiteral = function(node)
  return cg.boolean(node.value)
end

gen.NullLiteral = function()
  return "_ljs_null"
end

gen.UndefinedLiteral = function()
  return "_ljs_undefined"
end

gen.Identifier = function(node)
  return cg.ident(node.name)
end

gen.TemplateLiteral = function(node, indent, ctx)
  if #node.expressions == 0 then
    return cg.string(node.quasis[1].value)
  end
  local parts = {}
  for i, quasi in ipairs(node.quasis) do
    if #quasi.value > 0 then
      parts[#parts + 1] = cg.string(quasi.value)
    end
    if i <= #node.expressions then
      parts[#parts + 1] = cg.call("_ljs_tostring", { emit(node.expressions[i], indent, ctx) })
    end
  end
  return table.concat(parts, " .. ")
end

gen.ThisExpression = function()
  return "_ljs_arrow_this"
end

-- === Statements ===

local function expr_produces_valid_stmt(node)
  local t = node.type
  if t == ast.TYPE_CALL_EXPRESSION then
    return true
  end
  if t == ast.TYPE_NEW_EXPRESSION then
    return true
  end
  if t == ast.TYPE_OBJECT_EXPRESSION then
    return true
  end
  if t == ast.TYPE_ARRAY_EXPRESSION then
    return true
  end
  if t == ast.TYPE_FUNCTION_EXPRESSION then
    return true
  end
  if t == ast.TYPE_ARROW_FUNCTION_EXPRESSION then
    return true
  end
  if t == ast.TYPE_CLASS_EXPRESSION then
    return true
  end
  if t == ast.TYPE_BINARY_EXPRESSION then
    local op = node.operator
    if op == "===" or op == "!==" or op == "!=" or op == "in" then
      return false
    end
    return true
  end
  if t == ast.TYPE_UNARY_EXPRESSION then
    local op = node.operator
    if op == "~" or op == "+" then
      return true
    end
    return false
  end
  return false
end

gen.EmptyStatement = function()
  return ""
end

gen.ExpressionStatement = function(node, indent, ctx)
  local stmt_fn = gen_stmt[node.expression.type]
  if stmt_fn then
    return stmt_fn(node.expression, indent, ctx)
  end
  local expr = emit(node.expression, indent, ctx)
  if expr_produces_valid_stmt(node.expression) then
    return cg.expr_stmt(expr, indent)
  end
  return cg.discard_stmt(expr, indent)
end

local destructure_counter = 0

fresh_tmp = function()
  destructure_counter = destructure_counter + 1
  return "_ljs_d" .. destructure_counter
end

local label_counter = 0

local function fresh_label()
  label_counter = label_counter + 1
  return "_ljs_lbl" .. label_counter
end

local ITERATION_TYPES = {
  [ast.TYPE_FOR_STATEMENT] = true,
  [ast.TYPE_WHILE_STATEMENT] = true,
  [ast.TYPE_DO_WHILE_STATEMENT] = true,
  [ast.TYPE_FOR_OF_STATEMENT] = true,
  [ast.TYPE_FOR_IN_STATEMENT] = true,
}

local function labelled_body_is_iteration(body)
  local node = body
  while node.type == ast.TYPE_LABELLED_STATEMENT do
    node = node.body
  end
  return ITERATION_TYPES[node.type] or false
end

local function emit_binding(target, access, indent, ctx, out, kind)
  if target.type == ast.TYPE_IDENTIFIER then
    local scope = ctx.scopes[#ctx.scopes]
    local existing = scope[target.name]
    local is_fwd = existing == "__fwd_func" or existing == "__fwd_var"
    if is_fwd then
      if existing == "__fwd_func" and (kind == "let" or kind == "const") then
        error("SyntaxError: Identifier '" .. target.name .. "' has already been declared", 0)
      end
      scope[target.name] = kind
    else
      scope_declare(ctx, target.name, kind)
    end
    out[#out + 1] = cg.local_decl(target.name, access, indent)
  elseif target.type == ast.TYPE_ASSIGNMENT_PATTERN then
    local inner = target.left
    local default_expr = emit(target.right, indent, ctx)
    local var_name
    if inner.type == ast.TYPE_IDENTIFIER then
      var_name = cg.mangle_ident(inner.name)
      local scope = ctx.scopes[#ctx.scopes]
      local existing = scope[inner.name]
      local is_fwd = existing == "__fwd_func" or existing == "__fwd_var"
      if is_fwd then
        if existing == "__fwd_func" and (kind == "let" or kind == "const") then
          error("SyntaxError: Identifier '" .. inner.name .. "' has already been declared", 0)
        end
        scope[inner.name] = kind
      else
        scope_declare(ctx, inner.name, kind)
      end
    else
      var_name = fresh_tmp()
    end
    out[#out + 1] = cg.local_decl(var_name, access, indent)
    out[#out + 1] = cg.if_stmt(
      "_ljs_is_undef(" .. var_name .. ")",
      cg.expr_stmt(cg.binop("=", var_name, default_expr), indent + 1),
      nil,
      nil,
      indent
    )
    if inner.type ~= ast.TYPE_IDENTIFIER then
      emit_destructure(inner, var_name, indent, ctx, out, kind)
    end
  elseif target.type == ast.TYPE_OBJECT_PATTERN or target.type == ast.TYPE_ARRAY_PATTERN then
    local tmp = fresh_tmp()
    out[#out + 1] = cg.local_decl(tmp, access, indent)
    emit_destructure(target, tmp, indent, ctx, out, kind)
  end
end

emit_destructure = function(pattern, rhs, indent, ctx, out, kind)
  if pattern.type == ast.TYPE_OBJECT_PATTERN then
    out[#out + 1] = cg.expr_stmt(cg.call("_ljs_require_object_coercible", { rhs }), indent)
    local boxed = fresh_tmp()
    out[#out + 1] = cg.local_decl(boxed, cg.call("_ljs_to_object", { rhs }), indent)
    for _, prop_node in ipairs(pattern.properties) do
      if prop_node.type == ast.TYPE_REST_ELEMENT then
        local rest_name = prop_node.argument.name
        local scope = ctx.scopes[#ctx.scopes]
        local existing = scope[rest_name]
        local is_fwd = existing == "__fwd_func" or existing == "__fwd_var"
        if is_fwd then
          if existing == "__fwd_func" and (kind == "let" or kind == "const") then
            error("SyntaxError: Identifier '" .. rest_name .. "' has already been declared", 0)
          end
          scope[rest_name] = kind
        else
          scope_declare(ctx, rest_name, kind)
        end
        local collected = {}
        for _, p in ipairs(pattern.properties) do
          if p.type == ast.TYPE_PROPERTY then
            if p.key.type == ast.TYPE_IDENTIFIER then
              collected[#collected + 1] = cg.string(p.key.name)
            end
          end
        end
        local keys_expr = cg.array(collected)
        out[#out + 1] = cg.local_decl(rest_name, cg.call("_ljs_rest", { boxed, keys_expr }), indent)
      else
        local key_str
        if prop_node.key.type == ast.TYPE_IDENTIFIER then
          key_str = cg.string(prop_node.key.name)
        else
          key_str = emit(prop_node.key, indent, ctx)
        end
        local access = cg.member_index(boxed, key_str)
        emit_binding(prop_node.value, access, indent, ctx, out, kind)
      end
    end
  elseif pattern.type == ast.TYPE_ARRAY_PATTERN then
    local count = pattern.count or #pattern.elements
    for i = 1, count do
      local elem = pattern.elements[i]
      if elem == nil then
        -- hole: skip
      elseif elem.type == ast.TYPE_REST_ELEMENT then
        local rest_name = elem.argument.name
        local scope = ctx.scopes[#ctx.scopes]
        local existing = scope[rest_name]
        local is_fwd = existing == "__fwd_func" or existing == "__fwd_var"
        if is_fwd then
          if existing == "__fwd_func" and (kind == "let" or kind == "const") then
            error("SyntaxError: Identifier '" .. rest_name .. "' has already been declared", 0)
          end
          scope[rest_name] = kind
        else
          scope_declare(ctx, rest_name, kind)
        end
        out[#out + 1] = cg.local_decl(
          rest_name,
          cg.iife({
            cg.local_inline("_r", cg.array({ cg.call("table.unpack", { rhs, tostring(i) }) })),
            "_r.n = #" .. rhs .. " - " .. tostring(i - 1),
            cg.return_inline(cg.call("_ljs_arr_lit", { cg.call("_ljs_unpack", { "_r" }) })),
          }),
          indent
        )
      else
        local access = cg.member_index(rhs, tostring(i))
        emit_binding(elem, access, indent, ctx, out, kind)
      end
    end
  end
end

local emit_assign_binding

local function emit_assign_target(target, access, indent, ctx, out)
  if target.type == ast.TYPE_IDENTIFIER then
    if check_assign(ctx, target.name) then
      out[#out + 1] = cg.expr_stmt(cg.binop("=", cg.mangle_ident(target.name), access), indent)
    end
  elseif target.type == ast.TYPE_MEMBER_EXPRESSION then
    local obj = emit(target.object, indent, ctx)
    local is_proto = is_proto_member(target)
    if is_proto then
      out[#out + 1] = cg.expr_stmt(cg.call("_ljs_set_proto", { obj, access }), indent)
    else
      local prop
      if target.computed then
        prop = emit(target.property, indent, ctx)
      else
        prop = cg.string(target.property.name)
      end
      out[#out + 1] = cg.expr_stmt(cg.binop("=", cg.member_index(obj, prop), access), indent)
    end
  elseif target.type == ast.TYPE_ASSIGNMENT_PATTERN then
    local inner = target.left
    local default_expr = emit(target.right, indent, ctx)
    local var_name
    if inner.type == ast.TYPE_IDENTIFIER then
      var_name = cg.mangle_ident(inner.name)
      out[#out + 1] = cg.expr_stmt(cg.binop("=", var_name, access), indent)
    elseif inner.type == ast.TYPE_MEMBER_EXPRESSION then
      var_name = fresh_tmp()
      out[#out + 1] = cg.local_decl(var_name, access, indent)
      emit_assign_target(inner, var_name, indent, ctx, out)
    else
      var_name = fresh_tmp()
      out[#out + 1] = cg.local_decl(var_name, access, indent)
      emit_assign_binding(inner, var_name, indent, ctx, out)
    end
    out[#out + 1] = cg.if_stmt(
      "_ljs_is_undef(" .. var_name .. ")",
      cg.expr_stmt(cg.binop("=", var_name, default_expr), indent + 1),
      nil,
      nil,
      indent
    )
  elseif target.type == ast.TYPE_OBJECT_PATTERN or target.type == ast.TYPE_ARRAY_PATTERN then
    local tmp = fresh_tmp()
    out[#out + 1] = cg.local_decl(tmp, access, indent)
    emit_assign_binding(target, tmp, indent, ctx, out)
  end
end

emit_assign_binding = function(pattern, rhs, indent, ctx, out)
  if pattern.type == ast.TYPE_OBJECT_PATTERN then
    out[#out + 1] = cg.expr_stmt(cg.call("_ljs_require_object_coercible", { rhs }), indent)
    local boxed = fresh_tmp()
    out[#out + 1] = cg.local_decl(boxed, cg.call("_ljs_to_object", { rhs }), indent)
    for _, prop_node in ipairs(pattern.properties) do
      if prop_node.type == ast.TYPE_REST_ELEMENT then
        local rest_name = prop_node.argument.name
        local collected = {}
        for _, p in ipairs(pattern.properties) do
          if p.type == ast.TYPE_PROPERTY then
            if p.key.type == ast.TYPE_IDENTIFIER then
              collected[#collected + 1] = cg.string(p.key.name)
            end
          end
        end
        local keys_expr = cg.array(collected)
        out[#out + 1] = cg.expr_stmt(
          cg.binop("=", cg.mangle_ident(rest_name), cg.call("_ljs_rest", { boxed, keys_expr })),
          indent
        )
      else
        local key_str
        if prop_node.key.type == ast.TYPE_IDENTIFIER then
          key_str = cg.string(prop_node.key.name)
        else
          key_str = emit(prop_node.key, indent, ctx)
        end
        local access = cg.member_index(boxed, key_str)
        emit_assign_target(prop_node.value, access, indent, ctx, out)
      end
    end
  elseif pattern.type == ast.TYPE_ARRAY_PATTERN then
    out[#out + 1] = cg.expr_stmt(cg.call("_ljs_require_object_coercible", { rhs }), indent)
    local boxed = fresh_tmp()
    out[#out + 1] = cg.local_decl(boxed, cg.call("_ljs_to_object", { rhs }), indent)
    local count = pattern.count or #pattern.elements
    for i = 1, count do
      local elem = pattern.elements[i]
      if elem == nil then
        -- hole: skip
      elseif elem.type == ast.TYPE_REST_ELEMENT then
        local rest_name = elem.argument.name
        out[#out + 1] = cg.expr_stmt(
          cg.binop(
            "=",
            cg.mangle_ident(rest_name),
            cg.iife({
              cg.local_inline("_r", cg.array({ cg.call("table.unpack", { boxed, tostring(i) }) })),
              "_r.n = #" .. boxed .. " - " .. tostring(i - 1),
              cg.return_inline(cg.call("_ljs_arr_lit", { cg.call("_ljs_unpack", { "_r" }) })),
            })
          ),
          indent
        )
      else
        local access = cg.member_index(boxed, tostring(i))
        emit_assign_target(elem, access, indent, ctx, out)
      end
    end
  end
end

gen.VariableDeclaration = function(node, indent, ctx)
  if node.kind ~= "var" then
    local names_by_index = {}
    for i, decl in ipairs(node.declarations) do
      local names = extract_binding_names(decl.name)
      for _, n in ipairs(names) do
        names_by_index[#names_by_index + 1] = { name = n, index = i }
      end
    end
    for i, decl in ipairs(node.declarations) do
      if decl.init then
        for _, entry in ipairs(names_by_index) do
          if entry.index >= i then
            if references_identifier(decl.init, entry.name) then
              error("ReferenceError: Cannot access '" .. entry.name .. "' before initialization", 0)
            end
          end
        end
      end
    end
    local not_initialized = {}
    for _, d in ipairs(node.declarations) do
      for _, n in ipairs(extract_binding_names(d.name)) do
        not_initialized[n] = true
      end
    end
    for _, decl in ipairs(node.declarations) do
      local nt = decl.name.type
      if nt == ast.TYPE_OBJECT_PATTERN or nt == ast.TYPE_ARRAY_PATTERN then
        check_sequential_tdz(decl.name, not_initialized)
      end
      for _, n in ipairs(extract_binding_names(decl.name)) do
        not_initialized[n] = nil
      end
    end
  end
  local out = {}
  for _, decl in ipairs(node.declarations) do
    if node.kind == "const" and not decl.init then
      error("SyntaxError: Missing initializer in const declaration", 0)
    end
    local name_type = decl.name.type
    if name_type == ast.TYPE_OBJECT_PATTERN or name_type == ast.TYPE_ARRAY_PATTERN then
      if decl.init then
        local init_expr = emit(decl.init, indent, ctx)
        local tmp = fresh_tmp()
        out[#out + 1] = cg.local_decl(tmp, init_expr, indent)
        emit_destructure(decl.name, tmp, indent, ctx, out, node.kind)
      end
    else
      local scope = ctx.scopes[#ctx.scopes]
      local existing = scope[decl.name.name]
      local is_fwd = existing == "__fwd_func" or existing == "__fwd_var"
      if is_fwd then
        if existing == "__fwd_func" and (node.kind == "let" or node.kind == "const") then
          error("SyntaxError: Identifier '" .. decl.name.name .. "' has already been declared", 0)
        end
        scope[decl.name.name] = node.kind
      else
        scope_declare(ctx, decl.name.name, node.kind)
      end
      local init = decl.init
      if not init then
        if is_fwd then
          out[#out + 1] =
            cg.expr_stmt(cg.binop("=", cg.mangle_ident(decl.name.name), "_ljs_undefined"), indent)
        else
          out[#out + 1] = cg.local_decl(decl.name.name, "_ljs_undefined", indent)
        end
      elseif
        init.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
        or init.type == ast.TYPE_FUNCTION_EXPRESSION
      then
        local is_unique = init.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
          or (init.type == ast.TYPE_FUNCTION_EXPRESSION and init.is_method)
        local fn = emit_fn(init, indent, ctx, nil, is_unique, cg.mangle_ident(decl.name.name))
        local wrapper = (init.type == ast.TYPE_FUNCTION_EXPRESSION and not init.is_method)
            and "_ljs_ctor"
          or "_ljs_fn"
        local inferred_name
        if init.type == ast.TYPE_FUNCTION_EXPRESSION and init.name then
          inferred_name = cg.string(init.name)
        else
          inferred_name = cg.string(decl.name.name)
        end
        local len = tostring(expected_arg_count(init.params))
        if not is_fwd then
          out[#out + 1] = cg.local_decl(decl.name.name, nil, indent)
        end
        out[#out + 1] = cg.expr_stmt(
          cg.binop(
            "=",
            cg.mangle_ident(decl.name.name),
            cg.call(wrapper, { fn, inferred_name, len })
          ),
          indent
        )
      else
        if is_fwd then
          local expr_ctx = {}
          for k, v in pairs(ctx) do
            expr_ctx[k] = v
          end
          expr_ctx.force_expr = true
          out[#out + 1] = cg.expr_stmt(
            cg.binop("=", cg.mangle_ident(decl.name.name), emit(init, indent, expr_ctx)),
            indent
          )
        else
          local expr_ctx = {}
          for k, v in pairs(ctx) do
            expr_ctx[k] = v
          end
          expr_ctx.force_expr = true
          out[#out + 1] = cg.local_decl(decl.name.name, emit(init, indent, expr_ctx), indent)
        end
      end
    end
  end
  return table.concat(out)
end

gen.ReturnStatement = function(node, indent, ctx)
  if node.argument then
    local expr_ctx = {}
    for k, v in pairs(ctx) do
      expr_ctx[k] = v
    end
    expr_ctx.force_expr = true
    local expr = emit(node.argument, indent, expr_ctx)
    return cg.return_stmt(expr, indent)
  else
    return cg.return_stmt("_ljs_undefined", indent)
  end
end

-- error(msg, 0) — level 0 prevents pcall from adding position info to the message,
-- matching JS throw semantics (the thrown value IS the error).
gen.ThrowStatement = function(node, indent, ctx)
  return cg.expr_stmt(cg.call("error", { emit(node.argument, indent, ctx), "0" }), indent)
end

-- Declarations use the same split pattern as VariableDeclaration for the
-- Lua 5.5 closure upvalue workaround.
gen.FunctionDeclaration = function(node, indent, ctx)
  local fn = emit_fn(node, indent, ctx, nil, nil, cg.mangle_ident(node.name))
  local len = tostring(expected_arg_count(node.params))
  return cg.expr_stmt(
    cg.binop(
      "=",
      cg.mangle_ident(node.name),
      cg.call("_ljs_ctor", { fn, cg.string(node.name), len })
    ),
    indent
  )
end

--- Shared lowering logic for ClassDeclaration and ClassExpression.
-- Extracts the common class compilation into a single function; callers format
-- the result as either a statement (declaration) or expression (IIFE).
-- @param node (table) ClassDeclaration or ClassExpression AST node
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context
-- @param opts (table) { class_name: string, raw_name: string, extra_scope: table|nil }
-- @return (table) { class_name, ctor_init_expr, stmts }
local function lower_class(node, indent, ctx, opts)
  local class_name = opts.class_name
  local raw_name = opts.raw_name
  local extra_scope = opts.extra_scope
  local has_super = node.superClass ~= nil
  local super_code = has_super and emit(node.superClass, indent, ctx) or nil

  if has_super then
    ctx.super_stack[#ctx.super_stack + 1] = super_code
  end

  local constructor_method = nil
  local methods = {}
  local statics = {}

  for _, m in ipairs(node.body) do
    if m.kind == "constructor" then
      constructor_method = m
    elseif m.static then
      statics[#statics + 1] = m
    else
      methods[#methods + 1] = m
    end
  end

  local ctor_fn
  if constructor_method then
    ctor_fn = emit_fn(constructor_method.value, indent, ctx, extra_scope, true)
  elseif has_super then
    local params = { "_ljs_this", "..." }
    local body_code =
      cg.expr_stmt(cg.call("_ljs_call_this", { super_code, "_ljs_arrow_this", "..." }), indent + 1)
    body_code = cg.local_decl("_ljs_arrow_this", "_ljs_this", indent + 1) .. body_code
    ctor_fn = cg.fn_expr(cg.join(params), body_code, indent)
  else
    ctor_fn = cg.fn_expr("_ljs_this", "", indent)
  end

  local stmts = {}

  if has_super then
    stmts[#stmts + 1] = cg.binop(
      "=",
      cg.member_dot(class_name, "prototype"),
      cg.call("_ljs_object_create", { cg.nil_val(), cg.member_dot(super_code, "prototype") })
    )
    stmts[#stmts + 1] = cg.binop(
      "=",
      cg.member_dot(cg.member_dot(class_name, "prototype"), "constructor"),
      class_name
    )
  end

  for _, m in ipairs(methods) do
    local m_fn = emit_fn(m.value, indent, ctx, extra_scope, true)
    local m_name = method_key(m)
    local m_len = tostring(expected_arg_count(m.value.params))
    stmts[#stmts + 1] = cg.binop(
      "=",
      cg.member_index(cg.member_dot(class_name, "prototype"), m_name),
      cg.call("_ljs_fn", { m_fn, m_name, m_len })
    )
  end

  for _, m in ipairs(statics) do
    local m_fn = emit_fn(m.value, indent, ctx, extra_scope, true)
    local m_name = method_key(m)
    local m_len = tostring(expected_arg_count(m.value.params))
    stmts[#stmts + 1] = cg.binop(
      "=",
      cg.member_index(class_name, m_name),
      cg.call("_ljs_fn", { m_fn, m_name, m_len })
    )
  end

  if has_super then
    ctx.super_stack[#ctx.super_stack] = nil
  end

  return {
    class_name = class_name,
    ctor_init_expr = cg.call("_ljs_ctor", { ctor_fn, cg.string(raw_name), "0" }),
    stmts = stmts,
  }
end

gen.ClassDeclaration = function(node, indent, ctx)
  scope_declare(ctx, node.name, "let")
  local result = lower_class(node, indent, ctx, {
    class_name = cg.mangle_ident(node.name),
    raw_name = node.name,
    extra_scope = nil,
  })
  local out = cg.local_decl(result.class_name, result.ctor_init_expr, indent)
  for _, s in ipairs(result.stmts) do
    out = out .. cg.expr_stmt(s, indent)
  end
  return out
end

gen.ClassExpression = function(node, indent, ctx)
  local extra_scope = node.name and { cg.mangle_ident(node.name) } or nil
  local result = lower_class(node, indent, ctx, {
    class_name = cg.mangle_ident(node.name or "_ljs_class"),
    raw_name = node.name or "_ljs_class",
    extra_scope = extra_scope,
  })
  local iife_stmts = {}
  iife_stmts[#iife_stmts + 1] = cg.local_inline(result.class_name, result.ctor_init_expr)
  for _, s in ipairs(result.stmts) do
    iife_stmts[#iife_stmts + 1] = s
  end
  iife_stmts[#iife_stmts + 1] = cg.return_inline(result.class_name)
  return cg.iife(iife_stmts)
end

gen.FunctionExpression = function(node, indent, ctx)
  local callee_ref
  local fn_name_self_ref = node.name and references_identifier(node.body, node.name)
  if body_references_arguments(node.body) or fn_name_self_ref then
    callee_ref = fresh_tmp()
  end
  local fn = emit_fn(node, indent, ctx, nil, node.is_method, callee_ref)
  local len = tostring(expected_arg_count(node.params))
  if node.is_method then
    if callee_ref then
      return cg.iife({
        cg.local_inline(callee_ref, "nil"),
        cg.binop("=", callee_ref, cg.call("_ljs_fn", { fn, cg.string(node.name), len })),
        cg.return_inline(callee_ref),
      })
    end
    return cg.call("_ljs_fn", { fn, cg.string(node.name), len })
  end
  local name = node.name and cg.string(node.name) or "nil"
  if callee_ref then
    return cg.iife({
      cg.local_inline(callee_ref, "nil"),
      cg.binop("=", callee_ref, cg.call("_ljs_ctor", { fn, name, len })),
      cg.return_inline(callee_ref),
    })
  end
  return cg.call("_ljs_ctor", { fn, name, len })
end

gen.ArrowFunctionExpression = function(node, indent, ctx)
  local fn = emit_fn(node, indent, ctx, nil, true)
  local len = tostring(expected_arg_count(node.params))
  return cg.call("_ljs_fn", { fn, "nil", len })
end

-- === Control flow ===

gen.BlockStatement = function(node, indent, ctx)
  scope_push(ctx)
  local code = emit_body(node.body, indent + 1, ctx)
  scope_pop(ctx)
  return cg.do_block(code, indent)
end

emit_block_body = function(block_node, indent, ctx)
  scope_push(ctx)
  local code = emit_body(block_node.body, indent + 1, ctx)
  scope_pop(ctx)
  return code
end

emit_controlled_body = function(node, indent, ctx)
  if node.type == ast.TYPE_BLOCK_STATEMENT then
    return emit_block_body(node, indent, ctx)
  end
  return emit(node, indent, ctx)
end

gen.IfStatement = function(node, indent, ctx)
  local test, body, elseifs, else_body = collect_if_chain(node, indent, ctx)
  return cg.if_stmt(test, body, elseifs, else_body, indent)
end

local function get_continue_label(ctx)
  if
    ctx._current_loop_label
    and ctx._label_targets
    and ctx._label_targets[ctx._current_loop_label]
  then
    return ctx._label_targets[ctx._current_loop_label].cont
  end
  return "_continue"
end

local function get_loop_labels(ctx)
  if ctx._current_loop_label then
    return { ctx._current_loop_label }
  end
  return {}
end

gen.WhileStatement = function(node, indent, ctx)
  local test_code = cg.call("_ljs_to_boolean", { emit(node.test, indent, ctx) })
  local cont_label = get_continue_label(ctx)
  local loop_labels = get_loop_labels(ctx)
  local need_continue = has_continue_for(node.body, loop_labels)
  local prev = ctx._current_loop_label
  local prev_cont = ctx._current_continue_label
  ctx._current_loop_label = nil
  ctx._current_continue_label = cont_label
  local body = emit_controlled_body(node.body, indent, ctx)
  ctx._current_loop_label = prev
  ctx._current_continue_label = prev_cont
  if need_continue then
    body = cg.do_block(body, indent + 1) .. cg.label(cont_label, indent + 1)
  end
  return cg.while_stmt(test_code, body, indent)
end

-- JS do..while → Lua repeat..until. `until` takes an exit condition, so the
-- test is negated: JS `do {} while(cond)` → Lua `repeat until not cond`.
gen.DoWhileStatement = function(node, indent, ctx)
  local test_code = emit(node.test, indent, ctx)
  local cont_label = get_continue_label(ctx)
  local loop_labels = get_loop_labels(ctx)
  local need_continue = has_continue_for(node.body, loop_labels)
  local prev = ctx._current_loop_label
  local prev_cont = ctx._current_continue_label
  ctx._current_loop_label = nil
  ctx._current_continue_label = cont_label
  local body = emit_controlled_body(node.body, indent, ctx)
  ctx._current_loop_label = prev
  ctx._current_continue_label = prev_cont
  if need_continue then
    body = cg.do_block(body, indent + 1) .. cg.label(cont_label, indent + 1)
  end
  local negated = cg.unop("not", cg.call("_ljs_to_boolean", { test_code }))
  return cg.repeat_until(negated, body, indent)
end

gen.ForOfStatement = function(node, indent, ctx)
  local decl_name, pattern_lhs, var_name = prepare_for_loop_lhs(node)
  local iterable = emit(node.right, indent, ctx)
  local iter_tmp = fresh_tmp()
  local idx_tmp = fresh_tmp()
  scope_push(ctx)
  if var_name then
    scope_declare(
      ctx,
      var_name,
      node.left.type == ast.TYPE_VARIABLE_DECLARATION and node.left.kind or "let"
    )
  elseif pattern_lhs and node.left.type == ast.TYPE_VARIABLE_DECLARATION then
    local names = extract_binding_names(decl_name)
    for _, n in ipairs(names) do
      scope_declare(ctx, n, "let")
    end
  end
  local cont_label = get_continue_label(ctx)
  local loop_labels = get_loop_labels(ctx)
  local need_continue = has_continue_for(node.body, loop_labels)
  local prev = ctx._current_loop_label
  local prev_cont = ctx._current_continue_label
  ctx._current_loop_label = nil
  ctx._current_continue_label = cont_label
  local body = emit_controlled_body(node.body, indent, ctx)
  ctx._current_loop_label = prev
  ctx._current_continue_label = prev_cont
  local prefix
  if pattern_lhs then
    local val_tmp = fresh_tmp()
    local out = {}
    out[#out + 1] = cg.local_decl(val_tmp, cg.member_index(iter_tmp, idx_tmp), indent + 1)
    if node.left.type == ast.TYPE_VARIABLE_DECLARATION then
      local names = extract_binding_names(decl_name)
      if #names > 0 then
        out[#out + 1] = cg.local_decl(cg.join(names), nil, indent + 1)
      end
    end
    emit_assign_binding(decl_name, val_tmp, indent + 1, ctx, out)
    prefix = table.concat(out)
  else
    prefix = cg.local_decl(var_name, cg.member_index(iter_tmp, idx_tmp), indent + 1)
  end
  body = prefix .. body
  if need_continue then
    body = cg.do_block(body, indent + 1) .. cg.label(cont_label, indent + 1)
  end
  scope_pop(ctx)
  return cg.local_decl(iter_tmp, cg.call("_ljs_iter_string", { iterable }), indent)
    .. cg.numeric_for(idx_tmp, "1", cg.member_dot(iter_tmp, "length"), body, indent)
end

-- JS for..in → _ljs_for_in_keys(). Iterates own + enumerable keys via
-- _ljs_for_in_keys. Does not walk prototype chain.
gen.ForInStatement = function(node, indent, ctx)
  local decl_name, pattern_lhs, var_name = prepare_for_loop_lhs(node)
  scope_push(ctx)
  if var_name then
    scope_declare(
      ctx,
      var_name,
      node.left.type == ast.TYPE_VARIABLE_DECLARATION and node.left.kind or "let"
    )
  elseif pattern_lhs and node.left.type == ast.TYPE_VARIABLE_DECLARATION then
    local names = extract_binding_names(decl_name)
    for _, n in ipairs(names) do
      scope_declare(ctx, n, "let")
    end
  end
  local iter_tmp = fresh_tmp()
  local idx_tmp = fresh_tmp()
  local cont_label = get_continue_label(ctx)
  local loop_labels = get_loop_labels(ctx)
  local need_continue = has_continue_for(node.body, loop_labels)
  local prev = ctx._current_loop_label
  local prev_cont = ctx._current_continue_label
  ctx._current_loop_label = nil
  ctx._current_continue_label = cont_label
  local body = emit_controlled_body(node.body, indent, ctx)
  ctx._current_loop_label = prev
  ctx._current_continue_label = prev_cont
  local prefix
  if pattern_lhs then
    local val_tmp = fresh_tmp()
    local out = {}
    out[#out + 1] = cg.local_decl(val_tmp, cg.member_index(iter_tmp, idx_tmp), indent + 1)
    if node.left.type == ast.TYPE_VARIABLE_DECLARATION then
      local names = extract_binding_names(decl_name)
      if #names > 0 then
        out[#out + 1] = cg.local_decl(cg.join(names), nil, indent + 1)
      end
    end
    emit_assign_binding(decl_name, val_tmp, indent + 1, ctx, out)
    prefix = table.concat(out)
  else
    prefix = cg.local_decl(var_name, cg.member_index(iter_tmp, idx_tmp), indent + 1)
  end
  body = prefix .. body
  if need_continue then
    body = cg.do_block(body, indent + 1) .. cg.label(cont_label, indent + 1)
  end
  scope_pop(ctx)
  local keys_expr = cg.call("_ljs_for_in_keys", { emit(node.right, indent, ctx) })
  return cg.local_decl(iter_tmp, keys_expr, indent)
    .. cg.numeric_for(idx_tmp, "1", "#" .. iter_tmp, body, indent)
end

-- C-style for → init statement + while loop. The init is emitted as a separate
-- statement BEFORE the while so it runs once; the update runs at the END of
-- each loop iteration body (before the continue label, if present).
gen.ForStatement = function(node, indent, ctx)
  local parts = {}
  scope_push(ctx)
  if node.init then
    parts[#parts + 1] = emit(node.init, indent, ctx)
  end
  local test_code = node.test and cg.call("_ljs_to_boolean", { emit(node.test, indent, ctx) })
    or "true"
  local cont_label = get_continue_label(ctx)
  local loop_labels = get_loop_labels(ctx)
  local has_cont = has_continue_for(node.body, loop_labels)
  local prev = ctx._current_loop_label
  local prev_cont = ctx._current_continue_label
  ctx._current_loop_label = nil
  ctx._current_continue_label = cont_label
  local body = emit_controlled_body(node.body, indent, ctx)
  ctx._current_loop_label = prev
  ctx._current_continue_label = prev_cont
  if has_cont then
    body = cg.do_block(body, indent + 1) .. cg.label(cont_label, indent + 1)
  end
  if node.update and (has_cont or not body_ends_unconditionally(node.body)) then
    local stmt_fn = gen_stmt[node.update.type]
    if stmt_fn then
      body = body .. stmt_fn(node.update, indent + 1, ctx)
    else
      body = body .. cg.expr_stmt(emit(node.update, indent + 1, ctx), indent + 1)
    end
  end
  scope_pop(ctx)
  parts[#parts + 1] = cg.while_stmt(test_code, body, indent)
  return table.concat(parts)
end

-- Switch lowering: chained if/elseif with fallthrough via `_ljs_matched` flag,
-- wrapped in `for _ = 1, 1 do ... end` so that `break` exits the switch
-- without breaking the enclosing loop. Each case sets `_ljs_matched = true`;
-- subsequent cases check `_ljs_matched or _ljs_sw == test` for fallthrough.
gen.SwitchStatement = function(node, indent, ctx)
  local disc = emit(node.discriminant, indent, ctx)
  local parts = {}
  parts[#parts + 1] = cg.local_decl("_ljs_sw", disc, indent)
  parts[#parts + 1] = cg.local_decl("_ljs_matched", "false", indent)
  scope_push(ctx)
  local cases_body = {}
  for _, case in ipairs(node.cases) do
    local case_body = cg.expr_stmt("_ljs_matched = true", indent + 2)
    for _, stmt in ipairs(case.consequent) do
      case_body = case_body .. emit(stmt, indent + 2, ctx)
    end
    if case.test then
      local test_code = emit(case.test, indent, ctx)
      local test_expr = cg.binop("or", "_ljs_matched", cg.binop("==", "_ljs_sw", test_code))
      cases_body[#cases_body + 1] = cg.if_stmt(test_expr, case_body, nil, nil, indent + 1)
    else
      cases_body[#cases_body + 1] = cg.if_stmt("true", case_body, nil, nil, indent + 1)
    end
  end
  scope_pop(ctx)
  parts[#parts + 1] = cg.numeric_for("_", "1", "1", table.concat(cases_body), indent)
  return table.concat(parts)
end

gen.LabelledStatement = function(node, indent, ctx)
  ctx._label_targets = ctx._label_targets or {}

  local is_iteration = labelled_body_is_iteration(node.body)

  if is_iteration then
    if ctx._pending_iteration_label then
      ctx._label_targets[node.label] = ctx._label_targets[ctx._pending_iteration_label]
      local body_code = emit(node.body, indent, ctx)
      return body_code
    end
    local prefix = fresh_label()
    local targets = { brk = prefix .. "_brk", cont = prefix .. "_cont" }
    ctx._label_targets[node.label] = targets
    ctx._pending_iteration_label = node.label
    local prev_loop_label = ctx._current_loop_label
    ctx._current_loop_label = node.label
    local body_code = emit(node.body, indent, ctx)
    ctx._current_loop_label = prev_loop_label
    ctx._pending_iteration_label = nil
    return body_code .. cg.label(targets.brk, indent)
  end

  local prefix = fresh_label()
  local targets = { brk = prefix .. "_brk" }
  ctx._label_targets[node.label] = targets
  local body_code = emit(node.body, indent, ctx)
  ctx._label_targets[node.label] = nil
  return body_code .. cg.label(targets.brk, indent)
end

gen.BreakStatement = function(node, indent, ctx)
  if node.label then
    local targets = ctx._label_targets and ctx._label_targets[node.label]
    if targets then
      return cg.goto_stmt(targets.brk, indent)
    end
  end
  return cg.break_stmt(indent)
end

gen.ContinueStatement = function(node, indent, ctx)
  if node.label then
    local targets = ctx._label_targets and ctx._label_targets[node.label]
    if targets then
      return cg.goto_stmt(targets.cont, indent)
    end
  end
  return cg.goto_stmt(ctx._current_continue_label or "_continue", indent)
end

-- === Exception handling ===

-- try/catch/finally lowering via pcall. Three patterns:
--   1) try+finally (no catch): pcall + finally + conditional rethrow
--   2) try+catch+finally: pcall into (ok, err) + catch if not ok + finally
--   3) try+catch (no finally): pcall into (ok, err) + catch if not ok
-- The pcall wraps the try body in an anonymous function to delimit its scope.
gen.TryStatement = function(node, indent, ctx)
  local rethrow = not not ctx._in_try_pcall
  local cf = detect_control_flow(node.block) or {}
  local block = (next(cf) ~= nil) and transform_control_flow(node.block) or node.block

  local prev = ctx._in_try_pcall
  ctx._in_try_pcall = true
  local try_body = emit(block, indent + 1, ctx)
  ctx._in_try_pcall = prev

  local param = node.handler and node.handler.param.name or "_ljs_err"
  local catch_body = ""
  if node.handler then
    scope_push(ctx)
    scope_declare(ctx, param, "let")
    catch_body = emit_block_body(node.handler.body, indent + 1, ctx)
    scope_pop(ctx)
  end

  local finalizer_body = ""
  if node.finalizer then
    finalizer_body = emit(node.finalizer, indent, ctx)
  end

  local pcall_fn = cg.fn_expr("", try_body, indent + 1)
  local pcall_expr = cg.call("pcall", { pcall_fn })

  -- Base pcall for the try block
  local pcall_line = cg.local_decl(cg.join({ "_ljs_ok", param }), pcall_expr, indent)

  if not node.finalizer then
    -- No finally: standard try/catch logic
    local cf_check = sentinel_handler(indent + 1, param, cf, rethrow, ctx)
    local catch_inner = ""
    if node.handler then
      catch_inner = catch_body
    else
      catch_inner = cg.expr_stmt(cg.call("error", { param, "0" }), indent + 2)
    end
    local catch_block =
      cg.if_stmt(cg.unop("not", "_ljs_ok"), cf_check .. catch_inner, nil, nil, indent)
    return pcall_line .. catch_block
  end

  -- With finally: we must ensure finally runs even if catch throws.
  -- We'll use a 'handler' pcall if catch is present.
  local sentinel_test = cg.binop(
    "and",
    cg.binop("==", cg.call("type", { param }), cg.string("table")),
    cg.call("rawget", { param, cg.string("_ljs_cf") })
  )
  local handler_body = ""
  if node.handler then
    handler_body = cg.if_stmt(
      cg.binop("and", cg.unop("not", "_ljs_ok"), cg.unop("not", cg.paren(sentinel_test))),
      catch_body,
      nil,
      nil,
      indent + 1
    )
  end

  -- Wrap catch + try result in ANOTHER pcall if we have a finally
  local wrapper_fn = cg.fn_expr("", handler_body, indent + 1)
  local wrapper_pcall = cg.call("pcall", { wrapper_fn })
  local wrapper_line = cg.local_decl("_ljs_ok_wrap, _ljs_err_wrap", wrapper_pcall, indent)

  -- The finally block runs now
  local result = pcall_line .. wrapper_line .. finalizer_body

  -- Now handle re-throwing or control flow
  -- We need to check both the original try pcall and the wrapper pcall.
  -- If original was a sentinel, it's in `param`.
  -- If wrapper failed, the error is in `_ljs_err_wrap`.

  -- First, check for sentinels from the try block.
  local cf_check = sentinel_handler(indent, param, cf, rethrow, ctx)

  -- Then handle errors from catch (or rethrow original error if catch didn't run)
  local final_rethrow = cg.if_stmt(
    cg.unop("not", "_ljs_ok_wrap"),
    cg.expr_stmt(cg.call("error", { "_ljs_err_wrap", "0" }), indent + 1),
    nil,
    nil,
    indent
  )

  -- If there was no catch, we still need to rethrow the original error if it wasn't a sentinel.
  if not node.handler then
    final_rethrow = final_rethrow
      .. cg.if_stmt(
        cg.unop("not", "_ljs_ok"),
        cg.expr_stmt(cg.call("error", { param, "0" }), indent + 1),
        nil,
        nil,
        indent
      )
  end

  return result .. cf_check .. final_rethrow
end

-- === Expressions ===

local SIMPLE_OPS = {
  ["+"] = "_ljs_add",
  ["-"] = "_ljs_sub",
  ["*"] = "_ljs_mul",
  ["/"] = "_ljs_div",
  ["**"] = "_ljs_pow",
  ["&"] = "_ljs_band",
  ["|"] = "_ljs_bor",
  ["^"] = "_ljs_bxor",
  ["<<"] = "_ljs_shl",
  [">>"] = "_ljs_shr",
  [">>>"] = "_ljs_usr",
  ["<"] = "_ljs_lt",
  [">"] = "_ljs_gt",
  ["<="] = "_ljs_le",
  [">="] = "_ljs_ge",
  ["instanceof"] = "_ljs_instanceof",
}

local COMPOUND_OPS = {
  ["+="] = "_ljs_add",
  ["-="] = "_ljs_sub",
  ["*="] = "_ljs_mul",
  ["/="] = "_ljs_div",
  ["**="] = "_ljs_pow",
  ["&="] = "_ljs_band",
  ["|="] = "_ljs_bor",
  ["^="] = "_ljs_bxor",
  ["<<="] = "_ljs_shl",
  [">>="] = "_ljs_shr",
  [">>>="] = "_ljs_usr",
}

local member_ref
local build_member_ref
local ref_lhs
local emit_ref_inits

--- Emit a compound assignment (e.g., `b += 5`) as a Lua expression.
--- Returns an IIFE that evaluates the compound op, assigns to the LHS, and
--- returns the assigned value. Used when a destructuring pattern LHS of `=`
--- has a compound assignment as RHS — the normal emit path produces a statement
--- string which cannot be used as an expression value.
--- Handles member expression LHS (via member_ref) and simple identifier LHS.
local function emit_compound_expr(node, indent, ctx)
  local lhs = node.left
  local can_assign = true
  if lhs.type == ast.TYPE_IDENTIFIER then
    can_assign = check_assign(ctx, lhs.name)
  end
  local refs = { build_member_ref(lhs, indent, ctx) }
  local inner_ref = refs[#refs]
  local inner_val = ref_lhs(inner_ref)
  local right_val
  if
    node.right.type == ast.TYPE_BINARY_EXPRESSION
    and (COMPOUND_OPS[node.right.operator] or node.right.operator == "%=")
  then
    right_val = emit_compound_expr(node.right, indent, ctx)
  else
    right_val = emit(node.right, indent, ctx)
  end
  local value
  local helper = COMPOUND_OPS[node.operator]
  if helper then
    value = cg.call(helper, { inner_val, right_val })
  else
    value = cg.call("_ljs_mod", {
      cg.call("_ljs_to_number", { inner_val }),
      cg.call("_ljs_to_number", { right_val }),
    })
  end
  local vtmp = fresh_tmp()
  local stmts = {}
  emit_ref_inits(refs, stmts)
  stmts[#stmts + 1] = cg.local_inline(vtmp, value)
  if can_assign then
    for i = #refs, 1, -1 do
      stmts[#stmts + 1] = cg.binop("=", ref_lhs(refs[i]), vtmp)
    end
  end
  stmts[#stmts + 1] = cg.return_inline(vtmp)
  return cg.iife(stmts)
end

gen.BinaryExpression = function(node, indent, ctx)
  local op = node.operator
  if
    op == "="
    and (node.left.type == ast.TYPE_ARRAY_PATTERN or node.left.type == ast.TYPE_OBJECT_PATTERN)
  then
    local right
    if
      node.right.type == ast.TYPE_BINARY_EXPRESSION
      and (COMPOUND_OPS[node.right.operator] or node.right.operator == "%=")
    then
      right = emit_compound_expr(node.right, indent, ctx)
    else
      right = emit(node.right, indent, ctx)
    end
    local tmp = fresh_tmp()
    local out = {}
    out[#out + 1] = cg.local_inline(tmp, right)
    emit_assign_binding(node.left, tmp, indent, ctx, out)
    out[#out + 1] = cg.return_inline(tmp)
    return cg.iife(out)
  end
  if op == "=" and node.right.type == ast.TYPE_BINARY_EXPRESSION then
    local right_op = node.right.operator
    if right_op == "=" then
      local targets = { node.left }
      local current = node.right
      while current.type == ast.TYPE_BINARY_EXPRESSION and current.operator == "=" do
        targets[#targets + 1] = current.left
        current = current.right
      end
      local can_assign = {}
      for i, lhs in ipairs(targets) do
        if lhs.type == ast.TYPE_IDENTIFIER then
          can_assign[i] = check_assign(ctx, lhs.name)
        else
          can_assign[i] = true
        end
      end
      local refs = {}
      for _, lhs in ipairs(targets) do
        refs[#refs + 1] = build_member_ref(lhs, indent, ctx)
      end
      local stmts = {}
      emit_ref_inits(refs, stmts)
      local value
      if
        current.type == ast.TYPE_BINARY_EXPRESSION
        and (COMPOUND_OPS[current.operator] or current.operator == "%=")
      then
        value = emit_compound_expr(current, indent, ctx)
      else
        value = emit(current, indent, ctx)
      end
      local tmp = fresh_tmp()
      stmts[#stmts + 1] = cg.local_inline(tmp, value)
      for i = #refs, 1, -1 do
        if can_assign[i] then
          local r = refs[i]
          stmts[#stmts + 1] = cg.binop("=", ref_lhs(r), tmp)
        end
      end
      stmts[#stmts + 1] = cg.return_inline(tmp)
      return cg.iife(stmts)
    elseif COMPOUND_OPS[right_op] or right_op == "%=" then
      -- a = b += 5  or  a = b %= 5
      -- Per §13.15.2: evaluate LHS refs outer→inner, compute value,
      -- then PutValue inner→outer (reverse of evaluation order)
      local targets = { node.left, node.right.left }
      local can_assign = {}
      for i, lhs in ipairs(targets) do
        if lhs.type == ast.TYPE_IDENTIFIER then
          can_assign[i] = check_assign(ctx, lhs.name)
        else
          can_assign[i] = true
        end
      end
      local refs = {}
      for _, lhs in ipairs(targets) do
        refs[#refs + 1] = build_member_ref(lhs, indent, ctx)
      end
      local inner_val = ref_lhs(refs[#refs])
      local right_val = emit(node.right.right, indent, ctx)
      local value
      local helper = COMPOUND_OPS[right_op]
      if helper then
        value = cg.call(helper, { inner_val, right_val })
      else
        value = cg.call("_ljs_mod", {
          cg.call("_ljs_to_number", { inner_val }),
          cg.call("_ljs_to_number", { right_val }),
        })
      end
      local tmp = fresh_tmp()
      local stmts = {}
      emit_ref_inits(refs, stmts)
      stmts[#stmts + 1] = cg.local_inline(tmp, value)
      for i = #refs, 1, -1 do
        if can_assign[i] then
          stmts[#stmts + 1] = cg.binop("=", ref_lhs(refs[i]), tmp)
        end
      end
      stmts[#stmts + 1] = cg.return_inline(tmp)
      return cg.iife(stmts)
    end
  end
  local ident_can_assign = true
  if node.left.type == ast.TYPE_IDENTIFIER then
    if op == "=" or COMPOUND_OPS[op] or op == "%=" then
      ident_can_assign = check_assign(ctx, node.left.name)
    end
  end
  if op == "=" and node.left.type == ast.TYPE_MEMBER_EXPRESSION then
    local lhs = node.left
    local is_proto = is_proto_member(lhs)
    if is_proto then
      local obj = emit(lhs.object, indent, ctx)
      local value = emit(node.right, indent, ctx)
      return cg.call("_ljs_set_proto", { obj, value })
    end
  end
  local expr_ctx = {}
  for k, v in pairs(ctx) do
    expr_ctx[k] = v
  end
  expr_ctx.force_expr = true
  local left = emit(node.left, indent, expr_ctx)
  local right = emit(node.right, indent, expr_ctx)
  local helper = SIMPLE_OPS[op]
  if helper then
    return cg.call(helper, { left, right })
  end
  local compound_helper = COMPOUND_OPS[op]
  if compound_helper then
    if not ident_can_assign then
      return emit_compound_expr(node, indent, ctx)
    end
    if ctx.force_expr or node.left.type == ast.TYPE_MEMBER_EXPRESSION then
      return emit_compound_expr(node, indent, ctx)
    else
      return cg.binop("=", left, cg.call(compound_helper, { left, right }))
    end
  end
  if op == "%=" then
    if not ident_can_assign then
      return emit_compound_expr(node, indent, ctx)
    end
    if ctx.force_expr or node.left.type == ast.TYPE_MEMBER_EXPRESSION then
      return emit_compound_expr(node, indent, ctx)
    else
      return cg.binop(
        "=",
        left,
        cg.call(
          "_ljs_mod",
          { cg.call("_ljs_to_number", { left }), cg.call("_ljs_to_number", { right }) }
        )
      )
    end
  end
  if op == "=" then
    if not ident_can_assign then
      local tmp = fresh_tmp()
      return cg.iife({
        cg.local_inline(tmp, right),
        cg.return_inline(tmp),
      })
    end
    if ctx.force_expr then
      local tmp = fresh_tmp()
      return cg.iife({
        cg.local_inline(tmp, right),
        cg.binop("=", left, tmp),
        cg.return_inline(tmp),
      })
    else
      return cg.binop("=", left, right)
    end
  elseif op == "===" then
    return cg.call("_ljs_strict_eq", { left, right })
  elseif op == "!==" then
    return cg.unop("not", cg.call("_ljs_strict_eq", { left, right }))
  -- Equality with helper
  elseif op == "==" then
    return cg.call("_ljs_eq", { left, right })
  elseif op == "!=" then
    return cg.unop("not", cg.call("_ljs_eq", { left, right }))
  -- Logical (IIFE short-circuit)
  elseif op == "&&" then
    return cg.iife({
      cg.local_inline("_ljs_v", left),
      cg.inline_if_return(cg.call("_ljs_to_boolean", { "_ljs_v" }), right, "_ljs_v"),
    })
  elseif op == "||" then
    return cg.iife({
      cg.local_inline("_ljs_v", left),
      cg.inline_if_return(cg.call("_ljs_to_boolean", { "_ljs_v" }), "_ljs_v", right),
    })
  elseif op == "??" then
    return cg.iife({
      cg.local_inline("_ljs_v", left),
      cg.inline_if_return(cg.call("_ljs_is_nilish", { "_ljs_v" }), right, "_ljs_v"),
    })
  -- in operator
  elseif op == "in" then
    local key_code
    if node.left.type == ast.TYPE_STRING_LITERAL then
      key_code = left
    elseif node.left.type == ast.TYPE_NUMBER_LITERAL then
      key_code = cg.binop("+", cg.paren(left), "1")
    else
      key_code = cg.call("_ljs_index", { left })
    end
    local right_expr = right:sub(1, 1) == "{" and cg.paren(right) or right
    return cg.call("_ljs_has_property", { right_expr, key_code })
  -- Arithmetic special: modulo
  elseif op == "%" then
    return cg.call(
      "_ljs_mod",
      { cg.call("_ljs_to_number", { left }), cg.call("_ljs_to_number", { right }) }
    )
  else
    return cg.binop(op, left, right)
  end
end

gen.UnaryExpression = function(node, indent, ctx)
  if
    node.operator == "-"
    and node.argument.type == ast.TYPE_NUMBER_LITERAL
    and node.argument.value == 0
  then
    return cg.paren(cg.binop("/", cg.unop("-", "1"), "math.huge"))
  end
  local expr = emit(node.argument, indent, ctx)
  if node.operator == "!" then
    return cg.unop("not", cg.call("_ljs_to_boolean", { expr }))
  elseif node.operator == "~" then
    return cg.call("_ljs_bnot", { expr })
  elseif node.operator == "+" then
    return cg.call("_ljs_to_number", { expr })
  end
  return cg.call("_ljs_neg", { expr })
end

--- Compute the Lua key for a MemberExpression.
-- Computed string keys are used as-is. Computed non-string keys (numbers) get
-- +1 to convert JS 0-based indices to Lua 1-based. Non-computed keys become
-- Lua string keys via cg.string().
-- @param node (table) MemberExpression AST node
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context
-- @return (string) Lua expression for the key
local function member_key(node, indent, ctx)
  if node.computed then
    if node.property.type == ast.TYPE_STRING_LITERAL then
      return emit(node.property, indent, ctx)
    end
    if node.property.type == ast.TYPE_NUMBER_LITERAL then
      return cg.binop("+", cg.paren(emit(node.property, indent, ctx)), "1")
    end
    return cg.call("_ljs_index", { emit(node.property, indent, ctx) })
  end
  return cg.string(node.property.name)
end

member_ref = function(node, indent, ctx)
  if node.type ~= ast.TYPE_MEMBER_EXPRESSION then
    return nil, nil, nil
  end
  local obj
  if node.object.type == ast.TYPE_SUPER_EXPRESSION then
    local super_parent = ctx.super_stack[#ctx.super_stack]
    obj = cg.member_dot(super_parent, "prototype")
  else
    obj = emit(node.object, indent, ctx)
  end
  obj = cg.call("_ljs_to_object", { obj })
  if node.computed then
    return obj, nil, member_key(node, indent, ctx)
  end
  return obj, node.property.name, nil
end

build_member_ref = function(lhs, indent, ctx)
  local obj_code, prop_name, key_code = member_ref(lhs, indent, ctx)
  if not obj_code then
    return { name = lhs.name }
  end
  local entry = { tmp = fresh_tmp(), obj_code = obj_code }
  if key_code then
    entry.key_tmp = fresh_tmp()
    entry.key_code = key_code
  else
    entry.prop_name = prop_name
  end
  return entry
end

ref_lhs = function(r)
  if r.name then
    return cg.mangle_ident(r.name)
  end
  if r.key_tmp then
    return cg.member_index(r.tmp, r.key_tmp)
  end
  return cg.member_dot(r.tmp, r.prop_name)
end

emit_ref_inits = function(refs, stmts)
  for _, r in ipairs(refs) do
    if r.obj_code then
      stmts[#stmts + 1] = cg.local_inline(r.tmp, r.obj_code)
    end
    if r.key_tmp then
      stmts[#stmts + 1] = cg.local_inline(r.key_tmp, r.key_code)
    end
  end
end

local function delete_key_and_obj(arg, indent, ctx)
  if arg.type ~= ast.TYPE_MEMBER_EXPRESSION then
    return nil, nil
  end
  local obj = emit(arg.object, indent, ctx)
  obj = cg.call("_ljs_to_object", { obj })
  local key = member_key(arg, indent, ctx)
  return obj, key
end

gen.DeleteExpression = function(node, indent, ctx)
  local obj, key = delete_key_and_obj(node.argument, indent, ctx)
  if obj then
    return cg.call("_ljs_delete", { obj, key })
  end
  local arg = node.argument
  if arg.type == ast.TYPE_UNDEFINED_LITERAL then
    return "false"
  end
  if arg.type == ast.TYPE_IDENTIFIER then
    if arg.name == "NaN" or arg.name == "Infinity" then
      return "false"
    end
    if scope_lookup(ctx, arg.name) then
      return "false"
    end
  end
  return "true"
end

gen.TypeofExpression = function(node, indent, ctx)
  return cg.call("_ljs_typeof", { emit(node.argument, indent, ctx) })
end

gen.VoidExpression = function(node, indent, ctx)
  local expr = emit(node.argument, indent, ctx)
  return cg.iife({ cg.local_inline("_", expr), cg.return_inline("_ljs_undefined") })
end

-- Expression-context ++/--: wrapped in IIFE to return the value.
-- Prefix returns the new value; postfix saves old value, increments, returns old.
gen.UpdateExpression = function(node, indent, ctx)
  local can_assign = true
  if node.argument.type == ast.TYPE_IDENTIFIER then
    can_assign = check_assign(ctx, node.argument.name)
  end
  local arg = emit(node.argument, indent, ctx)
  local val
  if node.operator == "++" then
    val = cg.binop("+", cg.call("_ljs_to_number", { arg }), "1")
  else
    val = cg.call("_ljs_sub", { arg, "1" })
  end
  if not can_assign then
    if node.prefix then
      return val
    end
    return cg.call("_ljs_to_number", { arg })
  end
  if node.prefix then
    return cg.iife({ cg.binop("=", arg, val), cg.return_inline(arg) })
  end
  return cg.iife({
    cg.local_inline("_t", cg.call("_ljs_to_number", { arg })),
    cg.binop("=", arg, val),
    cg.return_inline("_t"),
  })
end

gen.ConditionalExpression = function(node, indent, ctx)
  local test_code = cg.call("_ljs_to_boolean", { emit(node.test, indent, ctx) })
  local expr_ctx = {}
  for k, v in pairs(ctx) do
    expr_ctx[k] = v
  end
  expr_ctx.force_expr = true
  local cons_code = emit(node.consequent, indent, expr_ctx)
  local alt_code = emit(node.alternate, indent, expr_ctx)
  return cg.iife({ cg.inline_if_return(test_code, cons_code, alt_code) })
end

gen.SequenceExpression = function(node, indent, ctx)
  local stmts = {}
  for i = 1, #node.expressions - 1 do
    local expr = emit(node.expressions[i], indent, ctx)
    if expr_produces_valid_stmt(node.expressions[i]) then
      stmts[#stmts + 1] = expr
    else
      stmts[#stmts + 1] = cg.local_inline("_", expr)
    end
  end
  stmts[#stmts + 1] = cg.return_inline(emit(node.expressions[#node.expressions], indent, ctx))
  return cg.iife(stmts)
end

-- Call emission: four dispatch paths checked in order:
--   1) super() → direct parent constructor call with current instance
--   2) super.method() → _ljs_super_call with parent prototype
--   3) obj.method() → _ljs_call_member (passes obj as _ljs_this)
--   4) fn() → _ljs_call (passes nil as _ljs_this)
local function has_spread_element(nodes)
  for _, n in ipairs(nodes) do
    if n.type == ast.TYPE_SPREAD_ELEMENT then
      return true
    end
  end
  return false
end

local function emit_spread_args(nodes, indent, ctx)
  local args = {}
  local spread_ctx = {}
  for k, v in pairs(ctx) do
    spread_ctx[k] = v
  end
  spread_ctx.force_expr = true
  for _, n in ipairs(nodes) do
    if n.type == ast.TYPE_SPREAD_ELEMENT then
      args[#args + 1] = emit(n.argument, indent, spread_ctx)
      args[#args + 1] = "true"
    else
      args[#args + 1] = emit(n, indent, spread_ctx)
      args[#args + 1] = "false"
    end
  end
  return args
end

gen.CallExpression = function(node, indent, ctx)
  local has_spread = has_spread_element(node.arguments)

  if has_spread then
    local spread_args = emit_spread_args(node.arguments, indent, ctx)
    local build_call = cg.call("_ljs_spread_build", spread_args)
    local unpack_call = cg.call("_ljs_unpack", { "_s" })

    if node.callee.type == ast.TYPE_SUPER_EXPRESSION then
      local super_parent = ctx.super_stack[#ctx.super_stack]
      return cg.iife({
        cg.local_inline("_s", build_call),
        cg.return_inline(
          cg.call("_ljs_call_this", { super_parent, "_ljs_arrow_this", unpack_call })
        ),
      })
    end

    if
      node.callee.type == ast.TYPE_MEMBER_EXPRESSION
      and node.callee.object.type == ast.TYPE_SUPER_EXPRESSION
    then
      local super_parent = ctx.super_stack[#ctx.super_stack]
      local proto = cg.member_dot(super_parent, "prototype")
      local key_expr = member_key(node.callee, indent, ctx)
      return cg.iife({
        cg.local_inline("_s", build_call),
        cg.return_inline(
          cg.call("_ljs_super_call", { proto, key_expr, "_ljs_arrow_this", unpack_call })
        ),
      })
    end

    if node.callee.type == ast.TYPE_MEMBER_EXPRESSION then
      local obj_expr = emit(node.callee.object, indent, ctx)
      local key_expr = member_key(node.callee, indent, ctx)
      return cg.iife({
        cg.local_inline("_s", build_call),
        cg.return_inline(cg.call("_ljs_call_member", { obj_expr, key_expr, unpack_call })),
      })
    end

    return cg.iife({
      cg.local_inline("_s", build_call),
      cg.return_inline(cg.call("_ljs_call", { emit(node.callee, indent, ctx), unpack_call })),
    })
  end

  local args = {}
  local arg_ctx = {}
  for k, v in pairs(ctx) do
    arg_ctx[k] = v
  end
  arg_ctx.force_expr = true
  for _, a in ipairs(node.arguments) do
    args[#args + 1] = emit(a, indent, arg_ctx)
  end

  if node.callee.type == ast.TYPE_SUPER_EXPRESSION then
    local super_parent = ctx.super_stack[#ctx.super_stack]
    local call_args = { super_parent, "_ljs_arrow_this" }
    for _, a in ipairs(args) do
      call_args[#call_args + 1] = a
    end
    return cg.call("_ljs_call_this", call_args)
  end

  if
    node.callee.type == ast.TYPE_MEMBER_EXPRESSION
    and node.callee.object.type == ast.TYPE_SUPER_EXPRESSION
  then
    local super_parent = ctx.super_stack[#ctx.super_stack]
    local proto = cg.member_dot(super_parent, "prototype")
    local key_expr = member_key(node.callee, indent, ctx)
    local call_args = { proto, key_expr, "_ljs_arrow_this" }
    for _, a in ipairs(args) do
      call_args[#call_args + 1] = a
    end
    return cg.call("_ljs_super_call", call_args)
  end

  if node.callee.type == ast.TYPE_MEMBER_EXPRESSION then
    local obj_expr = emit(node.callee.object, indent, ctx)
    local key_expr = member_key(node.callee, indent, ctx)
    local call_args = { obj_expr, key_expr }
    for _, a in ipairs(args) do
      call_args[#call_args + 1] = a
    end
    return cg.call("_ljs_call_member", call_args)
  end

  local call_args = { emit(node.callee, indent, ctx) }
  for _, a in ipairs(args) do
    call_args[#call_args + 1] = a
  end
  return cg.call("_ljs_call", call_args)
end

gen.NewExpression = function(node, indent, ctx)
  if has_spread_element(node.arguments) then
    local spread_args = emit_spread_args(node.arguments, indent, ctx)
    return cg.iife({
      cg.local_inline("_s", cg.call("_ljs_spread_build", spread_args)),
      cg.return_inline(
        cg.call("_ljs_new", { emit(node.callee, indent, ctx), cg.call("_ljs_unpack", { "_s" }) })
      ),
    })
  end
  local args = { emit(node.callee, indent, ctx) }
  for _, a in ipairs(node.arguments) do
    args[#args + 1] = emit(a, indent, ctx)
  end
  return cg.call("_ljs_new", args)
end

gen.MemberExpression = function(node, indent, ctx)
  local obj
  if node.object.type == ast.TYPE_SUPER_EXPRESSION then
    local super_parent = ctx.super_stack[#ctx.super_stack]
    obj = cg.member_dot(super_parent, "prototype")
  else
    obj = emit(node.object, indent, ctx)
  end
  obj = cg.call("_ljs_to_object", { obj })
  local is_proto = is_proto_member(node)
  if is_proto then
    return cg.call("_ljs_get_proto", { obj })
  end
  if node.computed then
    return cg.member_index(obj, member_key(node, indent, ctx))
  end
  return cg.member_dot(obj, node.property.name)
end

-- === Objects and arrays ===

gen.ObjectExpression = function(node, indent, ctx)
  local fields = {}
  local obj_ctx = {}
  for k, v in pairs(ctx) do
    obj_ctx[k] = v
  end
  obj_ctx.force_expr = true
  for _, prop in ipairs(node.properties) do
    local key
    if prop.key.type == ast.TYPE_IDENTIFIER then
      if prop.key.name:find("%$") or LUA_RESERVED[prop.key.name] then
        key = cg.bracket_key(cg.string(prop.key.name))
      else
        key = prop.key.name
      end
    else
      key = cg.bracket_key(cg.string(prop.key.value))
    end
    fields[#fields + 1] = { key = key, value = emit(prop.value, indent, obj_ctx) }
  end
  return cg.call("_ljs_object", { cg.object(fields) })
end

gen.ArrayExpression = function(node, indent, ctx)
  local count = node.count or #node.elements
  local has_spread = false
  for i = 1, count do
    local e = node.elements[i]
    if e ~= nil and e.type == ast.TYPE_SPREAD_ELEMENT then
      has_spread = true
      break
    end
  end
  if not has_spread then
    local args = {}
    local elem_ctx = {}
    for k, v in pairs(ctx) do
      elem_ctx[k] = v
    end
    elem_ctx.force_expr = true
    for i = 1, count do
      local e = node.elements[i]
      if e ~= nil then
        args[#args + 1] = emit(e, indent, elem_ctx)
      else
        args[#args + 1] = "nil"
      end
    end
    return cg.call("_ljs_arr_lit", args)
  end
  local spread_args = {}
  for i = 1, count do
    local e = node.elements[i]
    if e == nil then
      spread_args[#spread_args + 1] = "nil"
      spread_args[#spread_args + 1] = "false"
    elseif e.type == ast.TYPE_SPREAD_ELEMENT then
      spread_args[#spread_args + 1] = emit(e.argument, indent, ctx)
      spread_args[#spread_args + 1] = "true"
    else
      spread_args[#spread_args + 1] = emit(e, indent, ctx)
      spread_args[#spread_args + 1] = "false"
    end
  end
  return cg.iife({
    cg.local_inline("_s", cg.call("_ljs_spread_build", spread_args)),
    cg.return_inline(cg.call("_ljs_arr_lit", { cg.call("_ljs_unpack", { "_s" }) })),
  })
end

-- === Statement-context emission ===
-- gen_stmt handlers produce cheaper code than the expression-context gen handlers.
-- Used when an expression appears as the sole child of an ExpressionStatement,
-- avoiding IIFE wrapping where a direct statement will do.

-- Statement-context ++/--: direct assignment, no IIFE needed.
gen_stmt.UpdateExpression = function(node, indent, ctx)
  if node.argument.type == ast.TYPE_IDENTIFIER then
    if not check_assign(ctx, node.argument.name) then
      return ""
    end
  end
  local arg = emit(node.argument, indent, ctx)
  if node.operator == "++" then
    return cg.expr_stmt(
      cg.binop("=", arg, cg.binop("+", cg.call("_ljs_to_number", { arg }), "1")),
      indent
    )
  end
  return cg.expr_stmt(cg.binop("=", arg, cg.call("_ljs_sub", { arg, "1" })), indent)
end

gen_stmt.ConditionalExpression = function(node, indent, ctx)
  return cg.expr_stmt(emit(node, indent, ctx), indent)
end

-- Statement-context delete: just rawset, no need for the `and true` wrapper.
gen_stmt.DeleteExpression = function(node, indent, ctx)
  local obj, key = delete_key_and_obj(node.argument, indent, ctx)
  if obj then
    return cg.expr_stmt(cg.call("_ljs_delete", { obj, key }), indent)
  end
  return ""
end

-- typeof as a statement has no side effects; emit nothing.
gen_stmt.TypeofExpression = function(node, indent, ctx)
  return ""
end

gen_stmt.VoidExpression = function(node, indent, ctx)
  local expr = emit(node.argument, indent, ctx)
  if expr_produces_valid_stmt(node.argument) then
    return cg.expr_stmt(expr, indent)
  end
  return cg.discard_stmt(expr, indent)
end

gen_stmt.BinaryExpression = function(node, indent, ctx)
  local op = node.operator
  if
    op == "="
    and (node.left.type == ast.TYPE_ARRAY_PATTERN or node.left.type == ast.TYPE_OBJECT_PATTERN)
  then
    local right
    if
      node.right.type == ast.TYPE_BINARY_EXPRESSION
      and (COMPOUND_OPS[node.right.operator] or node.right.operator == "%=")
    then
      right = emit_compound_expr(node.right, indent, ctx)
    else
      right = emit(node.right, indent, ctx)
    end
    local tmp = fresh_tmp()
    local out = {}
    out[#out + 1] = cg.local_decl(tmp, right, indent)
    emit_assign_binding(node.left, tmp, indent, ctx, out)
    return table.concat(out)
  end
  local expr = emit(node, indent, ctx)
  if expr_produces_valid_stmt(node) then
    return cg.expr_stmt(expr, indent)
  end
  return cg.discard_stmt(expr, indent)
end

gen_stmt.SequenceExpression = function(node, indent, ctx)
  local parts = {}
  for i = 1, #node.expressions do
    local expr = node.expressions[i]
    local stmt_fn = gen_stmt[expr.type]
    if stmt_fn then
      parts[#parts + 1] = stmt_fn(expr, indent, ctx)
    elseif expr_produces_valid_stmt(expr) then
      parts[#parts + 1] = cg.expr_stmt(emit(expr, indent, ctx), indent)
    else
      parts[#parts + 1] = cg.discard_stmt(emit(expr, indent, ctx), indent)
    end
  end
  return table.concat(parts)
end

-- === Top-level preamble and emit ===

-- Emission order: _ljs_to_number before _ljs_to_int32 (which depends on it),
-- _ljs_to_number/_ljs_to_boolean before arithmetic and coercion helpers,
-- _ljs_fn before _ljs_ctor (which depends on it), _ljs_to_object before
-- _ljs_call_member (which calls it), _ljs_tostring, rest alphabetical.
-- All 45 helpers are always emitted unconditionally.
local HELPER_ORDER = {
  "_ljs_is_undef",
  "_ljs_is_nilish",
  "_ljs_type_error",
  "_ljs_range_error",
  "_ljs_require_object_coercible",
  "_ljs_to_primitive",
  "_ljs_to_number",
  "_ljs_to_int32",
  "_ljs_to_float",
  "_ljs_neg",
  "_ljs_to_boolean",
  "_ljs_fn",
  "_ljs_to_object",
  "_ljs_iter_string",
  "_ljs_tostring",
  "_ljs_add",
  "_ljs_sub",
  "_ljs_mul",
  "_ljs_div",
  "_ljs_pow",
  "_ljs_bnot",
  "_ljs_band",
  "_ljs_bor",
  "_ljs_bxor",
  "_ljs_shl",
  "_ljs_shr",
  "_ljs_usr",
  "_ljs_mod",
  "_ljs_typeof",
  "_ljs_is_function",
  "_ljs_is_constructor",
  "_ljs_value_repr",
  "_ljs_call",
  "_ljs_call_member",
  "_ljs_get_proto",
  "_ljs_set_proto",
  "_ljs_object",
  "_ljs_object_create",
  "_ljs_ctor",
  "_ljs_new",
  "_ljs_arr_lit",
  "_ljs_arguments",
  "_ljs_call_this",
  "_ljs_instanceof",
  "_ljs_for_in_keys",
  "_ljs_str_to_num",
  "_ljs_super_call",
  "_ljs_spread_build",
  "_ljs_unpack",
  "_ljs_rest",
  "_ljs_eq",
  "_ljs_strict_eq",
  "_ljs_lt",
  "_ljs_gt",
  "_ljs_le",
  "_ljs_ge",
  "_ljs_has_property",
  "_ljs_index",
}

local _preamble_cache = nil

--- Build the runtime preamble (helpers + stdlib). Result is cached after first call.
-- Structure: proto declarations → _ljs_arrow_this → _ljs_undefined → _ljs_null → setmetatable → _ljs_is_undef → _ljs_is_nilish → _ljs_to_primitive → _ljs_to_number → _ljs_to_int32 → remaining helpers → runtime stdlib files.
-- Idempotent; safe to call for multi-file output (emit preamble once, then per-file emit).
-- @return (string) Complete Lua preamble source
function M.preamble()
  if _preamble_cache then
    return _preamble_cache
  end
  local helper_parts = {}
  for _, name in ipairs(HELPER_ORDER) do
    helper_parts[#helper_parts + 1] = HELPERS[name]
  end
  local helpers_str = table.concat(helper_parts, "\n\n")
  _preamble_cache = read_runtime("proto")
    .. "local _ljs_arrow_this = nil\n"
    .. "local _ljs_undefined = {}\n"
    .. "local _ljs_null = {}\n"
    .. "local TypeError, RangeError\n"
    .. "setmetatable(_ljs_object_prototype, { __index = function(t, k) return _ljs_undefined end })\n\n"
    .. read_runtime("number_tostring")
    .. helpers_str
    .. "\n\n"
    .. read_runtime("object")
    .. read_runtime("function")
    .. read_runtime("number")
    .. read_runtime("string")
    .. read_runtime("boolean")
    .. read_runtime("array")
    .. read_runtime("error")
    .. read_runtime("object_tostring")
    .. read_runtime("console")
    .. read_runtime("json_lib")
    .. read_runtime("json")
    .. read_runtime("math")
    .. read_runtime("globals")
  return _preamble_cache
end

--- Emit Lua source for an AST (user code only, no preamble).
-- @param ast (table) AST from parser.parse()
-- @param opts (table|nil) Options table; opts.mode = "script" (default) or "eval"
-- @return (string) Lua source code (user code only)
function M.emit(ast, opts)
  destructure_counter = 0
  label_counter = 0
  opts = opts or {}
  local ctx = {
    eval_mode = (opts.mode == "eval"),
    super_stack = {},
    scopes = {},
    _label_targets = {},
  }
  return emit(ast, 0, ctx)
end

-- ============================================================================
-- Section 5: Public API
-- ============================================================================

--- Transpile a parsed JS AST into Lua source code.
-- @param ast (table) AST from parser.parse()
-- @param opts (table|nil) Options table; opts.mode = "script" (default) or "eval"
-- @return (string) Lua source code
function M.transpile(ast, opts)
  return M.preamble() .. M.emit(ast, opts)
end

--- Parse JS source and transpile to Lua in one step.
-- @param source (string) JavaScript source code
-- @param opts (table|nil) Options table; opts.mode = "script" (default) or "eval"
-- @return (string|nil) Lua source code, or nil on error
-- @return (table|nil) ParseError {message, line, col}, or nil on success
function M.transpile_source(source, opts)
  local parser = require("ljs.parser")
  local ast, err = parser.parse(source)
  if not ast then
    return nil, err
  end
  return M.transpile(ast, opts)
end

M.HELPERS = HELPERS

-- ============================================================================
-- Section 6: Module return
-- ============================================================================

return M
