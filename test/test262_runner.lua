#!/usr/bin/env lua
--[[
  test262_runner.lua — custom test262 runner with gtest output.

  Replaces busted as the test262 runner, eliminating per-test overhead
  (xpcall wrapping, mediator pub/sub, io_flush syscalls) while producing
  identical gtest-compatible output.

  ## Usage

      lua test/test262_runner.lua                          # Run all tests
      lua test/test262_runner.lua --filter=for-in          # Lua pattern match
      lua test/test262_runner.lua --tags=expressions,call   # AND logic
      lua test/test262_runner.lua --exclude-tags=switch     # Exclude
      lua test/test262_runner.lua --output=gtest            # Default format

  ## Exit Codes

      0 — all tests passed or were skipped
      1 — at least one test failed or errored
]]

local engine = require("test.test262.engine")

-- ===========================================================================
-- CLI Argument Parsing
-- ===========================================================================

local function parse_args(args)
  local opts = {
    filter = nil,
    tags = nil,
    exclude_tags = nil,
    output = "gtest",
  }
  for i = 1, #args do
    local a = args[i]
    local val
    local eq = a:find("=", 1, true)
    if eq then
      val = a:sub(eq + 1)
      a = a:sub(1, eq - 1)
    end

    if a == "--filter" then
      opts.filter = val or args[i + 1]
    elseif a == "--tags" then
      opts.tags = val or args[i + 1]
    elseif a == "--exclude-tags" then
      opts.exclude_tags = val or args[i + 1]
    elseif a == "--output" then
      opts.output = val or args[i + 1]
    end
  end
  return opts
end

-- Parse a comma-separated tag list into a set.
-- Returns nil if the input is nil or empty.
local function parse_tag_list(tag_str)
  if not tag_str or tag_str == "" then
    return nil
  end
  local tags = {}
  for tag in tag_str:gmatch("[^,]+") do
    tags[tag] = true
  end
  if next(tags) == nil then
    return nil
  end
  return tags
end

-- ===========================================================================
-- Tag Matching
-- ===========================================================================

-- Parse the #tag string from path_to_tags into a set.
-- Input: "#language #expressions #call"
-- Output: { language = true, expressions = true, call = true }
local function parse_tags_from_string(tag_str)
  local tags = {}
  for tag in tag_str:gmatch("#(%S+)") do
    tags[tag] = true
  end
  return tags
end

-- Check if all required tags are present (AND logic).
local function matches_tags(suite_tags, required_tags)
  for tag, _ in pairs(required_tags) do
    if not suite_tags[tag] then
      return false
    end
  end
  return true
end

-- Check if any excluded tag is present.
local function matches_any_tag(suite_tags, excluded_tags)
  for tag, _ in pairs(excluded_tags) do
    if suite_tags[tag] then
      return true
    end
  end
  return false
end

-- ===========================================================================
-- gtest Output
-- ===========================================================================

local function gtest_suite_header(suite_label, count)
  io.write(("[----------] %d tests from %s\n"):format(count, suite_label))
  io.flush()
end

local function gtest_suite_footer(suite_label, count, ms)
  io.write(("[----------] %d tests from %s (%d ms total)\n"):format(count, suite_label, ms))
  io.flush()
end

local function gtest_run(test_name)
  io.write(("[ RUN      ] %s\n"):format(test_name))
  io.flush()
end

local function gtest_ok(test_name, ms)
  io.write(("[       OK ] %s (%d ms)\n"):format(test_name, ms))
  io.flush()
end

local function gtest_skipped(test_name, ms)
  io.write(("[  SKIPPED ] %s (%d ms)\n"):format(test_name, ms))
  io.flush()
end

local function gtest_failed(test_name, ms)
  io.write(("[  FAILED  ] %s (%d ms)\n"):format(test_name, ms))
  io.flush()
end

local function gtest_error_detail(detail)
  io.write(detail .. "\n")
  io.flush()
end

-- ===========================================================================
-- Main
-- ===========================================================================

local opts = parse_args(arg)
local required_tags = parse_tag_list(opts.tags)
local excluded_tags = parse_tag_list(opts.exclude_tags)

-- Discover all suites.
local suites = engine.discover_suites()

