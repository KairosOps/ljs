local RegExp
do
  local _ljs_regex = require("ljs.runtime.helpers.regexp_engine")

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

  -- Compile a pattern+flags via the engine; on failure throws a Lua error
  -- (proper SyntaxError wiring is #1203, depends on #1201).
  local function compile_engine(pattern, flags)
    local matcher = _ljs_regex.compile(pattern, flags)
    if not matcher then
      error(("Invalid regular expression: %s"):format(pattern), 0)
    end
    return matcher
  end

  -- Instance __index: preserves the original receiver when delegating to prototype accessors,
  -- and walks the instance's prototype chain via __ljs_proto so subclass instances still
  -- resolve properties on their own prototype (e.g. R.prototype) before falling through
  -- to RegExp.prototype. Known gap (out of scope, see #1204): Object.create(RegExp.prototype)
  -- bypasses this shim and reads prototype accessors with the prototype as receiver, so its
  -- flag getters return undefined instead of throwing. No test262 coverage for that case.
  local regexp_instance_index

  -- Walks the prototype chain starting from `proto`, mirroring _ljs_instanceof semantics:
  -- `__index` (table) wins, else `__ljs_proto` fallback (for descriptor-aware protos).
  local function next_proto(proto)
    local mt = getmetatable(proto)
    if not mt then
      return nil
    end
    local idx = mt.__index
    if type(idx) == "table" then
      return idx
    end
    return mt.__ljs_proto
  end

  RegExp = _ljs_ctor(function(_ljs_this, pattern, flags)
    -- §22.2.4 step 1
    local pattern_is_regexp = _ljs_is_regexp(pattern)

    -- §22.2.4 step 2 (NewTarget is undefined — called without `new`):
    -- newTarget = active function object = RegExp. Step 2.1.2 same-object return.
    if _ljs_this == nil then
      if pattern_is_regexp and flags == nil then
        local pattern_ctor = pattern.constructor
        if pattern_ctor == RegExp then
          return pattern
        end
      end
    end

    -- §22.2.4 steps 4–6: derive patternSource + (possibly defaulted) flags.
    local pattern_source
    if type(pattern) == "table" and rawget(pattern, "_matcher") ~= nil then
      -- step 4: real RegExp object → use [[OriginalSource]]; default flags from [[OriginalFlags]].
      pattern_source = rawget(pattern, "_original_source")
      if flags == nil then
        flags = rawget(pattern, "_original_flags")
      end
    elseif pattern_is_regexp then
      -- step 5: RegExp-like (not a real RegExp object) → Get(source)/Get(flags).
      pattern_source = pattern.source
      if flags == nil then
        flags = pattern.flags
      end
    else
      -- step 6: plain pattern.
      pattern_source = pattern
    end

    -- RegExpInitialize — ToString pattern/flags, recompile, set internal slots.
    if pattern_source ~= nil then
      pattern_source = _ljs_tostring(pattern_source)
    else
      pattern_source = "(?:)"
    end
    flags = flags ~= nil and _ljs_tostring(flags) or ""

    local matcher = compile_engine(pattern_source, flags)

    if _ljs_this == nil then
      -- §22.2.4 step 7 (no `new`): RegExpAlloc(RegExp) → fresh object with RegExp.prototype.
      return setmetatable({
        _original_source = pattern_source,
        _original_flags = flags,
        lastIndex = 0,
        _matcher = matcher,
      }, { __index = regexp_instance_index, __ljs_proto = RegExp.prototype })
    end

    -- §22.2.4 step 7 (with `new`): use the instance _ljs_new allocated. Its metatable
    -- was { __index = newTarget.prototype }; preserve that prototype so subclasses work.
    local existing_mt = getmetatable(_ljs_this)
    local subclass_proto = existing_mt and existing_mt.__index or RegExp.prototype
    _ljs_this._original_source = pattern_source
    _ljs_this._original_flags = flags
    _ljs_this.lastIndex = 0
    _ljs_this._matcher = matcher
    setmetatable(_ljs_this, { __index = regexp_instance_index, __ljs_proto = subclass_proto })
    return _ljs_this
  end, "RegExp", 2)

  function regexp_instance_index(t, k)
    local proto = getmetatable(t).__ljs_proto
    while proto ~= nil do
      -- Accessor/data descriptors on this proto (e.g. RegExp.prototype source/flags).
      local d = _ljs_get_desc(proto, k)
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
      -- Plain value on this proto (e.g. constructor, methods assigned directly).
      local v = rawget(proto, k)
      if v ~= nil then
        return v
      end
      proto = next_proto(proto)
    end
    return nil
  end

  -- Prototype methods
  -- §22.2.6.17 RegExp.prototype.toString — reads source/flags via Get (getter-aware).
  RegExp.prototype.toString = _ljs_fn(function(_ljs_this)
    if
      type(_ljs_this) ~= "table"
      or _ljs_this == _ljs_null
      or _ljs_is_undef(_ljs_this)
      or _ljs_is_symbol(_ljs_this)
    then
      _ljs_type_error("RegExp.prototype.toString called on incompatible receiver")
    end
    local pattern = _ljs_tostring(_ljs_this.source)
    local flags = _ljs_tostring(_ljs_this.flags)
    return "/" .. pattern .. "/" .. flags
  end, "toString", 0)

  -- §22.2.7.8 MakeMatchIndicesIndexPairArray (no named groups: hasGroups=false → groups=undefined).
  -- `indices_list` is 1-based: index 1 is the full-match record {s=,e=}, 2..n+1 are capture
  -- records (or _ljs_undefined for unmatched captures). s/e are 0-based per spec.
  local function make_match_indices_index_pair_array(indices_list)
    local n = #indices_list
    local arr = _ljs_new(Array, n)
    for i = 1, n do
      local entry = indices_list[i]
      if entry == _ljs_undefined then
        rawset(arr, i, _ljs_undefined)
      else
        local pair = _ljs_new(Array, 2)
        rawset(pair, 1, entry.s)
        rawset(pair, 2, entry.e)
        rawset(arr, i, pair)
      end
    end
    rawset(arr, "groups", _ljs_undefined)
    return arr
  end

  -- §22.2.7.2 RegExpBuiltinExec (matcher is 1-based; spec/JS boundary is 0-based).
  -- Conversion happens ONLY here (see handoff §2): lastIndex is 0-based, matcher takes +1.
  local function reg_exp_builtin_exec(regexp, str)
    local input_chars = _ljs_regex.to_chars(str)
    local length = #input_chars

    -- step 2: Get(lastIndex) is unconditional (valueOf must fire), then ToLength.
    local lastIndex = _ljs_to_length(regexp.lastIndex)

    local flags = rawget(regexp, "_original_flags") or ""
    local global = flags:find("g", 1, true) ~= nil
    local sticky = flags:find("y", 1, true) ~= nil
    local has_indices = flags:find("d", 1, true) ~= nil

    -- step 7: discard lastIndex iff neither g nor y.
    if not global and not sticky then
      lastIndex = 0
    end

    local matcher = rawget(regexp, "_matcher")
    -- step 9: fullUnicode — engine has no u/v mode yet (deferred); plain +1 advance below.

    -- step 13 loop. Note: no empty-match guard (spec has none; Node confirms).
    local r
    while true do
      if lastIndex > length then
        if global or sticky then
          -- step 13.1.1.1: Set(lastIndex, +0, true) — throws on non-writable.
          _ljs_put_strict(regexp, "lastIndex", 0)
        end
        return _ljs_null
      end
      -- step 13.2: matcher is 1-based → +1.
      r = matcher(input_chars, lastIndex + 1)
      if r == nil then
        if sticky then
          -- step 13.4.2.1.1: Set(lastIndex, +0, true) — throws on non-writable.
          _ljs_put_strict(regexp, "lastIndex", 0)
          return _ljs_null
        end
        -- step 13.4.2.2: AdvanceStringIndex (fullUnicode=false → plain +1).
        lastIndex = lastIndex + 1
      else
        break
      end
    end

    -- step 14: endIndex (0-based exclusive). Matcher's `e` is 1-based exclusive → -1.
    local endIndex = r.e - 1

    -- step 16: Set lastIndex on success iff g or y (throws on non-writable).
    if global or sticky then
      _ljs_put_strict(regexp, "lastIndex", endIndex)
    end

    -- step 17-21: build the result Array via _ljs_new(Array, n+1) so it is instanceof Array.
    local n = matcher.n_caps
    local array = _ljs_new(Array, n + 1)
    -- step 22-23: index (0-based = the lastIndex at the match) and input.
    rawset(array, "index", lastIndex)
    rawset(array, "input", str)

    -- step 24-29: matched substring at index 0.
    rawset(array, 1, _ljs_regex.matched_substring(r))

    -- step 30-32: groups — no named groups yet (#1199) → undefined.
    rawset(array, "groups", _ljs_undefined)

    -- step 25-27: indices list (only built if d flag).
    local indices_list
    if has_indices then
      indices_list = { { s = lastIndex, e = endIndex } }
    end

    -- step 34: captures [1..n].
    for i = 1, n do
      local cap = r.cap[i]
      if cap == nil then
        -- step 34.2: undefined capture.
        rawset(array, i + 1, _ljs_undefined)
        if has_indices then
          indices_list[i + 1] = _ljs_undefined
        end
      else
        local captured = _ljs_regex.capture_substring(r, i)
        rawset(array, i + 1, captured)
        if has_indices then
          -- 0-based exclusive ends (cap.s/cap.e are 1-based exclusive).
          indices_list[i + 1] = { s = cap.s - 1, e = cap.e - 1 }
        end
      end
    end

    -- step 35: indices array (MakeMatchIndicesIndexPairArray) under `d` flag.
    if has_indices then
      rawset(array, "indices", make_match_indices_index_pair_array(indices_list))
    end

    return array
  end

  -- §22.2.6.2 RegExp.prototype.exec — DIRECT call to RegExpBuiltinExec (avoids
  -- RegExpExec dispatch's infinite recursion when this.exec resolves to this method).
  RegExp.prototype.exec = _ljs_fn(function(_ljs_this, string)
    -- step 2: RequireInternalSlot([[RegExpMatcher]]).
    if type(_ljs_this) ~= "table" or _ljs_this == _ljs_null or rawget(_ljs_this, "_matcher") == nil then
      _ljs_type_error("RegExp.prototype.exec called on incompatible receiver")
    end
    local str = _ljs_tostring(string)
    return reg_exp_builtin_exec(_ljs_this, str)
  end, "exec", 1)

  -- §22.2.7.1 RegExpExec — dynamic dispatch honoring a callable `exec` override.
  local function reg_exp_exec(regexp, str)
    local exec = regexp.exec
    if _ljs_is_function(exec) then
      -- step 2.1: Call(exec, regexp, «str»).
      local result = _ljs_call_member(exec, "call", regexp, str)
      if result ~= _ljs_null and not (type(result) == "table" and result ~= _ljs_null) then
        _ljs_type_error("exec did not return an object or null")
      end
      return result
    end
    -- step 3: RequireInternalSlot([[RegExpMatcher]]).
    if type(regexp) ~= "table" or regexp == _ljs_null or rawget(regexp, "_matcher") == nil then
      _ljs_type_error("RegExpExec called on a non-RegExp object")
    end
    return reg_exp_builtin_exec(regexp, str)
  end

  -- §22.2.6.16 RegExp.prototype.test — uses RegExpExec (dynamic dispatch).
  RegExp.prototype.test = _ljs_fn(function(_ljs_this, str)
    -- step 2: only Object-ness (no RequireInternalSlot before ToString).
    if
      type(_ljs_this) ~= "table"
      or _ljs_this == _ljs_null
      or _ljs_is_undef(_ljs_this)
      or _ljs_is_symbol(_ljs_this)
    then
      _ljs_type_error("RegExp.prototype.test called on incompatible receiver")
    end
    local string = _ljs_tostring(str)
    local match = reg_exp_exec(_ljs_this, string)
    return match ~= _ljs_null
  end, "test", 1)

  -- Keep _ljs_new_regexp for regex literals — uses the same engine + prototype.
  _ljs_new_regexp = _ljs_fn(function(_ljs_this, pattern, flags)
    local matcher = compile_engine(pattern, flags or "")
    return setmetatable({
      _original_source = pattern,
      _original_flags = flags or "",
      lastIndex = 0,
      _matcher = matcher,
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

  -- §22.2.5.3 get RegExp[Symbol.species] — accessor on the constructor itself.
  -- Returns the this value (so a subclass R[Symbol.species] === R via proto-chain lookup).
  local species_getter = _ljs_fn(function(_ljs_this)
    return _ljs_this
  end, "get [Symbol.species]", 0)
  _ljs_set_desc(RegExp, Symbol.species, {
    get = species_getter,
    set = nil,
    enumerable = false,
    configurable = true,
  })
  _ljs_install_descriptor_hooks(RegExp)
end
