--[[
  test262_helper.lua — busted helper for the test262 ECMAScript conformance suite.

  Loaded by busted's --helper mechanism (see justfile `test262` target).  It
  dynamically discovers all test262 test files by walking the test262/test/
  directory tree, parses their YAML-like frontmatter to determine which tests
  are applicable, transpiles each JavaScript test to Lua via ljs, and
  reports the result as a busted test case.

  This module is self-contained and does NOT depend on the legacy
  test/test262/runner.lua.

  ## Usage

      make test262                                 # Run all curated suites
      make test262 ARGS="--filter=for-in"          # Lua pattern match on test names
      make test262 ARGS="--tags=expressions,call"  # Only tests tagged #expressions AND #call
      make test262 ARGS="--exclude-tags=switch"    # Skip tests tagged #switch
      make test262 ARGS="--output=gtest"           # Use a different output handler

  ## Tag System

  Every busted.describe block is annotated with #tags derived from its suite
  path segments.  For the suite "test/language/expressions/call":

      busted.describe("language/expressions/call #test262 #language #expressions #call", …)

  A global #test262 tag is applied to every describe so --tags=test262 runs
  the whole suite.

  ## Test States

  Each test produces one of:

    pass    — transpiled and executed without error (including negative tests
              that produce their expected parse or runtime error).
    fail    — transpiled but produced the wrong result, or an expected error
              did not occur.
    skip    — test uses unsupported JS features or flags (reported as
              busted.pending so it doesn't count as failure).
    error   — unexpected error during transpilation or Lua load.

  ## Prerequisites

  A test262 checkout at ./test262 relative to the project root:

      git clone --depth 1 https://github.com/tc39/test262.git test262
--]]

local busted = require("busted")
local lfs = require("lfs")
local fm = require("test.test262.frontmatter")
local ljs = require("ljs.transpile")
local t262x = require("test.helpers.test262_transpile")
local syntax_filter = require("test.helpers.syntax_filter")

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

local function is_excluded(path)
  for _, excl in ipairs(EXCLUDED_ROOTS) do
    if path:find(excl, 1, true) == 1 then
      return true
    end
  end
  return false
end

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

  local ok, iter, obj = pcall(lfs.dir, test_root)
  if not ok then
    return suites
  end
  local top_dirs = {}
  for entry in iter, obj do
    if entry ~= "." and entry ~= ".." then
      local full = test_root .. "/" .. entry
      local attrs = lfs.attributes(full)
      if attrs and attrs.mode == "directory" then
        top_dirs[#top_dirs + 1] = { full = full, name = entry }
      end
    end
  end
  table.sort(top_dirs, function(a, b)
    return a.name < b.name
  end)
  for _, td in ipairs(top_dirs) do
    walk(td.full, "test/" .. td.name)
  end

  return suites
end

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
---1. It sets a flag we don't support (module, async, raw, onlyStrict).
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

  -- Load the generated Lua code into a callable function.
  local fn, load_err = load(lua_code, test.rel)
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
-- Busted Test Registration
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

local SKIP_STATS = {}

-- Use a sentinel so the helper only registers tests once, even if busted
-- reloads the module (e.g. during --repeat runs).
if not _TEST262_HELPER_LOADED then
  _TEST262_HELPER_LOADED = true

  busted.subscribe({ "suite", "end" }, function()
    local total = 0
    for _, count in pairs(SKIP_STATS) do
      total = total + count
    end
    if total == 0 then
      return nil, true
    end

    local sorted = {}
    for reason, count in pairs(SKIP_STATS) do
      sorted[#sorted + 1] = { reason = reason, count = count }
    end
    table.sort(sorted, function(a, b)
      return a.count > b.count
    end)

    local lines = { "\n--- test262 skip summary (" .. total .. " skipped) ---" }
    for _, entry in ipairs(sorted) do
      lines[#lines + 1] = string.format("  %-40s %d", entry.reason, entry.count)
    end
    lines[#lines + 1] = "--- end skip summary ---\n"
    io.stderr:write(table.concat(lines, "\n") .. "\n")
    return nil, true
  end)

  busted.describe("test262", function()
    local suites = discover_suites()
    for _, suite in ipairs(suites) do
      -- Strip the "test/" prefix for cleaner display names.
      local label = suite:gsub("^test/", "")
      -- Derive #tags from the suite path for busted's --tags filtering.
      local tags = path_to_tags(suite)
      -- Include #test262 on every describe so --tags=test262 runs everything.
      local full_label = label .. " #test262 " .. tags

      busted.describe(full_label, function()
        local tests = discover_tests(suite)

        for _, test in ipairs(tests) do
          -- Each test is an `it` block so busted can report, filter, and
          -- count it individually.
          busted.it(test.rel, function()
            local status, detail = run_single_test(test)

            if status == "skip" then
              local reason = detail or "skipped by feature/flag"
              SKIP_STATS[reason] = (SKIP_STATS[reason] or 0) + 1
              busted.pending(reason)
            elseif status == "pass" then
              -- No assertion needed — returning without error means success.
              return
            else
              -- Failures and hard errors both surface via error().  busted
              -- catches the error and reports it with the detail string, which
              -- describes what went wrong.
              error(detail or status)
            end
          end)
        end
      end)
    end
  end)
end
