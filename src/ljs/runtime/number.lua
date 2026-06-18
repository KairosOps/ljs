local function _ljs_trunc(n)
  if n ~= n then
    return 0
  end
  if n == math.huge or n == -math.huge then
    return n
  end
  return n >= 0 and math.floor(n) or -math.floor(-n)
end

local function _ljs_this_number_value(_ljs_this)
  if type(_ljs_this) == "number" then
    return _ljs_this
  end
  if type(_ljs_this) == "table" then
    local val = rawget(_ljs_this, "_ljs_number_data")
    if val ~= nil then
      return val
    end
  end
  _ljs_type_error("this is not a Number")
end

local function _ljs_to_integer_or_infinity(x)
  if x == nil then
    return 0
  end
  local n = _ljs_to_number(x)
  if n ~= n then
    return 0
  end
  if n == 0 then
    return 0
  end
  if n == math.huge or n == -math.huge then
    return n
  end
  return _ljs_trunc(n)
end

local function _ljs_parse_exp(s)
  local m_str, e_sign, e_str = s:match("^([%d%.]+)e([+-])(%d+)$")
  if not m_str then
    return nil, nil
  end
  local exp = tonumber(e_str)
  if e_sign == "-" then
    exp = -exp
  end
  local int_part, frac_part = m_str:match("^(%d+)%.?(%d*)$")
  if not int_part then
    return nil, nil
  end
  local digits = int_part .. frac_part
  return digits, exp
end

local function _ljs_format_exp_str(abs_x, f)
  if abs_x == 0 then
    if f == 0 then
      return "0", 0
    end
    return "0" .. string.rep("0", f), 0
  end
  local fmt = "%." .. math.min(f, 99) .. "e"
  local raw = string.format(fmt, abs_x)
  local digits, exp = _ljs_parse_exp(raw)
  if not digits then
    return "0", 0
  end
  if f > 99 then
    digits = digits .. string.rep("0", f - 99)
  end
  return digits, exp
end

local function _ljs_int_to_base(n, radix)
  local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
  if n == 0 then
    return "0"
  end
  local result = ""
  while n > 0 do
    local rem = n % radix
    result = digits:sub(rem + 1, rem + 1) .. result
    n = math.floor(n / radix)
  end
  return result
end

