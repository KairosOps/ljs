-- Global value properties (ECMA-262 §19.1): NaN, Infinity.
-- Global function properties (ECMA-262 §19.2): isNaN, isFinite, parseInt, parseFloat.
-- isNaN/isFinite coerce via _ljs_to_number (preamble helper, ECMA-262 §7.1.4).

local NaN = (0 / 0)
local Infinity = math.huge
local globalThis = _ljs_global

-- isNaN(x): ToNumber then check NaN via self-inequality (ECMA-262 §19.2.3).
eval = _ljs_fn(function(_ljs_this, x, _ljs_scope_snap, _ljs_caller_strict)
  if x == nil then
    return _ljs_undefined
  end
  if type(x) ~= "string" then
    return x
  end
  local parser = require("ljs.parser")
  local transpile_mod = require("ljs.transpile")
  local ast, err = parser.parse(x, { strict = _ljs_caller_strict })
  if not ast then
    local msg = tostring(err)
    local e = setmetatable({ message = msg }, { __index = SyntaxError.prototype })
    e.stack = _ljs_capture_stack("SyntaxError", msg)
    error(e, 0)
  end
  local emit_opts = { mode = "eval", runtime_ref_check = true }
  -- Direct eval inside a method/constructor inherits the caller's super
  -- binding (spec §19.2.1.1 step 10). The outer transpile stores the
  -- [[HomeObject]] expr under _ljs_super_home in the scope snapshot; thread
  -- its name through so the inner transpile can resolve super.x against it.
  -- rawget: the snapshot proxies to _ljs_dynamic_env via metatable; we only
  -- want explicitly-set values.
  if _ljs_scope_snap and rawget(_ljs_scope_snap, "_ljs_super_home") ~= nil then
    emit_opts.eval_super_home = "_ljs_super_home"
  end
  local emit_ok, lua_code_or_err = pcall(transpile_mod.emit, ast, emit_opts)
  if not emit_ok then
    local msg = tostring(lua_code_or_err)
    local e = setmetatable({ message = msg }, { __index = SyntaxError.prototype })
    e.stack = _ljs_capture_stack("SyntaxError", msg)
    error(e, 0)
  end
  local lua_code = lua_code_or_err
  if not _ljs_dynamic_env then
    _ljs_dynamic_env = _ljs_populate_dynamic_env()
  end
  local env
  if _ljs_scope_snap then
    env = setmetatable(_ljs_scope_snap, { __index = _ljs_dynamic_env })
  else
    env = _ljs_dynamic_env
  end
  local fn, load_err = load(lua_code, "eval", "t", env)
  if not fn then
    local msg = tostring(load_err)
    local e = setmetatable({ message = msg }, { __index = SyntaxError.prototype })
    e.stack = _ljs_capture_stack("SyntaxError", msg)
    error(e, 0)
  end
  return fn()
end)

local isNaN = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  return x ~= x
end)

-- isFinite(x): ToNumber then reject NaN and ±Infinity (ECMA-262 §19.2.2).
local isFinite = _ljs_fn(function(_ljs_this, x)
  local n = _ljs_to_number(x)
  if n ~= n then
    return false
  end
  if n == math.huge or n == -math.huge then
    return false
  end
  return true
end)

-- parseInt(string, radix): ECMA-262 §19.2.5.
local parseInt = _ljs_fn(function(_ljs_this, string, radix)
  local s = _ljs_tostring(string)
  s = s:match("^%s*(.-)$")
  if s == "" then
    return 0 / 0
  end
  local sign = 1
  if s:sub(1, 1) == "-" then
    sign = -1
    s = s:sub(2)
  elseif s:sub(1, 1) == "+" then
    s = s:sub(2)
  end
  if s == "" then
    return 0 / 0
  end

  local r = 0
  if radix ~= nil then
    r = _ljs_to_int32(radix)
    if r ~= r then
      r = 0
    end
  end

  local strip_prefix = true
  if r ~= 0 then
    if r < 2 or r > 36 then
      return 0 / 0
    end
    if r ~= 16 then
      strip_prefix = false
    end
  else
    r = 10
  end

  if strip_prefix and #s >= 2 and (s:sub(1, 2) == "0x" or s:sub(1, 2) == "0X") then
    s = s:sub(3)
    r = 16
  end

  if s == "" then
    return 0 / 0
  end

  local function digit_value(c)
    if c >= "0" and c <= "9" then
      return c:byte() - 48
    end
    if c >= "a" and c <= "z" then
      return c:byte() - 87
    end
    if c >= "A" and c <= "Z" then
      return c:byte() - 55
    end
    return -1
  end

  local result = 0
  local found = false
  for i = 1, #s do
    local d = digit_value(s:sub(i, i))
    if d < 0 or d >= r then
      break
    end
    result = result * r + d
    found = true
  end

  if not found then
    return 0 / 0
  end
  return sign * result
end)

