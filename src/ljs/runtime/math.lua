-- Math object: mirrors JS Math API over Lua's math library.
-- All methods wrapped in _ljs_fn (no .prototype — Math is not a constructor).
-- Constants match JS values exactly.
local Math = _ljs_object({})

Math.PI = math.pi
Math.E = 2.718281828459045
Math.LN2 = 0.6931471805599453
Math.LN10 = 2.302585092994046
Math.LOG2E = 1.4426950408889634
Math.LOG10E = 0.4342944819032518
Math.SQRT2 = 1.4142135623730951
Math.SQRT1_2 = 0.7071067811865476

Math.abs = _ljs_fn(function(_ljs_this, x)
  return math.abs(_ljs_to_number(x))
end, "abs", 1)

Math.ceil = _ljs_fn(function(_ljs_this, x)
  return math.ceil(_ljs_to_number(x))
end, "ceil", 1)

Math.floor = _ljs_fn(function(_ljs_this, x)
  return math.floor(_ljs_to_number(x))
end, "floor", 1)

-- round: per ECMA-262 §21.3.2.29. Not simply floor(x+0.5) — must return -0 for -0 and (-0.5, -0].
Math.round = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x ~= x then
    return 0 / 0
  end
  if x == 0 then
    return x
  end
  if x == math.huge or x == -math.huge then
    return x
  end
  if math.floor(x) == x then
    return x
  end
  if x > 0 and x < 0.5 then
    return 0
  end
  if x < 0 and x >= -0.5 then
    return -0.0
  end
  return math.floor(x + 0.5)
end, "round", 1)

Math.trunc = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x < 0 then
    return math.ceil(x)
  end
  return math.floor(x)
end, "trunc", 1)

Math.sign = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x ~= x then
    return 0 / 0
  end
  if x == 0 then
    return x
  end
  if x > 0 then
    return 1
  end
  return -1
end, "sign", 1)

Math.min = _ljs_fn(function(_ljs_this, ...)
  local args = { ... }
  for i = 1, #args do
    args[i] = _ljs_to_number(args[i])
  end
  local n = #args
  if n == 0 then
    return math.huge
  end
  for i = 1, n do
    if args[i] ~= args[i] then
      return 0 / 0
    end
  end
  local lowest = args[1]
  for i = 2, n do
    local v = args[i]
    if v < lowest or (v == 0 and lowest == 0 and (1 / v == -math.huge)) then
      lowest = v
    end
  end
  return lowest
end, "min", 2)

Math.max = _ljs_fn(function(_ljs_this, ...)
  local args = { ... }
  for i = 1, #args do
    args[i] = _ljs_to_number(args[i])
  end
  local n = #args
  if n == 0 then
    return -math.huge
  end
  for i = 1, n do
    if args[i] ~= args[i] then
      return 0 / 0
    end
  end
  local highest = args[1]
  for i = 2, n do
    local v = args[i]
    if v > highest or (v == 0 and highest == 0 and (1 / v ~= -math.huge)) then
      highest = v
    end
  end
  return highest
end, "max", 2)

Math.random = _ljs_fn(function(_ljs_this)
  return math.random()
end, "random", 0)

-- Delegate to _ljs_pow (helpers/arithmetic.lua) so Math.pow matches the
-- `**` operator and ECMA-262 §6.1.6.1.3 Number::exponentiate, which diverges
-- from IEEE 754: pow(±1, ±∞) and pow(1, NaN) must be NaN, not 1.
Math.pow = _ljs_fn(function(_ljs_this, x, y)
  return _ljs_pow(x, y)
end, "pow", 2)

Math.sqrt = _ljs_fn(function(_ljs_this, x)
  return math.sqrt(_ljs_to_number(x))
end, "sqrt", 1)

Math.log = _ljs_fn(function(_ljs_this, x)
  return math.log(_ljs_to_number(x))
end, "log", 1)

Math.exp = _ljs_fn(function(_ljs_this, x)
  return math.exp(_ljs_to_number(x))
end, "exp", 1)

Math.sin = _ljs_fn(function(_ljs_this, x)
  return math.sin(_ljs_to_number(x))
end, "sin", 1)

Math.cos = _ljs_fn(function(_ljs_this, x)
  return math.cos(_ljs_to_number(x))
end, "cos", 1)

Math.tan = _ljs_fn(function(_ljs_this, x)
  return math.tan(_ljs_to_number(x))
end, "tan", 1)

