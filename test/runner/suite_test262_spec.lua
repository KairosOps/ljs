local definition = require("runner.definition")
local executor = require("runner.executor")
local assert_mod = require("luassert")
local lfs = require("lfs")

-- The test262 suite uses a factory pattern (make_suite) so tests can inject a
-- fake engine/filter/frontmatter without touching package.loaded.

-- Fake engine: discover_suites returns the suite dirs in sorted order; each
-- discover_tests returns the test records. `should_skip` is frontmatter-driven
-- (tests stamp _skip on the parsed meta). `run_single_test` is keyed by payload
-- path (the work-item payload carries path/rel only — no _status — so the fake
-- must look up the outcome by path).
local function make_fake_engine(suite_to_tests)
  local by_path = {}
  for _, tests in pairs(suite_to_tests) do
    for _, t in ipairs(tests) do
      by_path[t.path] = t
    end
  end
  return {
    discover_suites = function()
      local out = {}
      for suite in pairs(suite_to_tests) do
        out[#out + 1] = suite
      end
      table.sort(out)
      return out
    end,
    discover_tests = function(suite)
      return suite_to_tests[suite]
    end,
    should_skip = function(meta)
      return meta._skip == true
    end,
    run_single_test = function(payload)
      local t = by_path[payload.path]
      return t._status, t._detail
    end,
    path_to_tags = function(parent)
      -- Mirror engine.lua: each path segment becomes a #tag, leading "test" dropped.
      local segs = {}
      for seg in parent:gmatch("[^/]+") do
        if seg ~= "test" then
          segs[#segs + 1] = "#" .. seg
        end
      end
      return table.concat(segs, " ")
    end,
  }
end

-- Fake frontmatter parser: parses a `_skip: true` line from the source so tests
-- can drive frontmatter-driven skipping via file contents.
local FakeFM = {
  parse = function(source)
    return { _skip = source:find("_skip:%s*true") ~= nil }
  end,
}

-- Fake syntax filter: skips when source contains "SYNTAXSKIP".
local FakeFilter = {
  should_skip_by_syntax = function(source)
    return source:find("SYNTAXSKIP") ~= nil
  end,
}

-- Build a tmp file tree matching `suite_to_tests` shape:
--   suite_to_tests = { ["test/dir1"] = { {rel="test/dir1/a.js", _status=...}, ... } }
-- Each test's `path` is a tmp file written with `content`; `rel` is the test262-style
-- relative path. Returns the populated suite_to_tests table + a cleanup fn.
local function make_tmp_files(spec)
  -- spec = { { suite = "test/dir1", name = "a.js", status = "pass", detail = nil, content = "..." }, ... }
  local tmpdir = os.tmpname()
  os.remove(tmpdir)
  lfs.mkdir(tmpdir)
  local suite_to_tests = {}
  for _, t in ipairs(spec) do
    suite_to_tests[t.suite] = suite_to_tests[t.suite] or {}
    local path = tmpdir .. "/" .. (t.suite:gsub("/", "_")) .. "_" .. t.name
    local f = assert(io.open(path, "w"))
    f:write(t.content or "")
    f:close()
    suite_to_tests[t.suite][#suite_to_tests[t.suite] + 1] = {
      path = path,
      rel = t.suite .. "/" .. t.name,
      _status = t.status,
      _detail = t.detail,
    }
  end
  local function cleanup()
    for _, tests in pairs(suite_to_tests) do
      for _, t in ipairs(tests) do
        os.remove(t.path)
      end
    end
    lfs.rmdir(tmpdir)
  end
  return suite_to_tests, cleanup
end

local function run_register(suite_mod, work_item)
  definition.reset()
  local env = executor.make_worker_env(definition, assert_mod)
  local tree = definition.collect(function()
    suite_mod.register(work_item, env)
  end)
  return executor.run(tree, { suite = "test262", file = work_item.payload.rel })
end

-- Inlined cleanup wrapper (replaces busted finally): always run `cleanup`, then
-- rethrow any error from `body` so cleanup-on-failure semantics are preserved.
local function with_cleanup(cleanup, body)
  local ok, err = pcall(body)
  cleanup()
  if not ok then
    error(err)
  end
end

describe("runner.suite.test262", function()
  describe("factory + default instance", function()
    it("module is the default make_suite() instance and exposes make_suite", function()
      local m = require("runner.suite.test262")
      assert.are.equal("test262", m.name)
      assert.are.equal("function", type(m.make_suite))
      assert.are.equal("function", type(m.discover))
      assert.are.equal("function", type(m.register))
      assert.are.equal("function", type(m.tags_for))
    end)

    it("make_suite returns an independent suite with the test262 interface", function()
      local m = require("runner.suite.test262").make_suite({
        engine = make_fake_engine({}),
        syntax_filter = FakeFilter,
        frontmatter = FakeFM,
      })
      assert.are.equal("test262", m.name)
      assert.are.equal("function", type(m.discover))
      assert.are.equal("function", type(m.register))
      assert.are.equal("function", type(m.tags_for))
    end)
  end)

  describe("discover", function()
    it("walks every suite and emits one work item per test", function()
      local suite_to_tests, cleanup = make_tmp_files({
        { suite = "test/dir1", name = "a.js", status = "pass" },
        { suite = "test/dir1", name = "b.js", status = "pass" },
        { suite = "test/dir2", name = "a.js", status = "pass" },
        { suite = "test/dir2", name = "b.js", status = "pass" },
      })
      with_cleanup(cleanup, function()
        local m = require("runner.suite.test262").make_suite({
          engine = make_fake_engine(suite_to_tests),
          syntax_filter = FakeFilter,
          frontmatter = FakeFM,
        })
        local items = m.discover({})
        assert.are.equal(4, #items)
        for _, wi in ipairs(items) do
          assert.are.equal("test262", wi.suite)
          assert.are.equal("string", type(wi.id))
          assert.are.equal("table", type(wi.payload))
          assert.are.equal("string", type(wi.payload.path))
          assert.are.equal("string", type(wi.payload.rel))
          assert.are.equal(wi.id, wi.payload.rel)
        end
      end)
    end)

    it("drops frontmatter-skipped tests (_skip: true)", function()
      local suite_to_tests, cleanup = make_tmp_files({
        { suite = "test/dir1", name = "keep.js", status = "pass", content = "" },
        { suite = "test/dir1", name = "skip.js", status = "pass", content = "_skip: true" },
      })
      with_cleanup(cleanup, function()
        local m = require("runner.suite.test262").make_suite({
          engine = make_fake_engine(suite_to_tests),
          syntax_filter = FakeFilter,
          frontmatter = FakeFM,
        })
        local items = m.discover({})
        assert.are.equal(1, #items)
        assert.is_truthy(items[1].id:find("keep.js"))
      end)
    end)

    it("drops syntax-skipped tests (SYNTAXSKIP)", function()
      local suite_to_tests, cleanup = make_tmp_files({
        { suite = "test/dir1", name = "keep.js", status = "pass", content = "" },
        {
          suite = "test/dir1",
          name = "synskip.js",
          status = "pass",
          content = "function* gen(){} SYNTAXSKIP",
        },
      })
      with_cleanup(cleanup, function()
        local m = require("runner.suite.test262").make_suite({
          engine = make_fake_engine(suite_to_tests),
          syntax_filter = FakeFilter,
          frontmatter = FakeFM,
        })
        local items = m.discover({})
        assert.are.equal(1, #items)
        assert.is_truthy(items[1].id:find("keep.js"))
      end)
    end)
  end)

  describe("discover: tag/filter pre-filter (#1195)", function()
    -- Counting frontmatter: wraps FakeFM, increments a counter per parse.
    -- frontmatter.parse is called exactly once per file actually read in
    -- test262.discover (it sits inside the io.open block), so parse_count
    -- == files_read. This is the precise signal that path-decidable filters
    -- are applied BEFORE the file is opened.
    local function counting_fm()
      local count = 0
      local fm = {
        parse = function(source)
          count = count + 1
          return FakeFM.parse(source)
        end,
      }
      return fm, function()
        return count
      end
    end

    -- Standard 4-file setup across 2 suites: test/dir1/{a,b}.js,
    -- test/dir2/{a,b}.js. All pass (no frontmatter/syntax skip). dir1 files
    -- carry tag "dir1", dir2 carry "dir2" (path-derived via
    -- make_fake_engine.path_to_tags, mirroring engine.lua).
    local function make_4file_suite()
      local suite_to_tests, cleanup = make_tmp_files({
        { suite = "test/dir1", name = "a.js", status = "pass", content = "" },
        { suite = "test/dir1", name = "b.js", status = "pass", content = "" },
        { suite = "test/dir2", name = "a.js", status = "pass", content = "" },
        { suite = "test/dir2", name = "b.js", status = "pass", content = "" },
      })
      local fm, parse_count = counting_fm()
      local m = require("runner.suite.test262").make_suite({
        engine = make_fake_engine(suite_to_tests),
        syntax_filter = FakeFilter,
        frontmatter = fm,
      })
      return m, parse_count, cleanup
    end

    local function sorted_ids(items)
      local out = {}
      for _, wi in ipairs(items) do
        out[#out + 1] = wi.id
      end
      table.sort(out)
      return out
    end

    it("tag non-match skips the file read (only matching files read)", function()
      local m, parse_count, cleanup = make_4file_suite()
      with_cleanup(cleanup, function()
        local items = m.discover({ tags = { { "dir1" } } })
        assert.are.same({ "test/dir1/a.js", "test/dir1/b.js" }, sorted_ids(items))
        assert.are.equal(2, parse_count())
      end)
    end)

    it("tag match reads the matching files", function()
      local m, parse_count, cleanup = make_4file_suite()
      with_cleanup(cleanup, function()
        local items = m.discover({ tags = { { "dir2" } } })
        assert.are.same({ "test/dir2/a.js", "test/dir2/b.js" }, sorted_ids(items))
        assert.are.equal(2, parse_count())
      end)
    end)

    it("exclude-tags skips the file read (excluded files not read)", function()
      local m, parse_count, cleanup = make_4file_suite()
      with_cleanup(cleanup, function()
        local items = m.discover({ exclude_tags = { { "dir1" } } })
        assert.are.same({ "test/dir2/a.js", "test/dir2/b.js" }, sorted_ids(items))
        assert.are.equal(2, parse_count())
      end)
    end)

    it("path-based --filter skips the file read", function()
      local m, parse_count, cleanup = make_4file_suite()
      with_cleanup(cleanup, function()
        local items = m.discover({ filter = "dir1" })
        assert.are.same({ "test/dir1/a.js", "test/dir1/b.js" }, sorted_ids(items))
        assert.are.equal(2, parse_count())
      end)
    end)

    it("path-based --filter-out skips the file read", function()
      local m, parse_count, cleanup = make_4file_suite()
      with_cleanup(cleanup, function()
        local items = m.discover({ filter_out = "dir1" })
        assert.are.same({ "test/dir2/a.js", "test/dir2/b.js" }, sorted_ids(items))
        assert.are.equal(2, parse_count())
      end)
    end)

    it("no-filter baseline reads every file", function()
      local m, parse_count, cleanup = make_4file_suite()
      with_cleanup(cleanup, function()
        local items = m.discover({})
        assert.are.equal(4, #items)
        assert.are.equal(4, parse_count())
      end)
    end)

    it("combined tag AND filter: both predicates applied before the read", function()
      local m, parse_count, cleanup = make_4file_suite()
      with_cleanup(cleanup, function()
        local items = m.discover({ tags = { { "dir1" } }, filter = "a.js" })
        assert.are.same({ "test/dir1/a.js" }, sorted_ids(items))
        assert.are.equal(1, parse_count())
      end)
    end)
  end)

  describe("register: status mapping", function()
    local function make_single(status, detail)
      local suite_to_tests, cleanup = make_tmp_files({
        { suite = "test/dir1", name = "x.js", status = status, detail = detail, content = "" },
      })
      local m = require("runner.suite.test262").make_suite({
        engine = make_fake_engine(suite_to_tests),
        syntax_filter = FakeFilter,
        frontmatter = FakeFM,
      })
      local items = m.discover({})
      return m, items[1], cleanup
    end

    it("maps engine 'pass' to status=pass", function()
      local m, wi, cleanup = make_single("pass")
      with_cleanup(cleanup, function()
        local records = run_register(m, wi)
        assert.are.equal(1, #records)
        assert.are.equal("pass", records[1].status)
        assert.are.equal(nil, records[1].message)
      end)
    end)

    it("maps engine 'fail' to status=fail via executor.tag_failure", function()
      local m, wi, cleanup = make_single("fail", "expected 5 but got 4")
      with_cleanup(cleanup, function()
        local records = run_register(m, wi)
        assert.are.equal(1, #records)
        assert.are.equal("fail", records[1].status)
        assert.is_truthy(records[1].message:find("expected 5"))
      end)
    end)

    it("maps engine 'error' to status=error (raw error, NOT tag_failure)", function()
      local m, wi, cleanup = make_single("error", "transpile crashed: boom")
      with_cleanup(cleanup, function()
        local records = run_register(m, wi)
        assert.are.equal(1, #records)
        assert.are.equal("error", records[1].status)
        assert.is_truthy(records[1].message:find("transpile crashed"))
      end)
    end)

    -- #1126: a body-signaled skip via executor.tag_skip classifies as
    -- status="skip" (was status="error" while the executor had no skip
    -- sentinel). See runner/suite/test262.lua header for the mapping.
    it("maps engine 'skip' to status=skip via executor.tag_skip (#1126)", function()
      local m, wi, cleanup = make_single("skip", "feature not supported")
      with_cleanup(cleanup, function()
        local records = run_register(m, wi)
        assert.are.equal(1, #records)
        assert.are.equal("skip", records[1].status)
        assert.is_truthy(records[1].message:find("feature not supported"))
      end)
    end)
  end)

  describe("register: describe_path wrapping", function()
    it("wraps the it in describe('test262') -> describe(suite_label)", function()
      local suite_to_tests, cleanup = make_tmp_files({
        { suite = "test/dir1", name = "x.js", status = "pass", content = "" },
      })
      with_cleanup(cleanup, function()
        local m = require("runner.suite.test262").make_suite({
          engine = make_fake_engine(suite_to_tests),
          syntax_filter = FakeFilter,
          frontmatter = FakeFM,
        })
        local wi = m.discover({})[1]
        local records = run_register(m, wi)
        assert.are.equal(1, #records)
        assert.are.same({ "test262", "dir1" }, records[1].describe_path)
        -- name is the test rel (the it's own name).
        assert.are.equal("test/dir1/x.js", records[1].name)
      end)
    end)
  end)

  describe("tags_for", function()
    it("returns synthetic test262 tag + path-derived tags", function()
      local m = require("runner.suite.test262").make_suite({
        engine = make_fake_engine({}),
        syntax_filter = FakeFilter,
        frontmatter = FakeFM,
      })
      local wi = { payload = { rel = "test/language/expressions/call/x.js" } }
      local tags = m.tags_for(wi)
      assert.is_true(tags.test262)
      assert.is_true(tags.language)
      assert.is_true(tags.expressions)
      assert.is_true(tags.call)
      assert.is_nil(tags.test)
      assert.is_nil(tags.x_js)
    end)
  end)

  describe("registry lazy-load", function()
    it("get('test262') returns a suite with name=='test262'", function()
      local suite_mod = require("runner.suite")
      suite_mod.reset()
      local s = suite_mod.get("test262")
      assert.are.equal("test262", s.name)
    end)
  end)
end)
