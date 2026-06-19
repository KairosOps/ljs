-- runner.suite.test262 — test262 suite, a thin adapter over test/test262/engine.lua.
--
-- This is the SINGLE SEAM where runner code imports ljs transitively:
-- engine.lua → test.helpers.test262_transpile → ljs.transpile. The runner core
-- (definition/executor/output/discovery/suite-init/suite-ljs) stays ljs-free;
-- only this module pulls in engine.lua, and only via the registry's lazy get().
--
-- Factory pattern (D4): `make_suite(opts)` lets tests inject a fake engine /
-- syntax_filter / frontmatter / executor without package.loaded manipulation.
-- The default module instance = make_suite() with real deps; `runner.suite.get
-- ("test262")` returns it. `.make_suite` is attached for tests.
--
-- Work item shape (FROZEN, plain-serializable per #1117 Decision 2):
--   { suite = "test262",
--     id      = "test/language/expressions/call/foo.js",        -- engine test.rel
--     payload = { path = "<abs>", rel = "test/.../foo.js" } }
--
-- register wraps each work item in two describes ("test262" → suite_label) so
-- the result record's describe_path is {"test262", suite_label} (D11). Engine's
-- status is mapped faithfully:
--   pass  → normal return                        (status="pass")
--   fail  → error(executor.tag_failure(detail))  (status="fail")
--   skip  → error(executor.tag_skip(detail))     (status="skip")
--   error → error(detail)  raw                   (status="error")
--
-- The fail/error distinction (D10) is preserved via executor.tag_failure (fail)
-- vs raw error() (error). The skip case is DEFENSIVE — discovery already drops
-- frontmatter/syntax-skipped tests, so engine.run_single_test should not return
-- "skip" post-discovery — but is now classified correctly as status="skip" via
-- the executor's body-signaled skip sentinel (#1126: SKIP_MT, the symmetric
-- mirror of FAILURE_MT), rather than surfaced as a status=error deviation. If a
-- skip does leak through, its record carries the reason as `message` (the
-- output handler renders `message` for skip → no rendering impact) and
-- `trace=nil`, aiding diagnosis.
--
-- discover(opts) path-based pre-filter (#1195): test262 tags are PURELY
-- path-derived (tags_for_rel → suite_label_for + engine.path_to_tags) and the
-- work-item id IS the rel, so --tags/--exclude-tags/--filter/--filter-out are
-- all decidable WITHOUT opening a file. discover() calls
-- runner.discovery.passes_filters(tags_for_rel(rel), rel, opts) BEFORE io.open
-- and skips non-matching paths entirely. This is an OPT-IN optimization: the
-- central apply_filters in runner.discovery.collect re-applies on the result,
-- so collect() stays byte-identical for any flag combination (a buggy pre-
-- filter can only over-read, never under-read). tags_for delegates to the same
-- tags_for_rel so the path-derived tag set cannot drift between the two.

local default_executor = require("runner.executor")
local discovery = require("runner.discovery")

local function make_suite(opts)
  opts = opts or {}
  local engine = opts.engine or require("test.test262.engine")
  local syntax_filter = opts.syntax_filter or require("test.helpers.syntax_filter")
  local frontmatter = opts.frontmatter or require("test.test262.frontmatter")
  local executor = opts.executor or default_executor

  local M = { name = "test262" }

  --- Derive the inner describe label from a test rel: parent dir with leading
  --- "test/" stripped (e.g. "test/language/expressions/call/foo.js" →
  --- "language/expressions/call").
  local function suite_label_for(rel)
    local parent = rel:match("^(.+)/[^/]+$") or rel
    return parent:gsub("^test/", "")
  end

  --- Tags for a test262 path (rel). Pure function of the path — no file read.
  --- Synthetic "test262" + path-derived segments via engine.path_to_tags.
  --- Shared by discover (path-decidable pre-filter) and tags_for so the two
  --- cannot drift.
  local function tags_for_rel(rel)
    local parent = suite_label_for(rel)
    local tags = { test262 = true }
    for tag in engine.path_to_tags(parent):gmatch("#(%S+)") do
      tags[tag] = true
    end
    return tags
  end

  --- Discover runnable test262 tests. Walks engine.discover_suites /
  --- discover_tests. When `opts` carries a path-decidable filter (--tags,
  --- --exclude-tags, --filter, --filter-out), the filter is applied to the
  --- path-derived tags + rel BEFORE the file is opened (#1195) — non-matching
  --- paths skip io.open + frontmatter.parse + syntax_filter entirely. The
  --- cross-cutting apply_filters in runner.discovery.collect runs again
  --- centrally on the result as a safety fallback (a no-op for test262 items
  --- pre-filtered here: the pre-filter can only over-read, never under-read).
  --- After the read, engine.should_skip + syntax_filter.should_skip_by_syntax
  --- still drop frontmatter/syntax-skipped tests (#970).
   --@param opts (table|nil) { tags, exclude_tags, filter, filter_out, ... }
   --@return table array of work items
  function M.discover(opts)
    opts = opts or {}
    local items = {}
    for _, suite_path in ipairs(engine.discover_suites()) do
      for _, test in ipairs(engine.discover_tests(suite_path)) do
        local tags = tags_for_rel(test.rel)
        if discovery.passes_filters(tags, test.rel, opts) then
          local f = io.open(test.path, "r")
          if f then
            local source = f:read("*a")
            f:close()
            local meta = frontmatter.parse(source)
            local skip_fm = engine.should_skip(meta)
            local skip_syntax = syntax_filter.should_skip_by_syntax(source)
            if not (skip_fm or skip_syntax) then
              items[#items + 1] = {
                suite = "test262",
                id = test.rel,
                payload = { path = test.path, rel = test.rel },
              }
            end
          end
        end
      end
    end
    return items
  end

  --- Register a single test262 test as describe("test262") →
  --- describe(suite_label) → it(rel, body). The body runs engine.run_single_test
  --- and maps its status to the result-record status enum.
   --@param work_item (table) { payload = { path, rel } }
   --@param env (table) worker env from executor.make_worker_env
  function M.register(work_item, env)
    local payload = work_item.payload
    local suite_label = suite_label_for(payload.rel)

    env.describe("test262", function()
      env.describe(suite_label, function()
        env.it(payload.rel, function()
          local status, detail = engine.run_single_test(payload)
          if status == "pass" then
            return
          elseif status == "fail" then
            error(executor.tag_failure(detail or "fail"))
          elseif status == "skip" then
            error(executor.tag_skip(detail or "skipped by feature/flag"))
          else -- "error"
            error(detail or status or "error")
          end
        end)
      end)
    end)
  end

  --- Tags for a test262 work item: synthetic "test262" + path-derived segments
  --- (engine.path_to_tags), parsed into a set. Caller (discovery) uses this for
  --- --tags / --exclude-tags filtering at discovery time. Delegates to
  --- tags_for_rel so the path-derived tag set is identical to the one used for
  --- the discover-time pre-filter (#1195).
   --@param work_item (table) { payload = { rel } }
   --@return table { [tag] = true, ... }
  function M.tags_for(work_item)
    return tags_for_rel(work_item.payload.rel)
  end

  return M
end

-- Default module instance: real deps. Only loaded when something calls
-- runner.suite.get("test262") (lazy-load isolates the registry core).
local M = make_suite()
M.make_suite = make_suite
return M