-- Collect results for final summary.
local total_pass = 0
local total_skip = 0
local total_fail = 0
local total_error = 0
local failed_tests = {}
local error_tests = {}

-- Filter suites by tags.
local filtered_suites = {}
for _, suite in ipairs(suites) do
  local tags_str = engine.path_to_tags(suite)
  -- Always add #test262 to match busted behavior.
  local suite_tags = parse_tags_from_string(tags_str)
  suite_tags["test262"] = true

  if required_tags and not matches_tags(suite_tags, required_tags) then
    goto continue_suite
  end
  if excluded_tags and matches_any_tag(suite_tags, excluded_tags) then
    goto continue_suite
  end

  filtered_suites[#filtered_suites + 1] = suite
  ::continue_suite::
end

-- Count total tests for the header.
local total_test_count = 0
local suite_test_map = {}
for _, suite in ipairs(filtered_suites) do
  local tests = engine.discover_tests(suite)
  suite_test_map[suite] = tests

  for _, test in ipairs(tests) do
    -- Apply --filter to individual test names.
    if not opts.filter or test.rel:find(opts.filter) then
      total_test_count = total_test_count + 1
    end
  end
end

local suite_count = #filtered_suites

-- Print gtest header.
io.write(("[==========] Running %d tests from %d test suites.\n"):format(total_test_count, suite_count))
io.write("[----------] Global test environment set-up.\n")
io.flush()

-- Run tests suite by suite.
for _, suite in ipairs(filtered_suites) do
  local tests = suite_test_map[suite]
  local label = suite:gsub("^test/", "")

  -- Collect runnable tests for this suite (after filtering).
  local runnable = {}
  for _, test in ipairs(tests) do
    if not opts.filter or test.rel:find(opts.filter) then
      runnable[#runnable + 1] = test
    end
  end

  if #runnable == 0 then
    goto continue_suite_run
  end

  gtest_suite_header(label, #runnable)
  local suite_start = os.clock()

  for _, test in ipairs(runnable) do
    local test_name = label .. "/" .. test.rel
    gtest_run(test_name)

    local test_start = os.clock()
    local status, detail = engine.run_single_test(test)
    local elapsed_ms = math.floor((os.clock() - test_start) * 1000 + 0.5)

    if status == "pass" then
      total_pass = total_pass + 1
      gtest_ok(test_name, elapsed_ms)
    elseif status == "skip" then
      total_skip = total_skip + 1
      gtest_skipped(test_name, elapsed_ms)
    elseif status == "error" then
      total_error = total_error + 1
      gtest_failed(test_name, elapsed_ms)
      if detail then
        gtest_error_detail(detail)
      end
      error_tests[#error_tests + 1] = test_name
    else
      total_fail = total_fail + 1
      gtest_failed(test_name, elapsed_ms)
      if detail then
        gtest_error_detail(detail)
      end
      failed_tests[#failed_tests + 1] = test_name
    end
  end

  local suite_elapsed_ms = math.floor((os.clock() - suite_start) * 1000 + 0.5)
  gtest_suite_footer(label, #runnable, suite_elapsed_ms)

  ::continue_suite_run::
end

-- Final summary.
local total_ran = total_pass + total_skip + total_fail + total_error
io.write("[----------] Global test environment teardown.\n")
io.write(("[==========] %d tests ran.\n"):format(total_ran))
io.write(("[  PASSED  ] %d tests.\n"):format(total_pass))

if total_skip > 0 then
  io.write(("[  SKIPPED ] %d tests.\n"):format(total_skip))
end

local total_failed = total_fail + total_error
if total_failed > 0 then
  io.write(("[  FAILED  ] %d tests, listed below:\n"):format(total_failed))
  for _, name in ipairs(error_tests) do
    io.write(("[  FAILED  ] %s\n"):format(name))
  end
  for _, name in ipairs(failed_tests) do
    io.write(("[  FAILED  ] %s\n"):format(name))
  end
  io.write(("\n %d FAILED TESTS\n"):format(total_failed))
end

io.flush()

-- Exit code: 0 if all pass/skip, 1 if any fail/error.
if total_failed > 0 then
  os.exit(1)
end
