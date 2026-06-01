_ljs_string_prototype.toString = _ljs_fn(function(_ljs_this)
  return _ljs_this._ljs_data
end)
_ljs_string_prototype.valueOf = _ljs_fn(function(_ljs_this)
  return _ljs_this._ljs_data
end)
local function _ljs_trunc(n)
  if n ~= n then
    return 0
  end
  return n >= 0 and math.floor(n) or -math.floor(-n)
end

setmetatable(_ljs_string_prototype, { __index = _ljs_object_prototype })

local utf8 = require("ljs.utf8")
local _ljs_codepoint_to_utf8 = utf8.codepoint_to_utf8
local _ljs_utf8_len = utf8.len

local function _ljs_utf8_byte_width(b)
  if b >= 240 then
    return 4
  elseif b >= 224 then
    return 3
  elseif b >= 192 then
    return 2
  else
    return 1
  end
end

_ljs_string_prototype.charCodeAt = _ljs_fn(function(_ljs_this, index)
  local s = _ljs_this._ljs_data
  index = _ljs_trunc(index or 0)
  local len = _ljs_utf8_len(s)
  if index < 0 or index >= len then
    return (0 / 0)
  end
  local byte_pos = 1
  for _ = 1, index do
    byte_pos = byte_pos + _ljs_utf8_byte_width(s:byte(byte_pos))
  end
  local b = s:byte(byte_pos)
  local w = _ljs_utf8_byte_width(b)
  if w == 1 then
    return b
  elseif w == 2 then
    return (b % 32) * 64 + (s:byte(byte_pos + 1) % 64)
  elseif w == 3 then
    return (b % 16) * 4096 + (s:byte(byte_pos + 1) % 64) * 64 + (s:byte(byte_pos + 2) % 64)
  else
    return (b % 8) * 262144
      + (s:byte(byte_pos + 1) % 64) * 4096
      + (s:byte(byte_pos + 2) % 64) * 64
      + (s:byte(byte_pos + 3) % 64)
  end
end)

_ljs_string_prototype.indexOf = _ljs_fn(function(_ljs_this, searchString, position)
  local s = _ljs_this._ljs_data
  if type(searchString) == "nil" then
    searchString = "undefined"
  else
    searchString = _ljs_tostring(searchString)
  end
  local pos = _ljs_trunc(position or 0)
  if pos < 0 then
    pos = 0
  end
  local len = _ljs_utf8_len(s)
  if pos > len then
    pos = len
  end
  if searchString == "" then
    return pos
  end
  local searchLen = _ljs_utf8_len(searchString)
  if pos + searchLen > len then
    return -1
  end
  local byte_pos = 1
  for _ = 1, pos do
    byte_pos = byte_pos + _ljs_utf8_byte_width(s:byte(byte_pos))
  end
  local found = s:find(searchString, byte_pos, true)
  if not found then
    return -1
  end
  local cp_index = 0
  local i = 1
  while i < found do
    i = i + _ljs_utf8_byte_width(s:byte(i))
    cp_index = cp_index + 1
  end
  return cp_index
end)

local function _ljs_cp_to_byte(s, cp_index)
  local byte_pos = 1
  for _ = 1, cp_index do
    if byte_pos > #s then
      return #s
    end
    byte_pos = byte_pos + _ljs_utf8_byte_width(s:byte(byte_pos))
  end
  return byte_pos
end

local function _ljs_codepoint_at(s, cp_index)
  local byte_pos = 1
  for _ = 1, cp_index - 1 do
    if byte_pos > #s then
      return nil
    end
    byte_pos = byte_pos + _ljs_utf8_byte_width(s:byte(byte_pos))
  end
  if byte_pos > #s then
    return nil
  end
  local width = _ljs_utf8_byte_width(s:byte(byte_pos))
  return s:sub(byte_pos, byte_pos + width - 1)
end

