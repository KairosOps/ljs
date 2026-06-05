local M = {}

function M.codepoint_to_utf8(n)
  local f = math.floor
  if n <= 0x7f then
    return string.char(n)
  elseif n <= 0x7ff then
    return string.char(f(n / 64) + 192, n % 64 + 128)
  elseif n <= 0xffff then
    return string.char(f(n / 4096) + 224, f(n % 4096 / 64) + 128, n % 64 + 128)
  elseif n <= 0x10ffff then
    return string.char(
      f(n / 262144) + 240,
      f(n % 262144 / 4096) + 128,
      f(n % 4096 / 64) + 128,
      n % 64 + 128
    )
  end
  return nil
end

function M.len(s)
  return select(2, s:gsub("[^\128-\191]", ""))
end

function M.decode(s, pos)
  local b = s:byte(pos)
  if not b then
    return nil
  end
  if b < 0x80 then
    return b, 1
  elseif b < 0xC0 then
    return nil
  elseif b < 0xE0 then
    local b2 = s:byte(pos + 1)
    if not b2 then
      return nil
    end
    return (b - 0xC0) * 0x40 + (b2 - 0x80), 2
  elseif b < 0xF0 then
    local b2 = s:byte(pos + 1)
    local b3 = s:byte(pos + 2)
    if not b2 or not b3 then
      return nil
    end
    return (b - 0xE0) * 0x1000 + (b2 - 0x80) * 0x40 + (b3 - 0x80), 3
  else
    local b2 = s:byte(pos + 1)
    local b3 = s:byte(pos + 2)
    local b4 = s:byte(pos + 3)
    if not b2 or not b3 or not b4 then
      return nil
    end
    return (b - 0xF0) * 0x40000 + (b2 - 0x80) * 0x1000 + (b3 - 0x80) * 0x40 + (b4 - 0x80), 4
  end
end

return M
