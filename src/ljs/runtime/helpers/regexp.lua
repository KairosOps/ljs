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

  -- §22.2.6.4.1 RegExpHasFlag
  local function reg_exp_has_flag(regexp, code_unit)
    if
      type(regexp) ~= "table"
      or regexp == _ljs_null
      or _ljs_is_undef(regexp)
      or _ljs_is_symbol(regexp)
    then
      _ljs_type_error("RegExp.prototype flag accessor called on a non-object")
    end
    if rawget(regexp, "_original_flags") == nil then
      if regexp == RegExp.prototype then
        return _ljs_undefined
      end
      _ljs_type_error("RegExp.prototype flag accessor called on a non-RegExp object")
    end
    local flags = rawget(regexp, "_original_flags")
    if flags:find(code_unit, 1, true) then
      return true
    end
    return false
  end

  -- §22.2.6.13.1 EscapeRegExpPattern (pragmatic: empty → "(?:)", escape unescaped `/` and line terminators).
  -- ljs stores OriginalSource verbatim from the literal/ctor arg, so `/` may already be escaped (`\/`)
  -- and line terminators may already be in escape form (`\n`). Walk the string and only escape the
  -- unescaped code points. U+2028/U+2029 (3 UTF-8 bytes each) are also escaped to `\u2028`/`\u2029`.
  local function escape_reg_exp_pattern(pattern)
    if pattern == "" then
      return "(?:)"
    end
    local result = {}
    local i = 1
    local n = #pattern
    while i <= n do
      local c = pattern:sub(i, i)
      if c == "\\" and i + 1 <= n then
        result[#result + 1] = "\\"
        result[#result + 1] = pattern:sub(i + 1, i + 1)
        i = i + 2
      elseif c == "/" then
        result[#result + 1] = "\\/"
        i = i + 1
      elseif c == "\n" then
        result[#result + 1] = "\\n"
        i = i + 1
      elseif c == "\r" then
        result[#result + 1] = "\\r"
        i = i + 1
      elseif c == "\226" and i + 2 <= n then
        local b2 = pattern:sub(i + 1, i + 1)
        local b3 = pattern:sub(i + 2, i + 2)
        if b2 == "\128" and b3 == "\168" then
          result[#result + 1] = "\\u2028"
          i = i + 3
        elseif b2 == "\128" and b3 == "\169" then
          result[#result + 1] = "\\u2029"
          i = i + 3
        else
          result[#result + 1] = c
          i = i + 1
        end
      else
        result[#result + 1] = c
        i = i + 1
      end
    end
    return table.concat(result)
  end

  -- Instance __index: preserves the original receiver when delegating to prototype accessors.
  -- Known gap (out of scope, see #1204): Object.create(RegExp.prototype) bypasses this shim and
  -- reads prototype accessors with the prototype as receiver, so its flag getters return undefined
  -- instead of throwing. No test262 coverage for that case.
  local regexp_instance_index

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
        _original_source = pattern,
        _original_flags = flags,
        lastIndex = 0,
        _lua_pattern = lua_pat,
        _lua_anchored = "^" .. lua_pat .. "$",
      }, { __index = regexp_instance_index, __ljs_proto = RegExp.prototype })
    end

    -- Called with new — set fields on the instance created by _ljs_new
    _ljs_this._original_source = pattern
    _ljs_this._original_flags = flags
    _ljs_this.lastIndex = 0
    _ljs_this._lua_pattern = lua_pat
    _ljs_this._lua_anchored = "^" .. lua_pat .. "$"
    -- _ljs_new sets a plain __index=RegExp.prototype; replace with the receiver-aware shim.
    setmetatable(_ljs_this, { __index = regexp_instance_index, __ljs_proto = RegExp.prototype })
    return _ljs_this
  end, "RegExp", 2)

  function regexp_instance_index(t, k)
    local d = _ljs_get_desc(RegExp.prototype, k)
    if d then
      if d.get then
        if type(d.get) == "table" then
          local raw = rawget(d.get, "_ljs_raw")
          if raw then
            return raw(t)
          end
        end
        return d.get(t)
      end
      if d.value ~= nil then
        return d.value
      end
    end
    return RegExp.prototype[k]
  end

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
      _original_source = pattern,
      _original_flags = flags or "",
      lastIndex = 0,
      _lua_pattern = lua_pat,
      _lua_anchored = "^" .. lua_pat .. "$",
    }, { __index = regexp_instance_index, __ljs_proto = RegExp.prototype })
  end)

  -- §22.2.6.x — per-flag accessor getters (each delegates to RegExpHasFlag)
  local function make_flag_getter(name, code_unit)
    return _ljs_fn(function(_ljs_this)
      return reg_exp_has_flag(_ljs_this, code_unit)
    end, "get " .. name, 0)
  end

  local global_getter = make_flag_getter("global", "g")
  local has_indices_getter = make_flag_getter("hasIndices", "d")
  local ignore_case_getter = make_flag_getter("ignoreCase", "i")
  local dot_all_getter = make_flag_getter("dotAll", "s")
  local multiline_getter = make_flag_getter("multiline", "m")
  local sticky_getter = make_flag_getter("sticky", "y")
  local unicode_getter = make_flag_getter("unicode", "u")
  local unicode_sets_getter = make_flag_getter("unicodeSets", "v")

  -- §22.2.6.4 get flags
  local flags_getter = _ljs_fn(function(_ljs_this)
    if
      type(_ljs_this) ~= "table"
      or _ljs_this == _ljs_null
      or _ljs_is_undef(_ljs_this)
      or _ljs_is_symbol(_ljs_this)
    then
      _ljs_type_error("RegExp.prototype.flags called on a non-object")
    end
    local result = {}
    if _ljs_to_boolean(_ljs_this.hasIndices) then
      result[#result + 1] = "d"
    end
    if _ljs_to_boolean(_ljs_this.global) then
      result[#result + 1] = "g"
    end
    if _ljs_to_boolean(_ljs_this.ignoreCase) then
      result[#result + 1] = "i"
    end
    if _ljs_to_boolean(_ljs_this.multiline) then
      result[#result + 1] = "m"
    end
    if _ljs_to_boolean(_ljs_this.dotAll) then
      result[#result + 1] = "s"
    end
    if _ljs_to_boolean(_ljs_this.unicode) then
      result[#result + 1] = "u"
    end
    if _ljs_to_boolean(_ljs_this.unicodeSets) then
      result[#result + 1] = "v"
    end
    if _ljs_to_boolean(_ljs_this.sticky) then
      result[#result + 1] = "y"
    end
    return table.concat(result)
  end, "get flags", 0)

  -- §22.2.6.13 get source
  local source_getter = _ljs_fn(function(_ljs_this)
    if
      type(_ljs_this) ~= "table"
      or _ljs_this == _ljs_null
      or _ljs_is_undef(_ljs_this)
      or _ljs_is_symbol(_ljs_this)
    then
      _ljs_type_error("RegExp.prototype.source called on a non-object")
    end
    if rawget(_ljs_this, "_original_source") == nil then
      if _ljs_this == RegExp.prototype then
        return "(?:)"
      end
      _ljs_type_error("RegExp.prototype.source called on a non-RegExp object")
    end
    return escape_reg_exp_pattern(rawget(_ljs_this, "_original_source"))
  end, "get source", 0)

  -- Install accessors as getter-only descriptors on RegExp.prototype (§22.2.6.3–22.2.6.19)
  local function install_accessor(name, getter)
    _ljs_set_desc(RegExp.prototype, name, { get = getter, enumerable = false, configurable = true })
  end

  install_accessor("global", global_getter)
  install_accessor("hasIndices", has_indices_getter)
  install_accessor("ignoreCase", ignore_case_getter)
  install_accessor("dotAll", dot_all_getter)
  install_accessor("multiline", multiline_getter)
  install_accessor("sticky", sticky_getter)
  install_accessor("unicode", unicode_getter)
  install_accessor("unicodeSets", unicode_sets_getter)
  install_accessor("flags", flags_getter)
  install_accessor("source", source_getter)
  _ljs_install_descriptor_hooks(RegExp.prototype)
end