_ljs_string_prototype.slice = _ljs_fn(function(_ljs_this, start_val, end_val)
  local s = _ljs_this._ljs_data
  local len = _ljs_utf8_len(s)
  local int_start
  if start_val == nil or _ljs_is_undef(start_val) then
    int_start = 0
  else
    int_start = _ljs_trunc(start_val)
    if int_start ~= int_start then
      int_start = 0
    end
  end
  local from_
  if int_start == -math.huge then
    from_ = 0
  elseif int_start < 0 then
    from_ = math.max(len + int_start, 0)
  else
    from_ = math.min(int_start, len)
  end
  local int_end
  if end_val == nil or _ljs_is_undef(end_val) then
    int_end = len
  else
    int_end = _ljs_trunc(end_val)
  end
  local to_
  if int_end == -math.huge then
    to_ = 0
  elseif int_end < 0 then
    to_ = math.max(len + int_end, 0)
  else
    to_ = math.min(int_end, len)
  end
  if from_ >= to_ then
    return ""
  end
  local bfrom = _ljs_cp_to_byte(s, from_)
  local bto = _ljs_cp_to_byte(s, to_)
  return s:sub(bfrom, bto - 1)
end)

local _ljs_whitespace = {
  [0x09] = true,
  [0x0B] = true,
  [0x0C] = true,
  [0x20] = true,
  [0xA0] = true,
  [0x1680] = true,
  [0x2000] = true,
  [0x2001] = true,
  [0x2002] = true,
  [0x2003] = true,
  [0x2004] = true,
  [0x2005] = true,
  [0x2006] = true,
  [0x2007] = true,
  [0x2008] = true,
  [0x2009] = true,
  [0x200A] = true,
  [0x202F] = true,
  [0x205F] = true,
  [0x3000] = true,
  [0xFEFF] = true,
  [0x0A] = true,
  [0x0D] = true,
  [0x2028] = true,
  [0x2029] = true,
}

