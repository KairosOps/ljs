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
--   error → error(detail)  raw                   (status="error")
--   skip  → error(detail)                        (status="error" — see note)
--
-- The fail/error distinction (D10) is preserved via executor.tag_failure (fail)
-- vs raw error() (error). The skip case is DEFENSIVE — discovery already drops
-- frontmatter/syntax-skipped tests, so engine.run_single_test should not return
-- "skip" post-discovery. The runner's executor has no body-signaled skip
-- mechanism (only node.skip set at registration via pending(), which can't be
-- used from inside a body since the definition scope stack is empty during
-- execution). Rather than give register a test-execution side effect (pre-run,
-- which would violate the two-phase model and surprise #1121 dry-run/list mode),
-- we surface the unexpected skip as status=error so it is visible. Follow-up
-- issue: teach executor to recognize a skip sentinel thrown from a body.

local default_executor = require("runner.executor")

local function make_suite(opts)
  opts = opts or {}
  local engine = opts.engine or require("test.test262.engine")
  local syntax_filter = opts.syntax_filter or require("test.helpers.syntax_filter")
  local frontmatter = opts.frontmatter or require("test.test262.frontmatter")
  local executor = opts.executor or default_executor

  local M = { name = "test262" }

  --- Discover runnable test262 tests. Walks engine.discover_suites /
  --- discover_tests, reads each test file once, parses frontmatter, and applies
  --- engine.should_skip + syntax_filter.should_skip_by_syntax (#970: skipped
  --- tests never become work items). Mirrors the ~5-line skip check in
  --- engine.lua's run_single_test using public APIs only — engine.lua is
  --- UNCHANGED (issue constraint: "do not rewrite").
   --@param _opts (table|nil) ignored by this suite
   --@return table array of work items
  function M.discover(_opts)
    local items = {}
    for _, suite_path in ipairs(engine.discover_suites()) do
      for _, test in ipairs(engine.discover_tests(suite_path)) do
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
    return items
  end

  --- Derive the inner describe label from a test rel: parent dir with leading
  --- "test/" stripped (e.g. "test/language/expressions/call/foo.js" →
  --- "language/expressions/call"). Mirrors test262_runner.lua's label.
  local function suite_label_for(rel)
    local parent = rel:match("^(.+)/[^/]+$") or rel
    return parent:gsub("^test/", "")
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
          else -- "error" OR "skip" (defensive). The executor has no body-signaled
            -- skip mechanism, so a defensive skip surfaces as status=error to
            -- remain visible. See module header for the full rationale.
            error(detail or status or "error")
          end
        end)
      end)
    end)
  end

  --- Tags for a test262 work item: synthetic "test262" + path-derived segments
  --- (engine.path_to_tags), parsed into a set. Caller (discovery) uses this for
  --- --tags / --exclude-tags filtering at discovery time.
   --@param work_item (table) { payload = { rel } }
   --@return table { [tag] = true, ... }
  function M.tags_for(work_item)
    local parent = suite_label_for(work_item.payload.rel)
    local tags = { test262 = true }
    for tag in engine.path_to_tags(parent):gmatch("#(%S+)") do
      tags[tag] = true
    end
    return tags
  end

  return M
end

-- Default module instance: real deps. Only loaded when something calls
-- runner.suite.get("test262") (lazy-load isolates the registry core).
local M = make_suite()
M.make_suite = make_suite
return M
