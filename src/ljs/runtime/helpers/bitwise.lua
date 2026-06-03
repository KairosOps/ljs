local function _ljs_bnot(x)
  return -_ljs_to_int32(x) - 1
end

local function _ljs_band(a, b)
  a = math.floor(_ljs_to_number(a)) % 0x100000000
  b = math.floor(_ljs_to_number(b)) % 0x100000000
  local r, m = 0, 1
  while a > 0 and b > 0 do
    if a % 2 == 1 and b % 2 == 1 then
      r = r + m
    end
    a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
  end
  return _ljs_to_int32(r)
end

local function _ljs_bor(a, b)
  a = math.floor(_ljs_to_number(a)) % 0x100000000
  b = math.floor(_ljs_to_number(b)) % 0x100000000
  local r, m = 0, 1
  while a > 0 or b > 0 do
    if a % 2 == 1 or b % 2 == 1 then
      r = r + m
    end
    a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
  end
  return _ljs_to_int32(r)
end

local function _ljs_bxor(a, b)
  local an = _ljs_to_number(a)
  if an ~= an then
    an = 0
  else
    an = math.floor(an) % 0x100000000
  end
  a = an
  local bn = _ljs_to_number(b)
  if bn ~= bn then
    bn = 0
  else
    bn = math.floor(bn) % 0x100000000
  end
  b = bn
  local r, m = 0, 1
  while a > 0 or b > 0 do
    if a % 2 ~= b % 2 then
      r = r + m
    end
    a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2
  end
  return _ljs_to_int32(r)
end

local function _ljs_shl(a, b)
  a = _ljs_to_int32(a)
  local bn = _ljs_to_number(b)
  if bn ~= bn then
    return a
  end
  b = math.floor(bn) % 32
  if b == 0 then
    return a
  end
  return _ljs_to_int32(a * 2 ^ b)
end

local function _ljs_shr(a, b)
  a = _ljs_to_int32(a)
  local bn = _ljs_to_number(b)
  if bn ~= bn then
    return a
  end
  b = math.floor(bn) % 32
  if b == 0 then
    return a
  end
  return math.floor(a / 2 ^ b)
end

local function _ljs_usr(a, b)
  local an = _ljs_to_number(a)
  if an ~= an then
    an = 0
  else
    an = math.floor(an) % 0x100000000
  end
  a = an
  local bn = _ljs_to_number(b)
  if bn ~= bn then
    b = 0
  else
    b = math.floor(bn) % 32
  end
  if b == 0 then
    return a
  end
  return math.floor(a / 2 ^ b)
end

local function _ljs_mod(n, d)
  if n ~= n or d ~= d then
    return 0 / 0
  end
  if n == math.huge or n == -math.huge then
    return 0 / 0
  end
  if d == math.huge or d == -math.huge then
    return n
  end
  if d == 0 then
    return 0 / 0
  end
  if n == 0 then
    return n
  end
  local q = n / d
  local t = q >= 0 and math.floor(q) or math.ceil(q)
  local r = n - t * d
  if r == 0 and 1 / n < 0 then
    return -0.0
  end
  return r
end