_ljs_string_prototype.trim = _ljs_fn(function(_ljs_this)
  local s = _ljs_this._ljs_data
  if s == "" then
    return ""
  end
  local cps = {}
  local i = 1
  while i <= #s do
    local b = s:byte(i)
    local w = _ljs_utf8_byte_width(b)
    local cp
    if w == 1 then
      cp = b
    elseif w == 2 then
      cp = (b % 32) * 64 + (s:byte(i + 1) % 64)
    elseif w == 3 then
      cp = (b % 16) * 4096 + (s:byte(i + 1) % 64) * 64 + (s:byte(i + 2) % 64)
    else
      cp = (b % 8) * 262144
        + (s:byte(i + 1) % 64) * 4096
        + (s:byte(i + 2) % 64) * 64
        + (s:byte(i + 3) % 64)
    end
    cps[#cps + 1] = { cp = cp, pos = i, width = w }
    i = i + w
  end
  local first = 1
  while first <= #cps and _ljs_whitespace[cps[first].cp] do
    first = first + 1
  end
  local last = #cps
  while last >= first and _ljs_whitespace[cps[last].cp] do
    last = last - 1
  end
  if first > last then
    return ""
  end
  return s:sub(cps[first].pos, cps[last].pos + cps[last].width - 1)
end)

_ljs_string_prototype.toUpperCase = _ljs_fn(function(_ljs_this)
  local s = _ljs_this._ljs_data
  local result = {}
  local i = 1
  while i <= #s do
    local b = s:byte(i)
    if b >= 97 and b <= 122 then
      result[#result + 1] = string.char(b - 32)
    else
      local w = _ljs_utf8_byte_width(b)
      result[#result + 1] = s:sub(i, i + w - 1)
    end
    i = i + _ljs_utf8_byte_width(b)
  end
  return table.concat(result)
end)

_ljs_string_prototype.toLowerCase = _ljs_fn(function(_ljs_this)
  local s = _ljs_this._ljs_data
  local result = {}
  local i = 1
  while i <= #s do
    local b = s:byte(i)
    if b >= 65 and b <= 90 then
      result[#result + 1] = string.char(b + 32)
    else
      local w = _ljs_utf8_byte_width(b)
      result[#result + 1] = s:sub(i, i + w - 1)
    end
    i = i + _ljs_utf8_byte_width(b)
  end
  return table.concat(result)
end)

_ljs_string_prototype.split = _ljs_fn(function(_ljs_this, separator, limit)
  local s = _ljs_this._ljs_data
  if limit ~= nil then
    limit = tonumber(limit)
    if limit == nil or limit ~= limit or limit == math.huge or limit == -math.huge then
      limit = 0
    else
      limit = math.floor(limit) % 4294967296
      if limit < 0 then
        limit = limit + 4294967296
      end
    end
  else
    limit = 0xFFFFFFFF
  end
  if limit == 0 then
    return _ljs_new(Array)
  end
  if separator == nil then
    local arr = _ljs_new(Array)
    rawset(arr, 1, s)
    rawset(arr, "length", 1)
    return arr
  end
  separator = _ljs_tostring(separator)
  local len = _ljs_utf8_len(s)
  local sep_len = _ljs_utf8_len(separator)
  if sep_len == 0 then
    local out_len = math.min(limit, len)
    local arr = _ljs_new(Array)
    for i = 1, out_len do
      rawset(arr, i, _ljs_codepoint_at(s, i))
    end
    rawset(arr, "length", out_len)
    return arr
  end
  if s == "" then
    local arr = _ljs_new(Array)
    rawset(arr, 1, s)
    rawset(arr, "length", 1)
    return arr
  end
  local substrings = {}
  local search_start = 1
  while true do
    local found = s:find(separator, search_start, true)
    if not found then
      break
    end
    substrings[#substrings + 1] = s:sub(search_start, found - 1)
    if #substrings >= limit then
      local arr = _ljs_new(Array)
      for i = 1, #substrings do
        rawset(arr, i, substrings[i])
      end
      rawset(arr, "length", #substrings)
      return arr
    end
    search_start = found + #separator
  end
  substrings[#substrings + 1] = s:sub(search_start)
  local arr = _ljs_new(Array)
  for i = 1, #substrings do
    rawset(arr, i, substrings[i])
  end
  rawset(arr, "length", #substrings)
  return arr
end)

_ljs_string_prototype.replace = _ljs_fn(function(_ljs_this, searchValue, replaceValue)
  local s = _ljs_this._ljs_data
  local searchString
  if searchValue == nil then
    searchString = "undefined"
  else
    searchString = _ljs_tostring(searchValue)
  end
  local replaceString
  if replaceValue == nil then
    replaceString = "undefined"
  else
    replaceString = _ljs_tostring(replaceValue)
  end
  if searchString == "" then
    return replaceString .. s
  end
  local found = s:find(searchString, 1, true)
  if not found then
    return s
  end
  local preceding = s:sub(1, found - 1)
  local following = s:sub(found + #searchString)
  return preceding .. replaceString .. following
end)

_ljs_string_box_index = function(t, k)
  if k == "length" then
    return _ljs_utf8_len(rawget(t, "_ljs_data") or "")
  end
  if type(k) == "number" then
    local s = rawget(t, "_ljs_data") or ""
    if k >= 1 and k == math.floor(k) then
      local result = _ljs_codepoint_at(s, k)
      if result then
        return result
      end
    end
    return _ljs_undefined
  end
  if type(k) == "string" then
    if k == "0" or k:match("^[1-9]%d*$") then
      local s = rawget(t, "_ljs_data") or ""
      local n = tonumber(k) + 1
      local result = _ljs_codepoint_at(s, n)
      if result then
        return result
      end
      return _ljs_undefined
    end
  end
  return _ljs_string_prototype[k]
end

local String = _ljs_fn(function(_ljs_this, ...)
  local value
  if select("#", ...) == 0 then
    value = ""
  else
    value = _ljs_tostring(...)
  end
  if _ljs_this == nil then
    return value
  end
  _ljs_this._ljs_data = value
  return _ljs_this
end)
String.prototype = _ljs_string_prototype
_ljs_string_prototype.constructor = String

String.fromCharCode = _ljs_fn(function(_ljs_this, ...)
  local chars = {}
  for i = 1, select("#", ...) do
    local code = select(i, ...)
    if code ~= code then
      code = 0
    end
    local truncated = _ljs_trunc(code)
    if truncated ~= truncated or truncated == math.huge or truncated == -math.huge then
      truncated = 0
    end
    local cp = truncated % 65536
    local encoded = _ljs_codepoint_to_utf8(cp)
    if encoded then
      chars[#chars + 1] = encoded
    end
  end
  return table.concat(chars)
end)
