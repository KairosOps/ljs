--[[
  test262_helper.lua — busted helper for the test262 ECMAScript conformance suite.

  Loaded by busted's --helper mechanism (see justfile `test262-busted` target).
  Delegates all discovery, filtering, and execution to test.test262.engine.

  ## Usage

      make test262-busted                                 # Run all curated suites
      make test262-busted ARGS="--filter=for-in"          # Lua pattern match on test names
      make test262-busted ARGS="--tags=expressions,call"  # Only tests tagged #expressions AND #call
      make test262-busted ARGS="--exclude-tags=switch"    # Skip tests tagged #switch
      make test262-busted ARGS="--output=gtest"           # Use a different output handler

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
local engine = require("test.test262.engine")

-- Use a sentinel so the helper only registers tests once, even if busted
-- reloads the module (e.g. during --repeat runs).
if not _TEST262_HELPER_LOADED then
  _TEST262_HELPER_LOADED = true

  busted.describe("test262", function()
    local suites = engine.discover_suites()
    for _, suite in ipairs(suites) do
      -- Strip the "test/" prefix for cleaner display names.
      local label = suite:gsub("^test/", "")
      -- Derive #tags from the suite path for busted's --tags filtering.
      local tags = engine.path_to_tags(suite)
      -- Include #test262 on every describe so --tags=test262 runs everything.
      local full_label = label .. " #test262 " .. tags

      busted.describe(full_label, function()
        local tests = engine.discover_tests(suite)

        for _, test in ipairs(tests) do
          -- Each test is an `it` block so busted can report, filter, and
          -- count it individually.
          busted.it(test.rel, function()
            local status, detail = engine.run_single_test(test)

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
