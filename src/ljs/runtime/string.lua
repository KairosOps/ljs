_ljs_string_prototype.toString = _ljs_fn(function(_ljs_this)
  return _ljs_this._ljs_string_data
end, "toString", 0)
_ljs_string_prototype.valueOf = _ljs_fn(function(_ljs_this)
  return _ljs_this._ljs_string_data
end, "valueOf", 0)
local function _ljs_trunc(n)
  if n ~= n then
    return 0
  end
  return n >= 0 and math.floor(n) or -math.floor(-n)
end

-- §7.2.6 IsRegExp — shared global (helpers/regexp.lua ctor depends on it).
_ljs_is_regexp = function(arg)
  if type(arg) ~= "table" then
    return false
  end
  local matcher = arg[Symbol.match]
  if matcher ~= nil and not _ljs_is_undef(matcher) then
    return _ljs_to_boolean(matcher)
  end
  if rawget(arg, "_matcher") ~= nil then
    return true
  end
  return false
end
local _ljs_is_regexp = _ljs_is_regexp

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

local function _ljs_decode_codepoint(s, byte_pos)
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
end

-- §7.2.1 RequireObjectCoercible for String.prototype receivers.
-- Throws a TypeError (with V8-compatible per-method message) when `this` is
-- null or undefined, before the method reads `_ljs_string_data`.
local function _ljs_require_string_receiver(_ljs_this, method_name)
  if _ljs_is_nilish(_ljs_this) then
    _ljs_type_error("String.prototype." .. method_name .. " called on null or undefined")
  end
end

_ljs_string_prototype.charCodeAt = _ljs_fn(function(_ljs_this, index)
  _ljs_require_string_receiver(_ljs_this, "charCodeAt")
  local s = _ljs_this._ljs_string_data
  index = _ljs_trunc(index or 0)
  local len = _ljs_utf8_len(s)
  if index < 0 or index >= len then
    return (0 / 0)
  end
  local byte_pos = 1
  for _ = 1, index do
    byte_pos = byte_pos + _ljs_utf8_byte_width(s:byte(byte_pos))
  end
  return _ljs_decode_codepoint(s, byte_pos)
end, "charCodeAt", 1)

_ljs_string_prototype.indexOf = _ljs_fn(function(_ljs_this, searchString, position)
  _ljs_require_string_receiver(_ljs_this, "indexOf")
  local s = _ljs_this._ljs_string_data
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
end, "indexOf", 1)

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
  _ljs_require_string_receiver(_ljs_this, "slice")
  local s = _ljs_this._ljs_string_data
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
end, "slice", 2)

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
  _ljs_require_string_receiver(_ljs_this, "trim")
  local s = _ljs_this._ljs_string_data
  if s == "" then
    return ""
  end
  local cps = {}
  local i = 1
  while i <= #s do
    local b = s:byte(i)
    local w = _ljs_utf8_byte_width(b)
    local cp = _ljs_decode_codepoint(s, i)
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
end, "trim", 0)

_ljs_string_prototype.toUpperCase = _ljs_fn(function(_ljs_this)
  _ljs_require_string_receiver(_ljs_this, "toUpperCase")
  local s = _ljs_this._ljs_string_data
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
end, "toUpperCase", 0)

_ljs_string_prototype.toLowerCase = _ljs_fn(function(_ljs_this)
  _ljs_require_string_receiver(_ljs_this, "toLowerCase")
  local s = _ljs_this._ljs_string_data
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
end, "toLowerCase", 0)

_ljs_string_prototype.split = _ljs_fn(function(_ljs_this, separator, limit)
  _ljs_require_string_receiver(_ljs_this, "split")
  local s = _ljs_this._ljs_string_data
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
end, "split", 2)

_ljs_string_prototype.replace = _ljs_fn(function(_ljs_this, searchValue, replaceValue)
  _ljs_require_string_receiver(_ljs_this, "replace")
  local s = _ljs_this._ljs_string_data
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
end, "replace", 2)

_ljs_string_prototype.charAt = _ljs_fn(function(_ljs_this, pos)
  _ljs_require_string_receiver(_ljs_this, "charAt")
  local s = _ljs_this._ljs_string_data
  local position = _ljs_trunc(pos or 0)
  if position < 0 or position >= _ljs_utf8_len(s) then
    return ""
  end
  local char = _ljs_codepoint_at(s, position + 1)
  return char or ""
end, "charAt", 1)

