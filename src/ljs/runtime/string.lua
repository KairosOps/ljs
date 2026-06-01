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

_ljs_string_prototype.charCodeAt = _ljs_fn(function(_ljs_this, index)
  local s = _ljs_this._ljs_data
  index = _ljs_trunc(index or 0)
  if index < 0 or index >= #s then
    return (0 / 0)
  end
  return s:byte(index + 1)
end)

setmetatable(_ljs_string_prototype, { __index = _ljs_object_prototype })

local utf8 = require("ljs.utf8")
local _ljs_codepoint_to_utf8 = utf8.codepoint_to_utf8
local _ljs_utf8_len = utf8.len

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
    local b = s:byte(byte_pos)
    if b >= 240 then
      byte_pos = byte_pos + 4
    elseif b >= 224 then
      byte_pos = byte_pos + 3
    elseif b >= 192 then
      byte_pos = byte_pos + 2
    else
      byte_pos = byte_pos + 1
    end
  end
  local found = s:find(searchString, byte_pos, true)
  if not found then
    return -1
  end
  local cp_index = 0
  local i = 1
  while i < found do
    local b = s:byte(i)
    if b >= 240 then
      i = i + 4
    elseif b >= 224 then
      i = i + 3
    elseif b >= 192 then
      i = i + 2
    else
      i = i + 1
    end
    cp_index = cp_index + 1
  end
  return cp_index
end)

_ljs_string_box_index = function(t, k)
  if k == "length" then
    return _ljs_utf8_len(rawget(t, "_ljs_data") or "")
  end
  if type(k) == "number" then
    local s = rawget(t, "_ljs_data") or ""
    if k >= 1 and k <= #s and math.floor(k) == k then
      return s:sub(k, k)
    end
    return _ljs_undefined
  end
  if type(k) == "string" then
    if k == "0" or k:match("^[1-9]%d*$") then
      local s = rawget(t, "_ljs_data") or ""
      local n = tonumber(k) + 1
      if n <= #s then
        return s:sub(n, n)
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
