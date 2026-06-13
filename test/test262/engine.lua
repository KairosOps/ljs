--[[
  engine.lua — pure test262 discovery, filtering, and execution logic.

  Extracted from test262_helper.lua so that both the busted helper and a
  custom runner can share the same code without duplicating any logic.

  This module has ZERO dependency on busted — all functions are pure
  (or cache-local) and return simple values.
]]

local lfs = require("lfs")
local fm = require("test.test262.frontmatter")
local t262x = require("test.helpers.test262_transpile")
local syntax_filter = require("test.helpers.syntax_filter")

-- ===========================================================================
-- Runtime environment factory (preamble env isolation, #968)
-- ===========================================================================
-- The ~181 KB preamble is compiled ONCE into a factory thunk on first use; each
-- test re-executes the preamble via the factory to get a fresh, isolated env
-- (fresh locals, prototypes, _ljs_global). User code (transpiled with
-- preamble=false) is then loaded against this env. This saves the per-test
-- preamble compilation cost while preserving per-test isolation.
local _make_env = nil

local function get_runtime_factory()
  if not _make_env then
    local ljs = require("ljs")
    _make_env = ljs.load_runtime()
  end
  return _make_env
end

-- ===========================================================================
-- Configuration
-- ===========================================================================

-- Root directory of the test262 checkout, relative to the project root.
local test262_dir = "test262"

-- Features that ljs does not yet implement.  Tests listing any of these in
-- their frontmatter `features:` block are skipped.
local UNSUPPORTED_FEATURES = {
  ["async-iteration"] = true,
  ["async-functions"] = true,
  ["async"] = true,
  ["generators"] = true,
  ["BigInt"] = true,
  ["Symbol"] = true,
  ["Symbol.iterator"] = true,
  ["Symbol.asyncIterator"] = true,
  ["Symbol.matchAll"] = true,
  ["Symbol.match"] = true,
  ["Symbol.replace"] = true,
  ["Symbol.search"] = true,
  ["Symbol.split"] = true,
  ["Symbol.species"] = true,
  ["Symbol.toPrimitive"] = true,
  ["Symbol.toStringTag"] = true,
  ["Symbol.unscopables"] = true,
  ["regexp-named-groups"] = true,
  ["regexp-unicode-property-escapes"] = true,
  ["regexp-v-flag"] = true,
  ["regexp-modifiers"] = true,
  ["regexp-dotall"] = true,
  ["regexp-lookbehind"] = true,
  ["regexp-backwards-compat"] = true,
  ["Promise"] = true,
  ["Promise.prototype.finally"] = true,
  ["TypedArray"] = true,
  ["Proxy"] = true,
  ["Reflect"] = true,
  ["Reflect.construct"] = true,
  ["Map"] = true,
  ["Set"] = true,
  ["set-methods"] = true,
  ["WeakMap"] = true,
  ["WeakSet"] = true,
  ["WeakRef"] = true,
  ["FinalizationRegistry"] = true,
  ["SharedArrayBuffer"] = true,
  ["Atomics"] = true,
  ["DataView"] = true,
  ["ArrayBuffer"] = true,
  ["resizable-arraybuffer"] = true,
  ["Temporal"] = true,
  ["ShadowRealm"] = true,
  ["import-assertions"] = true,
  ["dynamic-import"] = true,
  ["import.meta"] = true,
  ["source-phase-imports"] = true,
  ["source-phase-imports-module-source"] = true,
  ["explicit-resource-management"] = true,
  ["regexp-flag-escaped"] = true,
  ["new.target"] = true,
  ["object-rest"] = true,
  ["object-spread"] = true,
  ["json-parse-with-source"] = true,
  ["uint8array-base64"] = true,
  ["Intl"] = true,
  ["IsHTMLDDA"] = true,
  ["tail-call-optimization"] = true,
  ["__proto__"] = true,
  ["ComputedPropertyNames"] = true,
  ["ComputedPropertyNamesWithAssignment"] = true,
  ["change-array-by-copy"] = true,
  ["array-find-from-last"] = true,
  ["array-grouping"] = true,
  ["iterator-helpers"] = true,
  ["class-fields-public"] = true,
  ["class-fields-private"] = true,
  ["class-fields-accessor"] = true,
  ["class-static-methods-private"] = true,
  ["class-methods-private"] = true,
  ["class-static-block"] = true,
  ["class-static-fields-public"] = true,
  ["class-static-fields-private"] = true,
  ["class"] = true,
  ["decorators"] = true,
  ["private-in"] = true,
  ["top-level-await"] = true,
  ["Error.isError"] = true,
  ["Error.cause"] = true,
  ["AggregateError"] = true,
  ["DisposableStack"] = true,
  ["AsyncDisposableStack"] = true,
  ["SuppressedError"] = true,
  ["using"] = true,
  ["await-using"] = true,
}

-- Harness includes that depend on unsupported JS features or use patterns
-- ljs cannot yet transpile.  Tests requiring any of these are skipped.
local UNSUPPORTED_INCLUDES = {
  ["asyncHelpers.js"] = true,
  ["atomicsHelper.js"] = true,
  ["detachArrayBuffer.js"] = true,
  ["proxyTrapsHelper.js"] = true,
  ["regExpUtils.js"] = true,
  ["resizableArrayBufferUtils.js"] = true,
  ["testAtomics.js"] = true,
  ["testTypedArray.js"] = true,
  ["testIntl.js"] = true,
  ["temporalHelpers.js"] = true,
  ["nativeFunctionMatcher.js"] = true,
  ["iteratorZipUtils.js"] = true,
  ["wellKnownIntrinsicObjects.js"] = true,
}

-- Directories under test262/test/ that should be excluded from discovery.
-- These contain tests that would all be skipped and add significant noise.
local EXCLUDED_ROOTS = {}

-- ===========================================================================
-- Harness Cache
-- ===========================================================================

-- Cached harness file contents, keyed by filename (e.g. "assert.js").
-- Harness files are prepended to every test so that test262 helper functions
-- like assert.sameValue() and $262 are available.
local HARNESS_CACHE = {}

-- ===========================================================================
-- File Utilities
-- ===========================================================================

---Read the entire contents of a file.
---@param path string  Absolute or relative path to the file.
---@return string|nil content  File contents on success.
---@return nil|string error    Error message on failure.
local function read_file(path)
  local f = io.open(path, "r")
  if not f then
    return nil, "cannot open: " .. path
  end
  local content = f:read("*a")
  f:close()
  return content
end

---Load a test262 harness file, caching its contents for reuse.
---Harness files live in test262/harness/ (e.g. assert.js, sta.js).
---@param name string  Harness filename.
---@return string|nil content
---@return string|nil error
local function load_harness(name)
  if HARNESS_CACHE[name] then
    return HARNESS_CACHE[name]
  end
  local content, err = read_file(test262_dir .. "/harness/" .. name)
  if not content then
    return nil, err
  end
  HARNESS_CACHE[name] = content
  return content
end

-- ===========================================================================
-- Suite Discovery
-- ===========================================================================

local function is_excluded(path)
  for _, excl in ipairs(EXCLUDED_ROOTS) do
    if path:find(excl, 1, true) == 1 then
      return true
    end
  end
  return false
end

---Walk the test262/test/ tree and return an array of suite paths.
---A "suite" is any directory that directly contains at least one .js file
---(excluding _FIXTURE files).  The returned paths are relative to the
---test262 checkout root (e.g. "test/language/expressions/call").
---@return table  Sorted array of suite path strings.
local function discover_suites()
  local suites = {}
  local test_root = test262_dir .. "/test"

  local function walk(dir, rel)
    if is_excluded(rel) then
      return
    end
    local has_tests = false
    local subdirs = {}
    local ok, iter, obj = pcall(lfs.dir, dir)
    if not ok then
      return
    end
    for entry in iter, obj do
      if entry ~= "." and entry ~= ".." then
        local full = dir .. "/" .. entry
        local attrs = lfs.attributes(full)
        if attrs then
          if attrs.mode == "directory" then
            subdirs[#subdirs + 1] = { full = full, rel = rel .. "/" .. entry }
          elseif attrs.mode == "file" and entry:match("%.js$") and not entry:match("_FIXTURE") then
            has_tests = true
          end
        end
      end
    end

    if has_tests then
      suites[#suites + 1] = rel
    end

    table.sort(subdirs, function(a, b)
      return a.rel < b.rel
    end)
    for _, sd in ipairs(subdirs) do
      walk(sd.full, sd.rel)
    end
  end

  walk(test_root, "test")
  return suites
end

-- ===========================================================================
-- Test Discovery
-- ===========================================================================

---Collect .js test files directly within a suite directory (non-recursive).
---Files whose name contains "_FIXTURE" are excluded (they are shared support
---files, not standalone tests).
---@param suite string  Suite path relative to the test262 checkout root
---                      (e.g. "test/built-ins/Array/from").
---@return table  Array of { path = full_path, rel = relative_path } tables,
---               sorted by path.
local function discover_tests(suite)
  local tests = {}
  local dir = test262_dir .. "/" .. suite

  local ok, iter, obj = pcall(lfs.dir, dir)
  if not ok then
    return tests
  end
  for entry in iter, obj do
    if entry ~= "." and entry ~= ".." then
      local full = dir .. "/" .. entry
      local attrs = lfs.attributes(full)
      if
        attrs
        and attrs.mode == "file"
        and entry:match("%.js$")
        and not entry:match("_FIXTURE")
      then
        local rel = full:sub(#test262_dir + 2)
        tests[#tests + 1] = { path = full, rel = rel }
      end
    end
  end

  table.sort(tests, function(a, b)
    return a.path < b.path
  end)
  return tests
end

-- ===========================================================================
-- Skip Logic
-- ===========================================================================

---Determine whether a test should be skipped based on its frontmatter
---metadata.
---
---A test is skipped when:
---1. It sets a flag we don't support (module, async, raw).
---2. It lists a feature in UNSUPPORTED_FEATURES.
---3. It includes a harness file listed in UNSUPPORTED_INCLUDES.
---@param meta table  Parsed frontmatter (see test.test262.frontmatter).
---@return boolean skip
---@return string? reason  Human-readable reason for the skip, or nil.
local function should_skip(meta)
  -- Tests that must run as ES modules.
  if meta.flag_set["module"] then
    return true, "module"
  end

  -- Tests that require an async execution context.
  if meta.flag_set["async"] then
    return true, "async"
  end

  -- Raw tests (no harness injection).
  if meta.flag_set["raw"] then
    return true, "raw"
  end

  -- Check features against the unsupported set.
  for _, feat in ipairs(meta.features) do
    if UNSUPPORTED_FEATURES[feat] then
      return true, "feature:" .. feat
    end
  end

  -- Check harness includes against the unsupported set.
  for _, inc in ipairs(meta.includes) do
    if UNSUPPORTED_INCLUDES[inc] then
      return true, "include:" .. inc
    end
  end

  return false
end

-- ===========================================================================
-- Test Assembly
-- ===========================================================================

---Assemble the full JavaScript source for a test by prepending harness files.
---For onlyStrict tests, a "use strict" directive is prepended first so the
---parser enables strict mode for the entire program. Then standard harness
---files (sta.js, assert.js), per-test includes, and the test body follow.
---@param meta table         Parsed frontmatter metadata.
---@param test_source string  Raw test file contents.
---@return string  Concatenated JS source ready for transpilation.
local function build_test_js(meta, test_source)
  local parts = {}

  if meta.flag_set["onlyStrict"] then
    parts[#parts + 1] = '"use strict";'
  end

  -- Standard harness files — always prepended so $262 and assert are
  -- available to the test.
  local sta = load_harness("sta.js")
  if sta then
    parts[#parts + 1] = sta
  end

  local assert_h = load_harness("assert.js")
  if assert_h then
    parts[#parts + 1] = assert_h
  end

  -- Per-test harness includes declared in frontmatter.
  for _, inc in ipairs(meta.includes) do
    local content = load_harness(inc)
    if content then
      parts[#parts + 1] = content
    end
  end

  -- The test body goes last.
  parts[#parts + 1] = test_source

  return table.concat(parts, "\n")
end

-- ===========================================================================
-- Test Execution
-- ===========================================================================

local try_transpile = t262x.try_transpile

---Transpile a test's JavaScript to Lua, load it, and execute it.
---
---Handles these outcomes:
---1. Transpile fails + negative/parse    → pass (expected parse error)
---2. Transpile fails (unexpected)         → error
---3. Transpile succeeds + negative/parse  → fail (should have errored)
---4. Lua load fails                       → error
---5. Execution succeeds + no negative     → pass
---6. Execution succeeds + negative        → fail (expected error didn't occur)
---7. Execution throws + negative + match  → pass
---8. Execution throws + negative + mismatch → fail
---9. Execution throws + no negative       → fail
---
---@param test table  { path = full_filesystem_path, rel = relative_path }
---@return string status   "pass", "fail", "skip", or "error"
---@return string? detail  Error message or skip reason.
local function run_single_test(test)
  -- Read the test's JavaScript source.
  local source, err = read_file(test.path)
  if not source then
    return "error", "read: " .. err
  end

  -- Parse YAML frontmatter for flags, features, includes, negative.
  local meta = fm.parse(source)

  -- Check if this test should be skipped.
  local skip, reason = should_skip(meta)
  if skip then
    return "skip", reason
  end

  -- Check source for unsupported syntax patterns (generators, async functions)
  -- that may not be declared in the frontmatter features list.
  skip, reason = syntax_filter.should_skip_by_syntax(source)
  if skip then
    return "skip", reason
  end

  -- Assemble the full JS source (harness + test body).
  local js_code = build_test_js(meta, source)

  -- Transpile JavaScript → Lua.
  local status, detail, lua_code = try_transpile(js_code, meta)
  if status ~= "ok" then
    return status, detail
  end

  -- Load the generated Lua code into a callable function. The user code was
  -- transpiled with preamble=false, so load it against a fresh runtime env
  -- (preamble env isolation, #968).
  local env = get_runtime_factory()()
  local fn, load_err = load(lua_code, test.rel, "t", env)
  if not fn then
    return "error", "load: " .. tostring(load_err)
  end

  -- Execute the test.
  local exec_ok, exec_err = pcall(fn)
  if exec_ok then
    if meta.negative then
      -- Expected a runtime error but none was thrown.
      return "fail", "expected " .. meta.negative.type .. " but no error thrown"
    end
    return "pass", nil
  else
    -- Normalise the error value to a string.  Lua errors can be any type
    -- (strings, tables with .message, bare tables, etc.).
    local err_str
    if type(exec_err) == "table" then
      err_str = tostring(exec_err.message or exec_err)
    else
      err_str = tostring(exec_err)
    end

    if meta.negative then
      if err_str:find(meta.negative.type) then
        -- Expected error type was thrown — test passes.
        return "pass", nil
      end
      -- Wrong error type was thrown.
      return "fail", "expected " .. meta.negative.type .. " but got: " .. err_str:match("^[^\n]*")
    end
    -- Unexpected runtime error.
    return "fail", err_str:match("^[^\n]*")
  end
end

-- ===========================================================================
-- Tags
-- ===========================================================================

---Build a space-separated #tag string from a suite directory path.
---Each path segment becomes a #tag (the leading "test" segment is skipped).
---
---Example: "test/language/expressions/call" → "#language #expressions #call"
---@param suite_path string  Full suite path relative to test262 checkout.
---@return string  Space-separated tags.
local function path_to_tags(suite_path)
  local segments = {}
  for seg in suite_path:gmatch("[^/]+") do
    if seg ~= "test" then
      segments[#segments + 1] = "#" .. seg
    end
  end
  return table.concat(segments, " ")
end

-- ===========================================================================
-- Module
-- ===========================================================================

local engine = {
  test262_dir = test262_dir,
  UNSUPPORTED_FEATURES = UNSUPPORTED_FEATURES,
  UNSUPPORTED_INCLUDES = UNSUPPORTED_INCLUDES,
  EXCLUDED_ROOTS = EXCLUDED_ROOTS,
  discover_suites = discover_suites,
  discover_tests = discover_tests,
  should_skip = should_skip,
  build_test_js = build_test_js,
  run_single_test = run_single_test,
  path_to_tags = path_to_tags,
}

return engine