_ljs_string_prototype.substring = _ljs_fn(function(_ljs_this, start, end_)
  _ljs_require_string_receiver(_ljs_this, "substring")
  local s = _ljs_this._ljs_string_data
  local len = _ljs_utf8_len(s)
  local finalStart = _ljs_trunc(start or 0)
  if finalStart ~= finalStart then
    finalStart = 0
  end
  if finalStart < 0 then
    finalStart = 0
  elseif finalStart > len then
    finalStart = len
  end
  local finalEnd = len
  if end_ ~= nil and not _ljs_is_undef(end_) then
    finalEnd = _ljs_trunc(end_)
    if finalEnd ~= finalEnd then
      finalEnd = 0
    end
    if finalEnd < 0 then
      finalEnd = 0
    elseif finalEnd > len then
      finalEnd = len
    end
  end
  if finalStart > finalEnd then
    finalStart, finalEnd = finalEnd, finalStart
  end
  local bfrom = _ljs_cp_to_byte(s, finalStart)
  local bto = _ljs_cp_to_byte(s, finalEnd)
  return s:sub(bfrom, bto - 1)
end, "substring", 2)

_ljs_string_prototype["repeat"] = _ljs_fn(function(_ljs_this, count)
  _ljs_require_string_receiver(_ljs_this, "repeat")
  local s = _ljs_this._ljs_string_data
  local n = _ljs_to_number(count)
  if n ~= n then
    n = 0
  end
  if n < 0 or n == math.huge then
    _ljs_range_error("Invalid count value")
  end
  n = math.floor(n)
  if n == 0 then
    return ""
  end
  return string.rep(s, n)
end, "repeat", 1)

local function _ljs_to_int_inf(x)
  local n = _ljs_to_number(x)
  if n ~= n then
    return 0
  end
  if n == 0 or n == math.huge or n == -math.huge then
    return n
  end
  return n >= 0 and math.floor(n) or -math.floor(-n)
end

_ljs_string_prototype.padStart = _ljs_fn(function(_ljs_this, maxLength, fillString)
  _ljs_require_string_receiver(_ljs_this, "padStart")
  local s = _ljs_this._ljs_string_data
  local mLen = _ljs_to_int_inf(maxLength)
  local sLen = _ljs_utf8_len(s)
  if mLen <= sLen then
    return s
  end
  local filler = " "
  if fillString ~= nil and not _ljs_is_undef(fillString) then
    filler = _ljs_tostring(fillString)
    if filler == "" then
      return s
    end
  end
  local fillLen = mLen - sLen
  local fLen = _ljs_utf8_len(filler)
  local rep = math.floor(fillLen / fLen)
  local rem = fillLen % fLen
  local padding = string.rep(filler, rep)
  if rem > 0 then
    padding = padding .. _ljs_call_member(filler, "slice", 0, rem)
  end
  return padding .. s
end, "padStart", 1)

_ljs_string_prototype.padEnd = _ljs_fn(function(_ljs_this, maxLength, fillString)
  _ljs_require_string_receiver(_ljs_this, "padEnd")
  local s = _ljs_this._ljs_string_data
  local mLen = _ljs_to_int_inf(maxLength)
  local sLen = _ljs_utf8_len(s)
  if mLen <= sLen then
    return s
  end
  local filler = " "
  if fillString ~= nil and not _ljs_is_undef(fillString) then
    filler = _ljs_tostring(fillString)
    if filler == "" then
      return s
    end
  end
  local fillLen = mLen - sLen
  local fLen = _ljs_utf8_len(filler)
  local rep = math.floor(fillLen / fLen)
  local rem = fillLen % fLen
  local padding = string.rep(filler, rep)
  if rem > 0 then
    padding = padding .. _ljs_call_member(filler, "slice", 0, rem)
  end
  return s .. padding
end, "padEnd", 1)