local function _ljs_number_to_string_radix(x, radix)
  local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
  if x == 0 or (1 / x) == -math.huge then
    return "0"
  end
  local sign = ""
  if x < 0 then
    sign = "-"
    x = -x
  end
  if x == math.floor(x) then
    if radix == 10 then
      return sign .. tostring(x)
    end
    return sign .. _ljs_int_to_base(x, radix)
  end
  local int_part = math.floor(x)
  local frac_part = x - int_part
  local int_str = _ljs_int_to_base(int_part, radix)
  local frac_digits = {}
  local function check_horner(ds)
    local fv = 0
    for i = #ds, 1, -1 do
      fv = (fv + ds[i]) / radix
    end
    return int_part + fv == x
  end
  local function check_kahan(ds)
    local s, c, w = 0, 0, 1.0 / radix
    for i = 1, #ds do
      local y = ds[i] * w - c
      local t = s + y
      c = (t - s) - y
      s = t
      w = w / radix
    end
    return int_part + s == x
  end
  local function round_up(ds)
    local r = {}
    for i = 1, #ds do
      r[i] = ds[i]
    end
    local carry = true
    for i = #r, 1, -1 do
      if carry then
        r[i] = r[i] + 1
        if r[i] >= radix then
          r[i] = 0
        else
          carry = false
        end
      end
    end
    if carry then
      return nil, true
    end
    return r, false
  end
  local frac_recon = 0
  local weight = 1.0 / radix
  local max_sig = math.ceil(53 * math.log(2) / math.log(radix))
  local sig_count = 0
  for _ = 1, 1100 do
    if frac_part == 0 then
      break
    end
    frac_part = frac_part * radix
    local d = math.floor(frac_part)
    frac_digits[#frac_digits + 1] = d
    frac_part = frac_part - d
    if d ~= 0 or sig_count > 0 then
      sig_count = sig_count + 1
    end
    frac_recon = frac_recon + d * weight
    weight = weight / radix
    local horn_trunc = check_horner(frac_digits)
    local rounded, carry = round_up(frac_digits)
    local horn_round = not carry and rounded and check_horner(rounded)
    if horn_trunc and horn_round then
      local next_val = frac_part * radix
      local half = radix * 0.5
      if next_val > half or (next_val == half and d % 2 ~= 0) then
        frac_digits = rounded
      end
      break
    elseif horn_trunc then
      break
    elseif horn_round then
      frac_digits = rounded
      break
    elseif check_kahan(frac_digits) then
      break
    elseif int_part + frac_recon == x then
      break
    elseif sig_count >= max_sig then
      if frac_part ~= 0 then
        local nv = frac_part * radix
        local nd = math.floor(nv)
        local half = radix * 0.5
        if nd > half or (nv == half and d % 2 ~= 0) then
          local r2, c2 = round_up(frac_digits)
          if not c2 then
            frac_digits = r2
          end
        end
      end
      break
    end
  end
  local frac_str = ""
  for i = 1, #frac_digits do
    frac_str = frac_str .. digits:sub(frac_digits[i] + 1, frac_digits[i] + 1)
  end
  frac_str = frac_str:gsub("0+$", "")
  if frac_str == "" then
    return sign .. int_str
  end
  return sign .. int_str .. "." .. frac_str
end

_ljs_number_prototype.toString = _ljs_fn(function(_ljs_this, radix)
  local x = _ljs_this_number_value(_ljs_this)
  if radix == nil or radix == _ljs_undefined then
    return _ljs_tostring(x)
  end
  local radix_mv = _ljs_to_integer_or_infinity(radix)
  if radix_mv < 2 or radix_mv > 36 then
    _ljs_range_error("toString() radix argument must be between 2 and 36")
  end
  if x ~= x then
    return "NaN"
  end
  if x == math.huge then
    return "Infinity"
  end
  if x == -math.huge then
    return "-Infinity"
  end
  if radix_mv == 10 then
    return _ljs_tostring(x)
  end
  return _ljs_number_to_string_radix(x, radix_mv)
end)
_ljs_number_prototype.valueOf = _ljs_fn(function(_ljs_this)
  return _ljs_this_number_value(_ljs_this)
end)
_ljs_number_prototype.toLocaleString = _ljs_fn(function(_ljs_this)
  return _ljs_tostring(_ljs_this_number_value(_ljs_this))
end)

_ljs_number_prototype.toFixed = _ljs_fn(function(_ljs_this, fractionDigits)
  local x = _ljs_this_number_value(_ljs_this)
  local f
  if fractionDigits == nil or fractionDigits == _ljs_undefined then
    f = 0
  else
    f = _ljs_to_integer_or_infinity(fractionDigits)
  end
  if f == math.huge or f == -math.huge or f ~= f then
    _ljs_range_error("toFixed() digits argument must be between 0 and 100")
  end
  if f < 0 or f > 100 then
    _ljs_range_error("toFixed() digits argument must be between 0 and 100")
  end
  if x ~= x then
    return "NaN"
  end
  if x == math.huge then
    return "Infinity"
  end
  if x == -math.huge then
    return "-Infinity"
  end
  local sign = ""
  if x < 0 then
    sign = "-"
    x = -x
  end
  if x >= 1e21 then
    return sign .. _ljs_tostring(x)
  end
  local digit_string
  -- For exact integer x, construct digit_string via string ops to avoid
  -- IEEE 754 overflow in x * 10^f when f is large. The spec requires the
  -- closest intValue such that intValue / 10^f approximates x; for integer x
  -- this is simply x * 10^f, which we build as a decimal string directly.
  if math.floor(x) == x then
    local x_str
    if x == 0 then
      x_str = "0"
    else
      x_str = string.format("%.0f", x)
    end
    digit_string = x_str .. string.rep("0", f)
  else
    local scale = 10 ^ f
    local shifted = x * scale
    local floor_val = math.floor(shifted)
    local diff = shifted - floor_val
    local int_value
    if diff > 0.5 or (diff == 0.5) then
      int_value = floor_val + 1
    else
      int_value = floor_val
    end
    if int_value == 0 then
      digit_string = "0"
    else
      digit_string = string.format("%.0f", int_value)
    end
  end
  if f == 0 then
    return sign .. digit_string
  end
  local digit_count = #digit_string
  if digit_count <= f then
    digit_string = string.rep("0", f + 1 - digit_count) .. digit_string
    digit_count = f + 1
  end
  local integer_part = digit_string:sub(1, digit_count - f)
  local fractional_part = digit_string:sub(digit_count - f + 1)
  return sign .. integer_part .. "." .. fractional_part
end, "toFixed", 1)

_ljs_number_prototype.toExponential = _ljs_fn(function(_ljs_this, fractionDigits)
  local x = _ljs_this_number_value(_ljs_this)
  local auto = fractionDigits == nil or fractionDigits == _ljs_undefined
  local f
  if auto then
    f = -1
  else
    f = _ljs_to_integer_or_infinity(fractionDigits)
  end
  if x ~= x then
    return "NaN"
  end
  if x == math.huge then
    return "Infinity"
  end
  if x == -math.huge then
    return "-Infinity"
  end
  if not auto and (f < 0 or f > 100) then
    _ljs_range_error("toExponential() argument must be between 0 and 100")
  end
  local sign = ""
  local abs_x = x
  if abs_x < 0 or (1 / abs_x) == -math.huge then
    sign = "-"
    abs_x = -abs_x
  end
  if auto then
    if abs_x == 0 then
      return "0e+0"
    end
    local raw = string.format("%.17e", abs_x)
    local all_digits, exp = _ljs_parse_exp(raw)
    local nd
    for i = 1, 17 do
      local last = tonumber(all_digits:sub(i, i))
      local next_d = tonumber(all_digits:sub(i + 1, i + 1)) or 0
      local d = all_digits:sub(1, i)
      local e = exp
      if next_d >= 5 then
        local carry = true
        local t = {}
        for j = i, 1, -1 do
          local c = tonumber(d:sub(j, j))
          if carry then
            c = c + 1
            if c >= 10 then
              c = 0
            else
              carry = false
            end
          end
          t[j] = tostring(c)
        end
        d = table.concat(t)
        if carry then
          d = "1" .. d:sub(2)
          e = e + 1
        end
      end
      local s = d:sub(1, 1) .. "." .. d:sub(2) .. "e" .. e
      if tonumber(s) == abs_x then
        all_digits = d
        exp = e
        break
      end
    end
    local digits = all_digits
    digits = digits:gsub("0+$", "")
    if #digits == 0 then
      digits = "0"
    end
    local mantissa_str = digits:sub(1, 1)
    local frac = digits:sub(2)
    if #frac > 0 then
      mantissa_str = mantissa_str .. "." .. frac
    end
    local exp_sign = exp >= 0 and "+" or "-"
    local exp_abs = math.abs(exp)
    return sign .. mantissa_str .. "e" .. exp_sign .. tostring(exp_abs)
  end
  if abs_x == 0 then
    if f == 0 then
      return "0e+0"
    end
    return "0." .. string.rep("0", f) .. "e+0"
  end
  local digits, exp = _ljs_format_exp_str(abs_x, f)
  local exp_sign = exp >= 0 and "+" or "-"
  local exp_abs = math.abs(exp)
  if f == 0 then
    return sign .. digits:sub(1, 1) .. "e" .. exp_sign .. tostring(exp_abs)
  end
  return sign .. digits:sub(1, 1) .. "." .. digits:sub(2) .. "e" .. exp_sign .. tostring(exp_abs)
end)

_ljs_number_prototype.toPrecision = _ljs_fn(function(_ljs_this, precision)
  local x = _ljs_this_number_value(_ljs_this)
  if precision == nil or precision == _ljs_undefined then
    return _ljs_tostring(x)
  end
  local p = _ljs_to_integer_or_infinity(precision)
  if x ~= x then
    return "NaN"
  end
  if x == math.huge then
    return "Infinity"
  end
  if x == -math.huge then
    return "-Infinity"
  end
  if p < 1 or p > 100 then
    _ljs_range_error("toPrecision() argument must be between 1 and 100")
  end
  local sign = ""
  local abs_x = x
  if abs_x < 0 or (1 / abs_x) == -math.huge then
    sign = "-"
    abs_x = -abs_x
  end
  if abs_x == 0 then
    if p == 1 then
      return "0"
    end
    return "0." .. string.rep("0", p - 1)
  end
  local digits, exp = _ljs_format_exp_str(abs_x, p - 1)
  if exp < -6 or exp >= p then
    local int_part = digits:sub(1, 1)
    local frac = digits:sub(2)
    local exp_sign = exp >= 0 and "+" or "-"
    local exp_abs = math.abs(exp)
    if p == 1 then
      return sign .. int_part .. "e" .. exp_sign .. tostring(exp_abs)
    end
    return sign .. int_part .. "." .. frac .. "e" .. exp_sign .. tostring(exp_abs)
  end
  if exp == p - 1 then
    return sign .. digits
  end
  if exp >= 0 then
    local int_part = digits:sub(1, exp + 1)
    local frac_part = digits:sub(exp + 2)
    return sign .. int_part .. "." .. frac_part
  end
  local zeros = string.rep("0", -(exp + 1))
  return sign .. "0." .. zeros .. digits
end)

setmetatable(_ljs_number_prototype, { __index = _ljs_object_prototype })
_ljs_number_prototype._ljs_number_data = 0

local _ljs_number_ctor = function(_ljs_this, ...)
  local value
  if select("#", ...) == 0 then
    value = 0
  else
    value = _ljs_to_number(...)
  end
  if _ljs_this == nil then
    return value
  end
  _ljs_this._ljs_number_data = value
  return _ljs_this
end
local Number = _ljs_fn(_ljs_number_ctor, "Number", 1)
Number.prototype = _ljs_number_prototype
_ljs_number_prototype.constructor = Number

Number.isNaN = _ljs_fn(function(_ljs_this, number)
  if type(number) ~= "number" then
    return false
  end
  return number ~= number
end)

Number.isFinite = _ljs_fn(function(_ljs_this, number)
  if type(number) ~= "number" then
    return false
  end
  if number ~= number then
    return false
  end
  if number == math.huge or number == -math.huge then
    return false
  end
  return true
end)

Number.isInteger = _ljs_fn(function(_ljs_this, number)
  if type(number) ~= "number" then
    return false
  end
  if number ~= number then
    return false
  end
  if number == math.huge or number == -math.huge then
    return false
  end
  return math.floor(number) == number
end)

Number.POSITIVE_INFINITY = math.huge
Number.NEGATIVE_INFINITY = -math.huge
Number.MAX_VALUE = 1.7976931348623157e+308
Number.MIN_VALUE = 5e-324
Number.MAX_SAFE_INTEGER = 9007199254740991
Number.MIN_SAFE_INTEGER = -9007199254740991
Number.EPSILON = 2.220446049250313e-016
Number.NaN = (0 / 0)

-- ---------------------------------------------------------------------------
-- Property descriptors for Number static constants.
-- Per ES spec §21.1.2 (each constant's subclause states the attribute triplet
-- verbatim), all Number constants are non-writable, non-enumerable, and
-- non-configurable: { [[Writable]]: false, [[Enumerable]]: false,
-- [[Configurable]]: false }. The raw value stays in the table for direct
-- lookup; the descriptor makes Object.getOwnPropertyDescriptor / Object.keys
-- report correct attributes. (Distinct from method slots, which use
-- {writable:true, enumerable:false, configurable:true} per §18.)
-- ---------------------------------------------------------------------------
for _, _c in ipairs({
  "POSITIVE_INFINITY", "NEGATIVE_INFINITY", "MAX_VALUE", "MIN_VALUE",
  "MAX_SAFE_INTEGER", "MIN_SAFE_INTEGER", "EPSILON", "NaN",
}) do
  _ljs_set_desc(Number, _c, {
    value = rawget(Number, _c),
    writable = false,
    enumerable = false,
    configurable = false,
  })
end
