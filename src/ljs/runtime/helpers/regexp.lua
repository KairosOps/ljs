do
  local mt = { __type = "RegExp" }

  function mt:__tostring()
    return "/" .. self.source .. "/" .. self.flags
  end

  function mt:test(str)
    local s = _ljs_tostring(str)
    return _ljs_strict_eq(string.match(s, self._lua_anchored), s) and true or false
  end

  function mt:exec(str)
    local s = _ljs_tostring(str)
    local matches = { string.match(s, self._lua_pattern) }
    if #matches == 0 then
      return _ljs_null
    end
    local result = { matches[1], index = string.find(s, self._lua_pattern) }
    for k, v in ipairs(matches) do
      result[k] = v
    end
    return result
  end

  _ljs_new_regexp = _ljs_fn(function(_ljs_this, pattern, flags)
    local js_to_lua =
      { ["d"] = "%d", ["D"] = "%D", ["s"] = "%s", ["S"] = "%S", ["w"] = "%w", ["W"] = "%W" }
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
    local lua_pat = table.concat(result)
    return setmetatable({
      source = pattern,
      flags = flags or "",
      _lua_pattern = lua_pat,
      _lua_anchored = "^" .. lua_pat .. "$",
    }, mt)
  end)
end