local function _ljs_create_html(contents, tag, attribute, attrValue)
  _ljs_require_object_coercible(contents)
  local contentsStr
  if type(contents) == "table" and contents._ljs_string_data then
    contentsStr = contents._ljs_string_data
  else
    contentsStr = _ljs_tostring(contents)
  end
  local p1 = "<" .. tag
  if attribute ~= "" then
    local attrValueStr = _ljs_tostring(attrValue)
    local escaped = attrValueStr:gsub('"', '&quot;')
    p1 = p1 .. ' ' .. attribute .. '="' .. escaped .. '"'
  end
  return p1 .. ">" .. contentsStr .. "</" .. tag .. ">"
end

_ljs_string_prototype.anchor = _ljs_fn(function(_ljs_this, name)
  return _ljs_create_html(_ljs_this, "a", "name", name)
end, "anchor", 1)

_ljs_string_prototype.big = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "big", "", "")
end, "big", 0)

_ljs_string_prototype.blink = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "blink", "", "")
end, "blink", 0)

_ljs_string_prototype.bold = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "b", "", "")
end, "bold", 0)

_ljs_string_prototype.fixed = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "tt", "", "")
end, "fixed", 0)

_ljs_string_prototype.fontcolor = _ljs_fn(function(_ljs_this, colour)
  return _ljs_create_html(_ljs_this, "font", "color", colour)
end, "fontcolor", 1)

_ljs_string_prototype.fontsize = _ljs_fn(function(_ljs_this, size)
  return _ljs_create_html(_ljs_this, "font", "size", size)
end, "fontsize", 1)

_ljs_string_prototype.italics = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "i", "", "")
end, "italics", 0)

_ljs_string_prototype.link = _ljs_fn(function(_ljs_this, url)
  return _ljs_create_html(_ljs_this, "a", "href", url)
end, "link", 1)

_ljs_string_prototype.small = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "small", "", "")
end, "small", 0)

_ljs_string_prototype.strike = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "strike", "", "")
end, "strike", 0)

_ljs_string_prototype.sub = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "sub", "", "")
end, "sub", 0)

_ljs_string_prototype.sup = _ljs_fn(function(_ljs_this)
  return _ljs_create_html(_ljs_this, "sup", "", "")
end, "sup", 0)

_ljs_string_prototype.substr = _ljs_fn(function(_ljs_this, start, length)
  _ljs_require_object_coercible(_ljs_this)
  local s = _ljs_this._ljs_string_data
  local size = _ljs_utf8_len(s)
  local intStart = _ljs_to_int_inf(start)
  if intStart == -math.huge then
    intStart = 0
  elseif intStart < 0 then
    intStart = math.max(size + intStart, 0)
  else
    intStart = math.min(intStart, size)
  end
  local intLength
  if length == nil or _ljs_is_undef(length) then
    intLength = size
  else
    intLength = _ljs_to_int_inf(length)
  end
  intLength = math.max(0, math.min(intLength, size))
  local intEnd = math.min(intStart + intLength, size)
  if intStart >= intEnd then
    return ""
  end
  local bfrom = _ljs_cp_to_byte(s, intStart)
  local bto = _ljs_cp_to_byte(s, intEnd)
  return s:sub(bfrom, bto - 1)
end, "substr", 2)