Math.asin = _ljs_fn(function(_ljs_this, x)
  return math.asin(_ljs_to_number(x))
end, "asin", 1)

Math.acos = _ljs_fn(function(_ljs_this, x)
  return math.acos(_ljs_to_number(x))
end, "acos", 1)

Math.atan = _ljs_fn(function(_ljs_this, x)
  return math.atan(_ljs_to_number(x))
end, "atan", 1)

Math.atan2 = _ljs_fn(function(_ljs_this, y, x)
  return math.atan(_ljs_to_number(y), _ljs_to_number(x))
end, "atan2", 2)

Math.log2 = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x ~= x then
    return 0 / 0
  end
  if x == math.huge then
    return math.huge
  end
  if x == 1 then
    return 0
  end
  if x == 0 then
    return -math.huge
  end
  if x < 0 then
    return 0 / 0
  end
  return math.log(x, 2)
end, "log2", 1)

Math.log10 = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x ~= x then
    return 0 / 0
  end
  if x == math.huge then
    return math.huge
  end
  if x == 1 then
    return 0
  end
  if x == 0 then
    return -math.huge
  end
  if x < 0 then
    return 0 / 0
  end
  return math.log(x, 10)
end, "log10", 1)

Math.cbrt = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x ~= x then
    return 0 / 0
  end
  if x == 0 or x == math.huge or x == -math.huge then
    return x
  end
  if x < 0 then
    return -((-x) ^ (1 / 3))
  end
  return x ^ (1 / 3)
end, "cbrt", 1)

Math.hypot = _ljs_fn(function(_ljs_this, ...)
  local args = { ... }
  for i = 1, #args do
    args[i] = _ljs_to_number(args[i])
  end
  for i = 1, #args do
    if args[i] == math.huge or args[i] == -math.huge then
      return math.huge
    end
  end
  local only_zero = true
  for i = 1, #args do
    if args[i] ~= args[i] then
      return 0 / 0
    end
    if args[i] ~= 0 then
      only_zero = false
    end
  end
  if only_zero then
    return 0
  end
  local sum = 0
  for i = 1, #args do
    sum = sum + args[i] ^ 2
  end
  return math.sqrt(sum)
end, "hypot", 2)

Math.expm1 = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x ~= x or x == 0 or x == math.huge then
    return x
  end
  if x == -math.huge then
    return -1
  end
  return math.exp(x) - 1
end, "expm1", 1)

Math.log1p = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x ~= x or x == 0 or x == math.huge then
    return x
  end
  if x == -1 then
    return -math.huge
  end
  if x < -1 then
    return 0 / 0
  end
  return math.log(1 + x)
end, "log1p", 1)

-- Math.imul: ECMA-262 §21.3.2.20. Result is never -0; normalize to +0.
Math.imul = _ljs_fn(function(_ljs_this, x, y)
  local a = _ljs_to_uint32(x)
  local b = _ljs_to_uint32(y)
  local product = (a * b) % 0x100000000
  if product >= 0x80000000 then
    return product - 0x100000000
  end
  if product == 0 then
    return 0
  end
  return product
end, "imul", 2)

Math.clz32 = _ljs_fn(function(_ljs_this, x)
  local n = _ljs_to_uint32(x)
  if n == 0 then
    return 32
  end
  local count = 0
  local mask = 0x80000000
  while mask > 0 do
    if n >= mask then
      break
    end
    count = count + 1
    mask = math.floor(mask / 2)
  end
  return count
end, "clz32", 1)

-- ---------------------------------------------------------------------------
-- Property descriptors for Math method slots.
-- Per ES spec §21.3 + §18 (built-in objects rule: "every other data property
-- described in clauses 19 through 27 ... has the attributes { [[Writable]]: true,
-- [[Enumerable]]: false, [[Configurable]]: true }"), each method is a
-- non-enumerable, writable, configurable data property of Math. The raw value
-- stays in the table for direct lookup; the descriptor makes
-- Object.getOwnPropertyDescriptor / Object.keys report correct attributes.
-- ---------------------------------------------------------------------------
for _, _m in ipairs({
  "abs", "ceil", "floor", "round", "trunc", "sign", "min", "max", "random",
  "pow", "sqrt", "log", "exp", "sin", "cos", "tan", "asin", "acos", "atan",
  "atan2", "log2", "log10", "cbrt", "hypot", "expm1", "log1p", "imul", "clz32",
}) do
  _ljs_set_desc(Math, _m, {
    value = rawget(Math, _m),
    writable = true,
    enumerable = false,
    configurable = true,
  })
end
