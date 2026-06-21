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

  -- §22.2.7.8 MakeMatchIndicesIndexPairArray.
  -- `indices_list` is 1-based: index 1 is the full-match record {s=,e=}, 2..n+1 are capture
  -- records (or _ljs_undefined for unmatched captures). s/e are 0-based per spec.
  -- `group_names` is parallel to captures (length n): group_names[i] = name|nil for capture i+1.
  -- `has_groups` is true iff the pattern has any named groups (→ groups object on indices).
  local function make_match_indices_index_pair_array(indices_list, group_names, has_groups)
    local n = #indices_list
    local arr = _ljs_new(Array, n)
    local groups
    local group_keys
    if has_groups then
      -- §22.2.7.8 step 6.1: OrdinaryObjectCreate(null). Track insertion order
      -- via __ljs_keys so enumeration matches source order.
      group_keys = {}
      groups = setmetatable({}, {
        __index = function(t, k)
          return _ljs_undefined
        end,
        __ljs_keys = group_keys,
      })
    else
      groups = _ljs_undefined
    end
    for i = 1, n do
      local entry = indices_list[i]
      local pair
      if entry == _ljs_undefined then
        rawset(arr, i, _ljs_undefined)
        pair = _ljs_undefined
      else
        pair = _ljs_new(Array, 2)
        rawset(pair, 1, entry.s)
        rawset(pair, 2, entry.e)
        rawset(arr, i, pair)
      end
      -- §22.2.7.8 step 9.5: i > 0 (i.e. i ≥ 2 in 1-based Lua) → check groupNames[i-2].
      -- group_names is 1-based with entries for captures 1..n-1; group_names[i-1] aligns
      -- with indices_list[i] (since indices_list[1] is the full match).
      if i > 1 and has_groups then
        local name = group_names and group_names[i - 1]
        if name ~= nil then
          -- Spec NOTE: later matched value overwrites earlier undefined write.
          local is_new = rawget(groups, name) == nil
          rawset(groups, name, pair)
          if is_new then
            group_keys[#group_keys + 1] = name
          end
        end
      end
    end
    rawset(arr, "groups", groups)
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

    -- step 30-32: groups — OrdinaryObjectCreate(null) iff any named groups.
    -- Track insertion order via __ljs_keys so Object.keys / for-in enumerate
    -- in source order (per spec NOTE on CreateDataPropertyOrThrow; required by
    -- test262 duplicate-names-group-property-enumeration-order.js).
    local has_named = matcher.has_named
    local groups
    local group_keys
    if has_named then
      group_keys = {}
      groups = setmetatable({}, {
        __index = function(t, k)
          return _ljs_undefined
        end,
        __ljs_keys = group_keys,
      })
    else
      groups = _ljs_undefined
    end
    rawset(array, "groups", groups)

    -- step 25-27: indices list (only built if d flag).
    local indices_list
    if has_indices then
      indices_list = { { s = lastIndex, e = endIndex } }
    end

    -- §22.2.7.2 step 33: matchedGroupNames — set of names already matched.
    -- step 34: captures [1..n]. group_names is parallel to captures (built
    -- unconditionally so we can hand it to MakeMatchIndicesIndexPairArray).
    local matched_group_names = {}
    local group_names = {}
    local names = matcher.names
    for i = 1, n do
      local cap = r.cap[i]
      local captured
      if cap == nil then
        -- step 34.2: undefined capture.
        captured = _ljs_undefined
        rawset(array, i + 1, _ljs_undefined)
        if has_indices then
          indices_list[i + 1] = _ljs_undefined
        end
      else
        captured = _ljs_regex.capture_substring(r, i)
        rawset(array, i + 1, captured)
        if has_indices then
          -- 0-based exclusive ends (cap.s/cap.e are 1-based exclusive).
          indices_list[i + 1] = { s = cap.s - 1, e = cap.e - 1 }
        end
      end
      -- step 34.5: duplicate-name resolution.
      local name = names and names[i] or nil
      if name then
        if matched_group_names[name] then
          -- step 34.5.2: later duplicate in unmatched alternative (asserted).
          group_names[i] = nil
        else
          if captured ~= _ljs_undefined then
            matched_group_names[name] = true
          end
          -- Spec NOTE: may overwrite an earlier undefined write (later matched
          -- value always comes after earlier unmatched duplicates in cap order).
          local is_new = rawget(groups, name) == nil
          rawset(groups, name, captured)
          if is_new then
            group_keys[#group_keys + 1] = name
          end
          group_names[i] = name
        end
      else
        group_names[i] = nil
      end
    end

    -- step 35: indices array (MakeMatchIndicesIndexPairArray) under `d` flag.
    if has_indices then
      rawset(array, "indices", make_match_indices_index_pair_array(indices_list, group_names, has_named))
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

  -- §22.2.7.3 AdvanceStringIndex — codepoint +1 (u/v mode surrogate-pair logic
  -- deferred pending #1199/#1218; ljs strings are codepoint-indexed already).
  local function advance_string_index(str, index, full_unicode)
    if full_unicode then
      return index + 1
    end
    return index + 1
  end

  -- §22.2.6.11 RegExp.prototype[Symbol.replace] (string, replaceValue).
  -- Spec-correct per ecma262: reuses the SAME regexp instance (no species
  -- construction), only Set(lastIndex,0,true) when global.
  RegExp.prototype[Symbol.replace] = _ljs_fn(function(_ljs_this, string, replaceValue)
    local regexp = _ljs_this
    -- step 2
    if
      type(regexp) ~= "table"
      or regexp == _ljs_null
      or _ljs_is_undef(regexp)
      or _ljs_is_symbol(regexp)
    then
      _ljs_type_error("RegExp.prototype[Symbol.replace] called on incompatible receiver")
    end
    local str = _ljs_tostring(string)
    local length_s = _ljs_utf8_len(str)
    local functional_replace = _ljs_is_function(replaceValue)
    if not functional_replace then
      if replaceValue == nil or _ljs_is_undef(replaceValue) then
        replaceValue = "undefined"
      else
        replaceValue = _ljs_tostring(replaceValue)
      end
    end
    local flags = _ljs_tostring(regexp.flags)
    local global = flags:find("g", 1, true) ~= nil
    local full_unicode = flags:find("u", 1, true) ~= nil or flags:find("v", 1, true) ~= nil
    if global then
      _ljs_put_strict(regexp, "lastIndex", 0)
    end
    -- step 10-12: collect match results
    local results = {}
    while true do
      local result = reg_exp_exec(regexp, str)
      if result == _ljs_null then
        break
      end
      results[#results + 1] = result
      if not global then
        break
      end
      local matched = _ljs_tostring(result[1])
      if matched == "" then
        local this_index = _ljs_to_length(regexp.lastIndex)
        local next_index = advance_string_index(str, this_index, full_unicode)
        _ljs_put_strict(regexp, "lastIndex", next_index)
      end
    end
    -- step 13-15: build accumulated result
    local accumulated = {}
    local next_source_position = 0
    for _, result in ipairs(results) do
      local result_length = _ljs_to_length(result.length)
      local n_captures = math.max(result_length - 1, 0)
      local matched = _ljs_tostring(result[1])
      local match_length = _ljs_utf8_len(matched)
      local position = _ljs_to_length(result.index)
      if position < 0 then
        position = 0
      elseif position > length_s then
        position = length_s
      end
      local captures = {}
      for capture_number = 1, n_captures do
        local cap_n = result[capture_number + 1]
        if cap_n ~= nil and not _ljs_is_undef(cap_n) then
          captures[capture_number] = _ljs_tostring(cap_n)
        else
          captures[capture_number] = _ljs_undefined
        end
      end
      local named_captures = result.groups
      local replacement_string
      if functional_replace then
        local args = { matched }
        for i = 1, n_captures do
          args[#args + 1] = captures[i] == _ljs_undefined and _ljs_undefined or captures[i]
        end
        args[#args + 1] = position
        args[#args + 1] = str
        if named_captures ~= nil and not _ljs_is_undef(named_captures) then
          args[#args + 1] = named_captures
        end
        replacement_string = _ljs_tostring(_ljs_call(replaceValue, (unpack or table.unpack)(args)))
      else
        local nc = named_captures
        if nc ~= nil and not _ljs_is_undef(nc) then
          nc = _ljs_to_object(nc)
        end
        replacement_string = _ljs_get_substitution(matched, str, position, captures, nc, replaceValue)
      end
      if position >= next_source_position then
        accumulated[#accumulated + 1] = _ljs_str_slice_by_cp(str, next_source_position, position)
        accumulated[#accumulated + 1] = replacement_string
        next_source_position = position + match_length
      end
    end
    if next_source_position >= length_s then
      return table.concat(accumulated)
    end
    accumulated[#accumulated + 1] = _ljs_str_slice_by_cp(str, next_source_position, length_s)
    return table.concat(accumulated)
  end, "[Symbol.replace]", 2)

  -- §22.2.6.14 RegExp.prototype[Symbol.split] (string, limit).
  -- Per spec: uses SpeciesConstructor to build a fresh splitter with `y` flag
  -- appended, and uses RegExpExec (dynamic dispatch) for each match attempt.
  RegExp.prototype[Symbol.split] = _ljs_fn(function(_ljs_this, string, limit)
    local regexp = _ljs_this
    if
      type(regexp) ~= "table"
      or regexp == _ljs_null
      or _ljs_is_undef(regexp)
      or _ljs_is_symbol(regexp)
    then
      _ljs_type_error("RegExp.prototype[Symbol.split] called on incompatible receiver")
    end
    local str = _ljs_tostring(string)
    -- step 4: SpeciesConstructor(regexp, %RegExp%) §7.3.22
    local ctor = regexp.constructor
    local species
    if ctor == nil or _ljs_is_undef(ctor) then
      species = RegExp
    else
      local species_slot = ctor[Symbol.species]
      if species_slot == nil or species_slot == _ljs_null or _ljs_is_undef(species_slot) then
        species = RegExp
      else
        species = species_slot
      end
    end
    local flags = _ljs_tostring(regexp.flags)
    local unicode_matching = flags:find("u", 1, true) ~= nil or flags:find("v", 1, true) ~= nil
    local new_flags = flags:find("y", 1, true) ~= nil and flags or flags .. "y"
    local splitter = _ljs_new(species, regexp, new_flags)
    local array = _ljs_new(Array)
    rawset(array, "length", 0)
    local length_a = 0
    local lim
    if limit == nil or _ljs_is_undef(limit) then
      lim = 4294967295
    else
      lim = _ljs_to_uint32(limit)
    end
    if lim == 0 then
      return array
    end
    if str == "" then
      local match_result = reg_exp_exec(splitter, str)
      if match_result ~= _ljs_null then
        return array
      end
      rawset(array, 1, str)
      rawset(array, "length", 1)
      return array
    end
    local size = _ljs_utf8_len(str)
    local last_match_end = 0
    local search_index = 0
    while search_index < size do
      _ljs_put_strict(splitter, "lastIndex", search_index)
      local match_result = reg_exp_exec(splitter, str)
      if match_result == _ljs_null then
        search_index = advance_string_index(str, search_index, unicode_matching)
      else
        local match_end = _ljs_to_length(splitter.lastIndex)
        if match_end > size then
          match_end = size
        end
        if match_end == last_match_end then
          search_index = advance_string_index(str, search_index, unicode_matching)
        else
          length_a = length_a + 1
          rawset(array, length_a, _ljs_str_slice_by_cp(str, last_match_end, search_index))
          if length_a == lim then
            rawset(array, "length", length_a)
            return array
          end
          last_match_end = match_end
          local number_of_captures = _ljs_to_length(match_result.length) - 1
          if number_of_captures < 0 then
            number_of_captures = 0
          end
          for capture_index = 1, number_of_captures do
            local next_capture = match_result[capture_index + 1]
            if next_capture == nil then
              next_capture = _ljs_undefined
            end
            length_a = length_a + 1
            rawset(array, length_a, next_capture)
            if length_a == lim then
              rawset(array, "length", length_a)
              return array
            end
          end
          search_index = last_match_end
        end
      end
    end
    length_a = length_a + 1
    rawset(array, length_a, _ljs_str_slice_by_cp(str, last_match_end, size))
    rawset(array, "length", length_a)
    return array
  end, "[Symbol.split]", 2)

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
  -- §22.2.6.11 / §22.2.6.14 — install Symbol.replace and Symbol.split as
  -- non-enumerable, writable, configurable data properties (matching the
  -- descriptor shape used by other RegExp.prototype methods). The methods
  -- themselves were assigned to RegExp.prototype[Symbol.replace] etc. above
  -- via direct table assignment; the descriptor here makes the attributes
  -- reported by Object.getOwnPropertyDescriptor spec-correct.
  _ljs_set_desc(RegExp.prototype, Symbol.replace, {
    value = RegExp.prototype[Symbol.replace],
    writable = true,
    enumerable = false,
    configurable = true,
  })
  _ljs_set_desc(RegExp.prototype, Symbol.split, {
    value = RegExp.prototype[Symbol.split],
    writable = true,
    enumerable = false,
    configurable = true,
  })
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
