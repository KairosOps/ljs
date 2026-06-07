--[[
  test262_helper.lua — busted helper for the test262 ECMAScript conformance suite.

  Loaded by busted's --helper mechanism (see justfile `test262` target).  It
  dynamically discovers test262 test files within a curated set of suite
  directories, parses their YAML-like frontmatter to determine which tests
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

-- Curated suite directories beneath test262/ that contain tests ljs can
-- potentially handle.  Each entry is a path relative to the test262 checkout
-- root.  This list deliberately excludes suites that target unsupported
-- features (classes, generators, async, built-ins, etc.) because every test
-- in them would be skipped anyway.  Keeping a curated list makes discovery
-- fast and avoids noise from 40k+ skipped tests.
local SUITES = {
  "test/language/arguments-object",
  "test/language/asi",
  "test/language/block-scope",
  "test/language/comments",
  "test/language/destructuring",
  "test/language/directive-prologue",
  "test/language/eval-code",
  "test/language/expressions/addition",
  "test/language/expressions/array",
  "test/language/expressions/arrow-function",
  "test/language/expressions/assignment",
  "test/language/expressions/bitwise-and",
  "test/language/expressions/bitwise-not",
  "test/language/expressions/bitwise-or",
  "test/language/expressions/bitwise-xor",
  "test/language/expressions/call",
  "test/language/expressions/coalesce",
  "test/language/expressions/comma",
  "test/language/expressions/compound-assignment",
  "test/language/expressions/concatenation",
  "test/language/expressions/conditional",
  "test/language/expressions/delete",
  "test/language/expressions/division",
  "test/language/expressions/does-not-equals",
  "test/language/expressions/equals",
  "test/language/expressions/exponentiation",
  "test/language/expressions/function",
  "test/language/expressions/greater-than",
  "test/language/expressions/greater-than-or-equal",
  "test/language/expressions/grouping",
  "test/language/expressions/in",
  "test/language/expressions/instanceof",
  "test/language/expressions/left-shift",
  "test/language/expressions/less-than",
  "test/language/expressions/less-than-or-equal",
  "test/language/expressions/logical-and",
  "test/language/expressions/logical-assignment",
  "test/language/expressions/logical-not",
  "test/language/expressions/logical-or",
  "test/language/expressions/member-expression",
  "test/language/expressions/modulus",
  "test/language/expressions/multiplication",
  "test/language/expressions/new",
  "test/language/expressions/object",
  "test/language/expressions/postfix-decrement",
  "test/language/expressions/postfix-increment",
  "test/language/expressions/prefix-decrement",
  "test/language/expressions/prefix-increment",
  "test/language/expressions/property-accessors",
  "test/language/expressions/relational",
  "test/language/expressions/right-shift",
  "test/language/expressions/strict-does-not-equals",
  "test/language/expressions/strict-equals",
  "test/language/expressions/subtraction",
  "test/language/expressions/super",
  "test/language/expressions/template-literal",
  "test/language/expressions/this",
  "test/language/expressions/typeof",
  "test/language/expressions/unary-minus",
  "test/language/expressions/unary-plus",
  "test/language/expressions/unsigned-right-shift",
  "test/language/expressions/void",
  "test/language/function-code",
  "test/language/identifiers",
  "test/language/literals",
  "test/language/punctuators",
  "test/language/reserved-words",
  "test/language/rest-parameters",
  "test/language/source-text",
  "test/language/statementList",
  "test/language/statements/block",
  "test/language/statements/break",
  "test/language/statements/continue",
  "test/language/statements/do-while",
  "test/language/statements/empty",
  "test/language/statements/expression",
  "test/language/statements/for",
  "test/language/statements/for-in",
  "test/language/statements/for-of",
  "test/language/statements/function",
  "test/language/statements/if",
  "test/language/statements/labeled",
  "test/language/statements/return",
  "test/language/statements/switch",
  "test/language/statements/throw",
  "test/language/statements/try",
  "test/language/statements/variable",
  "test/language/statements/while",
  "test/language/types",
  "test/language/white-space",
  "test/language/line-terminators",
}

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

---Recursively discover .js test files under a suite directory.
---Files whose name contains "_FIXTURE" are excluded (they are shared support
---files, not standalone tests).
---@param suite string  Suite path relative to the test262 checkout root
---                      (e.g. "test/language/statements/for").
---@return table  Array of { path = full_path, rel = relative_path } tables,
---               sorted by path.
local function discover_tests(suite)
  local tests = {}
  local dir = test262_dir .. "/" .. suite

  -- Recursively walk the directory tree, collecting .js files.
  local function walk(d)
    local ok, iter, obj = pcall(lfs.dir, d)
    if not ok then
      return
    end
    for entry in iter, obj do
      if entry ~= "." and entry ~= ".." then
        local full = d .. "/" .. entry
        local attrs = lfs.attributes(full)
        if attrs then
          if attrs.mode == "directory" then
            walk(full)
          elseif attrs.mode == "file" and entry:match("%.js$") and not entry:match("_FIXTURE") then
            -- Strip the test262 root prefix for a portable relative path
            -- (e.g. "test/language/statements/for/S12.6.3_A1.js").
            local rel = full:sub(#test262_dir + 2)
            tests[#tests + 1] = { path = full, rel = rel }
          end
        end
      end
    end
  end

  walk(dir)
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

  -- Tests that only apply in strict mode (we run sloppy only).
  if meta.flag_set["onlyStrict"] then
    return true, "onlyStrict"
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
---The standard harness files (sta.js, assert.js) are always included first,
---followed by any per-test includes listed in the frontmatter, then the test
---body.
---@param meta table         Parsed frontmatter metadata.
---@param test_source string  Raw test file contents.
---@return string  Concatenated JS source ready for transpilation.
local function build_test_js(meta, test_source)
  local parts = {}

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

local function try_transpile(js_code, meta)
  local ok, lua_code_or_err = pcall(ljs.transpile_source, js_code)
  if not ok then
    if meta and meta.negative and meta.negative.phase == "parse" then
      return "pass", nil, nil
    end
    local msg = type(lua_code_or_err) == "table"
        and tostring(lua_code_or_err.message or lua_code_or_err)
      or tostring(lua_code_or_err):match("^[^\n]*")
    return "error", msg, nil
  end

  local lua_code = lua_code_or_err
  if not lua_code then
    if meta and meta.negative and meta.negative.phase == "parse" then
      return "pass", nil, nil
    end
    return "error", "transpile returned nil", nil
  end

  if meta and meta.negative and meta.negative.phase == "parse" then
    return "fail", "expected parse error but transpilation succeeded", lua_code
  end

  return "ok", nil, lua_code
end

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

-- Use a sentinel so the helper only registers tests once, even if busted
-- reloads the module (e.g. during --repeat runs).
if not _TEST262_HELPER_LOADED then
  _TEST262_HELPER_LOADED = true

  busted.describe("test262", function()
    for _, suite in ipairs(SUITES) do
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
              busted.pending(detail or "skipped by feature/flag")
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

return {
  try_transpile = try_transpile,
}
