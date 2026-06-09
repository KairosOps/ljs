local RegExp
do
  local js_to_lua =
    { ["d"] = "%d", ["D"] = "%D", ["s"] = "%s", ["S"] = "%S", ["w"] = "%w", ["W"] = "%W" }

  local function convert_pattern(pattern)
    local result = {}
    local i = 1
    local n = #pattern
    while i <= n do
      local c = pattern:sub(i, i)
      if c == "\\" then
        if i + 1 <= n then
          local nc = pattern:sub(i + 1, i + 1)
          local lc = js_to_lua[nc]
          if lc then
            result[#result + 1] = lc
          else
            result[#result + 1] = c
            result[#result + 1] = nc
          end
          i = i + 2
        else
          result[#result + 1] = c
          i = i + 1
        end
      elseif c == "[" then
        result[#result + 1] = c
        i = i + 1
        if i <= n and pattern:sub(i, i) == "^" then
          result[#result + 1] = "^"
          i = i + 1
        end
        if i <= n and pattern:sub(i, i) == "]" then
          result[#result + 1] = "]"
          i = i + 1
        end
        while i <= n do
          local cc = pattern:sub(i, i)
          if cc == "]" then
            result[#result + 1] = cc
            i = i + 1
            break
          elseif cc == "%" then
            result[#result + 1] = "%%"
            i = i + 1
          else
            local lcc = js_to_lua[cc]
            result[#result + 1] = lcc or cc
            i = i + 1
          end
        end
      else
        result[#result + 1] = c:match("[%(%)%.%%%+%-%*%?%[%]%^%$]") and ("%" .. c) or c
        i = i + 1
      end
    end
    return table.concat(result)
  end

  RegExp = _ljs_ctor(function(_ljs_this, pattern, flags)
    -- RegExp(regexpObj) without flags → return same object (spec §22.2.4.1 step 2.1.2)
    if type(pattern) == "table" and rawget(pattern, "_lua_pattern") and flags == nil then
      return pattern
    end
    -- Coerce pattern to string, default to "(?:)"
    if pattern ~= nil then
      pattern = _ljs_tostring(pattern)
    else
      pattern = "(?:)"
    end
    flags = flags ~= nil and _ljs_tostring(flags) or ""

    local lua_pat = convert_pattern(pattern)

    if _ljs_this == nil then
      -- Called without new — create new object
      return setmetatable({
        source = pattern,
        flags = flags,
        _lua_pattern = lua_pat,
        _lua_anchored = "^" .. lua_pat .. "$",
      }, { __index = RegExp.prototype })
    end

    -- Called with new — set fields on the instance created by _ljs_new
    _ljs_this.source = pattern
    _ljs_this.flags = flags
    _ljs_this._lua_pattern = lua_pat
    _ljs_this._lua_anchored = "^" .. lua_pat .. "$"
    return _ljs_this
  end, "RegExp", 2)

  -- Prototype methods
  RegExp.prototype.toString = _ljs_fn(function(_ljs_this)
    return "/" .. _ljs_this.source .. "/" .. _ljs_this.flags
  end)

  RegExp.prototype.test = _ljs_fn(function(_ljs_this, str)
    local s = _ljs_tostring(str)
    return _ljs_strict_eq(string.match(s, _ljs_this._lua_anchored), s) and true or false
  end)

  RegExp.prototype.exec = _ljs_fn(function(_ljs_this, str)
    local s = _ljs_tostring(str)
    local matches = { string.match(s, _ljs_this._lua_pattern) }
    if #matches == 0 then
      return _ljs_null
    end
    local result = { matches[1], index = string.find(s, _ljs_this._lua_pattern) }
    for k, v in ipairs(matches) do
      result[k] = v
    end
    return result
  end)

  -- Keep _ljs_new_regexp for regex literals — reuses convert_pattern, uses same prototype
  _ljs_new_regexp = _ljs_fn(function(_ljs_this, pattern, flags)
    local lua_pat = convert_pattern(pattern)
    return setmetatable({
      source = pattern,
      flags = flags or "",
      _lua_pattern = lua_pat,
      _lua_anchored = "^" .. lua_pat .. "$",
    }, { __index = RegExp.prototype })
  end)
end