Number.parseInt = parseInt

-- parseFloat(string): ECMA-262 §19.2.4.
local parseFloat = _ljs_fn(function(_ljs_this, string)
  local s = _ljs_tostring(string)
  s = s:match("^%s*(.-)$")
  if s == "" then
    return 0 / 0
  end

  local sign = ""
  if s:sub(1, 1) == "+" or s:sub(1, 1) == "-" then
    sign = s:sub(1, 1)
    s = s:sub(2)
  end

  if s:sub(1, 1) == "I" and s:sub(1, #"Infinity") == "Infinity" then
    if sign == "-" then
      return -math.huge
    end
    return math.huge
  end

  local matched = s:match("^%d+%.%d*[eE][+-]?%d+")
    or s:match("^%d+%.%d*")
    or s:match("^%d+[eE][+-]?%d+")
    or s:match("^%d+")
    or s:match("^%.%d+[eE][+-]?%d+")
    or s:match("^%.%d+")
    or s:match("^[eE][+-]?%d+")

  if not matched then
    return 0 / 0
  end
  local n = tonumber(sign .. matched)
  if n == nil then
    return 0 / 0
  end
  return n
end)

Number.parseFloat = parseFloat

local function _is_unescaped(b)
  return (b >= 48 and b <= 57)
    or (b >= 65 and b <= 90)
    or (b >= 97 and b <= 122)
    or b == 95
    or b == 64
    or b == 42
    or b == 43
    or b == 45
    or b == 46
    or b == 47
end

local escape = _ljs_fn(function(_ljs_this, string)
  string = _ljs_tostring(string)
  local result = {}
  local i = 1
  while i <= #string do
    local b = string:byte(i)
    local w = 1
    if b >= 240 then
      w = 4
    elseif b >= 224 then
      w = 3
    elseif b >= 192 then
      w = 2
    end
    local cp
    if w == 1 then
      cp = b
    elseif w == 2 then
      cp = (b % 32) * 64 + (string:byte(i + 1) % 64)
    elseif w == 3 then
      cp = (b % 16) * 4096 + (string:byte(i + 1) % 64) * 64 + (string:byte(i + 2) % 64)
    else
      cp = (b % 8) * 262144
        + (string:byte(i + 1) % 64) * 4096
        + (string:byte(i + 2) % 64) * 64
        + (string:byte(i + 3) % 64)
    end
    if cp < 128 and _is_unescaped(cp) then
      result[#result + 1] = string.char(cp)
    elseif cp < 256 then
      result[#result + 1] = "%" .. string.format("%02X", cp)
    else
      result[#result + 1] = "%u" .. string.format("%04X", cp)
    end
    i = i + w
  end
  return table.concat(result)
end)

local unescape = _ljs_fn(function(_ljs_this, string)
  string = _ljs_tostring(string)
  local result = {}
  local k = 1
  while k <= #string do
    local b = string:byte(k)
    if b == 37 and k < #string then
      local hex_digits
      local advance = 0
      if string:byte(k + 1) == 117 and k + 5 <= #string then
        hex_digits = string:sub(k + 2, k + 5)
        advance = 5
      elseif k + 2 <= #string then
        hex_digits = string:sub(k + 1, k + 2)
        advance = 2
      end
      if hex_digits and hex_digits:match("^[0-9A-Fa-f]+$") then
        local n = tonumber(hex_digits, 16)
        if n < 128 then
          result[#result + 1] = string.char(n)
        elseif n < 2048 then
          result[#result + 1] = string.char(
            192 + math.floor(n / 64),
            128 + n % 64
          )
        elseif n < 65536 then
          result[#result + 1] = string.char(
            224 + math.floor(n / 4096),
            128 + math.floor(n / 64) % 64,
            128 + n % 64
          )
        else
          result[#result + 1] = string.char(
            240 + math.floor(n / 262144),
            128 + math.floor(n / 4096) % 64,
            128 + math.floor(n / 64) % 64,
            128 + n % 64
          )
        end
        k = k + advance + 1
      else
        result[#result + 1] = string.char(b)
        k = k + 1
      end
    else
      result[#result + 1] = string.char(b)
      k = k + 1
    end
  end
  return table.concat(result)
end)

_ljs_populate_dynamic_env = function()
  return setmetatable({
    _ljs_undefined = _ljs_undefined,
    _ljs_null = _ljs_null,
    _ljs_arrow_this = _ljs_arrow_this,
    _ljs_object_prototype = _ljs_object_prototype,
    _ljs_function_prototype = _ljs_function_prototype,
    _ljs_is_undef = _ljs_is_undef,
    _ljs_ref = _ljs_ref,
    _ljs_strict_write = _ljs_strict_write,
    _ljs_is_nilish = _ljs_is_nilish,
    _ljs_type_error = _ljs_type_error,
    _ljs_range_error = _ljs_range_error,
    _ljs_ref_error = _ljs_ref_error,
    _ljs_require_object_coercible = _ljs_require_object_coercible,
    _ljs_to_primitive = _ljs_to_primitive,
    _ljs_to_number = _ljs_to_number,
    _ljs_to_int32 = _ljs_to_int32,
    _ljs_to_float = _ljs_to_float,
    _ljs_neg = _ljs_neg,
    _ljs_to_boolean = _ljs_to_boolean,
    _ljs_fn = _ljs_fn,
    _ljs_arrow_fn = _ljs_arrow_fn,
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
    _ljs_global = _ljs_global,
    _ljs_bind_this = _ljs_bind_this,
    _ljs_get_proto = _ljs_get_proto,
    _ljs_set_proto = _ljs_set_proto,
    _ljs_object = _ljs_object,
    _ljs_object_ordered = _ljs_object_ordered,
    _ljs_object_create = _ljs_object_create,
    _ljs_ctor = _ljs_ctor,
    _ljs_new = _ljs_new,
    _ljs_arr_lit = _ljs_arr_lit,
    _ljs_arguments = _ljs_arguments,
    _ljs_arguments_strict = _ljs_arguments_strict,
    _ljs_call_this = _ljs_call_this,
    _ljs_instanceof = _ljs_instanceof,
    _ljs_for_in_keys = _ljs_for_in_keys,
    _ljs_str_to_num = _ljs_str_to_num,
    _ljs_super_call = _ljs_super_call,
    _ljs_spread_build = _ljs_spread_build,
    _ljs_unpack = _ljs_unpack,
    _ljs_rest = _ljs_rest,
    _ljs_object_spread = _ljs_object_spread,
    _ljs_eq = _ljs_eq,
    _ljs_strict_eq = _ljs_strict_eq,
    _ljs_lt = _ljs_lt,
    _ljs_gt = _ljs_gt,
    _ljs_le = _ljs_le,
    _ljs_ge = _ljs_ge,
    _ljs_has_property = _ljs_has_property,
    _ljs_index = _ljs_index,
    _ljs_put_strict = _ljs_put_strict,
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
    Symbol = Symbol,
    Error = Error,
    Date = Date,
    RegExp = RegExp,
    eval = eval,
    parseFloat = parseFloat,
    parseInt = parseInt,
    isNaN = isNaN,
    isFinite = isFinite,
    escape = escape,
    unescape = unescape,
    NaN = NaN,
    Infinity = Infinity,
    undefined = _ljs_undefined,
    globalThis = _ljs_global,
    null = _ljs_null,
  }, { __index = _G })
end
