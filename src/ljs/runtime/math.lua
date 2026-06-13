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
end)

Math.ceil = _ljs_fn(function(_ljs_this, x)
  return math.ceil(_ljs_to_number(x))
end)

Math.floor = _ljs_fn(function(_ljs_this, x)
  return math.floor(_ljs_to_number(x))
end)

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
end)

Math.trunc = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x < 0 then
    return math.ceil(x)
  end
  return math.floor(x)
end)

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
end)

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
end)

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
end)

Math.random = _ljs_fn(function(_ljs_this)
  return math.random()
end)

-- Delegate to _ljs_pow (helpers/arithmetic.lua) so Math.pow matches the
-- `**` operator and ECMA-262 §6.1.6.1.1 Number::exponentiate, which diverges
-- from IEEE 754: pow(±1, ±∞) and pow(1, NaN) must be NaN, not 1.
Math.pow = _ljs_fn(function(_ljs_this, x, y)
  return _ljs_pow(x, y)
end)

Math.sqrt = _ljs_fn(function(_ljs_this, x)
  return math.sqrt(_ljs_to_number(x))
end)

Math.log = _ljs_fn(function(_ljs_this, x)
  return math.log(_ljs_to_number(x))
end)

Math.exp = _ljs_fn(function(_ljs_this, x)
  return math.exp(_ljs_to_number(x))
end)

Math.sin = _ljs_fn(function(_ljs_this, x)
  return math.sin(_ljs_to_number(x))
end)

Math.cos = _ljs_fn(function(_ljs_this, x)
  return math.cos(_ljs_to_number(x))
end)

Math.tan = _ljs_fn(function(_ljs_this, x)
  return math.tan(_ljs_to_number(x))
end)

Math.asin = _ljs_fn(function(_ljs_this, x)
  return math.asin(_ljs_to_number(x))
end)

Math.acos = _ljs_fn(function(_ljs_this, x)
  return math.acos(_ljs_to_number(x))
end)

Math.atan = _ljs_fn(function(_ljs_this, x)
  return math.atan(_ljs_to_number(x))
end)

Math.atan2 = _ljs_fn(function(_ljs_this, y, x)
  return math.atan(_ljs_to_number(y), _ljs_to_number(x))
end)

local LN2 = 0.6931471805599453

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
  return math.log(x) / LN2
end)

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
  return math.log(x) / math.log(10)
end)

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
end)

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
end)

Math.expm1 = _ljs_fn(function(_ljs_this, x)
  x = _ljs_to_number(x)
  if x ~= x or x == 0 or x == math.huge then
    return x
  end
  if x == -math.huge then
    return -1
  end
  return math.exp(x) - 1
end)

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
end)

Math.imul = _ljs_fn(function(_ljs_this, x, y)
  local a = _ljs_to_number(x) % 0x100000000
  local b = _ljs_to_number(y) % 0x100000000
  if a < 0 then
    a = a + 0x100000000
  end
  if b < 0 then
    b = b + 0x100000000
  end
  local product = (a * b) % 0x100000000
  if product >= 0x80000000 then
    return product - 0x100000000
  end
  return product
end)

Math.clz32 = _ljs_fn(function(_ljs_this, x)
  local n = _ljs_to_number(x) % 0x100000000
  if n < 0 then
    n = n + 0x100000000
  end
  n = math.floor(n)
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
end)