_ljs_string_prototype.startsWith = _ljs_fn(function(_ljs_this, searchString, position)
  _ljs_require_string_receiver(_ljs_this, "startsWith")
  if _ljs_is_regexp(searchString) then
    _ljs_type_error(
      "First argument to String.prototype.startsWith must not be a regular expression"
    )
  end
  local s = _ljs_this._ljs_string_data
  local search = _ljs_tostring(searchString)
  local pos = _ljs_to_int_inf(position or 0)
  local len = _ljs_utf8_len(s)
  local start = math.min(math.max(pos, 0), len)
  local bstart = _ljs_cp_to_byte(s, start)
  return s:sub(bstart, bstart + #search - 1) == search
end, "startsWith", 1)

_ljs_string_prototype.endsWith = _ljs_fn(function(_ljs_this, searchString, endPosition)
  _ljs_require_string_receiver(_ljs_this, "endsWith")
  if _ljs_is_regexp(searchString) then
    _ljs_type_error("First argument to String.prototype.endsWith must not be a regular expression")
  end
  local s = _ljs_this._ljs_string_data
  local search = _ljs_tostring(searchString)
  local len = _ljs_utf8_len(s)
  local endPos = len
  if endPosition ~= nil and not _ljs_is_undef(endPosition) then
    endPos = _ljs_to_int_inf(endPosition)
  end
  local finalEnd = math.min(math.max(endPos, 0), len)
  local searchLen = _ljs_utf8_len(search)
  if searchLen == 0 then
    return true
  end
  local start = finalEnd - searchLen
  if start < 0 then
    return false
  end
  local bstart = _ljs_cp_to_byte(s, start)
  return s:sub(bstart, bstart + #search - 1) == search
end, "endsWith", 1)

_ljs_string_prototype.includes = _ljs_fn(function(_ljs_this, searchString, position)
  _ljs_require_string_receiver(_ljs_this, "includes")
  if _ljs_is_regexp(searchString) then
    _ljs_type_error("First argument to String.prototype.includes must not be a regular expression")
  end
  return _ljs_call_member(_ljs_this, "indexOf", searchString, position) ~= -1
end, "includes", 1)

_ljs_string_prototype.concat = _ljs_fn(function(_ljs_this, ...)
  _ljs_require_string_receiver(_ljs_this, "concat")
  local result = _ljs_this._ljs_string_data
  for i = 1, select("#", ...) do
    result = result .. _ljs_tostring(select(i, ...))
  end
  return result
end, "concat", 1)

_ljs_string_box_index = function(t, k)
  if k == "length" then
    return _ljs_utf8_len(rawget(t, "_ljs_string_data") or "")
  end
  if type(k) == "number" then
    local s = rawget(t, "_ljs_string_data") or ""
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
      local s = rawget(t, "_ljs_string_data") or ""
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
  _ljs_this._ljs_string_data = value
  return _ljs_this
end, "String", 1)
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
end, "fromCharCode", 1)

-- ---------------------------------------------------------------------------
-- Property descriptors for String.prototype methods.
-- Per ES spec §22.1.3 + §18 (built-in objects rule), each method is a
-- non-enumerable, writable, configurable data property of String.prototype.
-- The raw value stays in the table for direct lookup; the descriptor makes
-- Object.getOwnPropertyDescriptor / Object.keys report correct attributes.
-- ---------------------------------------------------------------------------
for _, _m in ipairs({
  "anchor", "big", "blink", "bold", "charAt", "charCodeAt", "concat",
  "endsWith", "fixed", "fontcolor", "fontsize", "includes", "indexOf",
  "italics", "link", "padEnd", "padStart", "repeat", "replace", "slice",
  "small", "split", "strike", "sub", "substr", "substring", "sup",
  "toLowerCase", "toString", "toUpperCase", "trim", "valueOf",
  "startsWith",
}) do
  _ljs_set_desc(_ljs_string_prototype, _m, {
    value = rawget(_ljs_string_prototype, _m),
    writable = true,
    enumerable = false,
    configurable = true,
  })
end

-- ---------------------------------------------------------------------------
-- Property descriptors for String constructor static, String.prototype.constructor,
-- and String.prototype.length (#1107).
-- Per ES spec §22.1.1, §22.1.2, §22.1.3 + §18 (built-in objects rule):
--   * String.prototype.constructor slot: {writable:true, enumerable:false, configurable:true}
--     (value = the String constructor; identity already correct via line 708)
--   * String.prototype.length: {value:0, writable:false, enumerable:false, configurable:false}
--     (§22.1.3 explicit override — note writable:FALSE, unlike Array.prototype.length)
--     The rawset makes direct read access return 0 (without it the prototype-chain
--     walk returns garbage); the descriptor fixes Object.getOwnPropertyDescriptor.
--   * String.fromCharCode slot: {writable:true, enumerable:false, configurable:true}
--     (§18 default for static data properties)
-- ---------------------------------------------------------------------------
_ljs_set_desc(String.prototype, "constructor", {
  value = String,
  writable = true,
  enumerable = false,
  configurable = true,
})

rawset(String.prototype, "length", 0)
_ljs_set_desc(String.prototype, "length", {
  value = 0,
  writable = false,
  enumerable = false,
  configurable = false,
})

_ljs_set_desc(String, "fromCharCode", {
  value = rawget(String, "fromCharCode"),
  writable = true,
  enumerable = false,
  configurable = true,
})
