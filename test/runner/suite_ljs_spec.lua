local lfs = require("lfs")
local ljs_suite = require("runner.suite.ljs")
local definition = require("runner.definition")
local executor = require("runner.executor")
local assert_mod = require("luassert")

-- Independent walk of `test/` for *_spec.lua, to compare against the suite's
-- discover() without trusting the implementation.
local function collect_expected(root, pattern)
  root = root or "test"
  pattern = pattern or "_spec%.lua$"
  local out = {}
  local function walk(dir, prefix)
    for entry in lfs.dir(dir) do
      if entry ~= "." and entry ~= ".." then
        local full = dir .. "/" .. entry
        local repo_rel = prefix .. "/" .. entry
        local attrs = lfs.attributes(full)
        if attrs then
          if attrs.mode == "directory" then
            walk(full, repo_rel)
          elseif attrs.mode == "file" and repo_rel:match(pattern) then
            out[#out + 1] = repo_rel
          end
        end
      end
    end
  end
  walk(root, root)
  return out
end

-- Stable sort of an array of strings.
local function sorted(t)
  table.sort(t)
  return t
end

describe("runner.suite.ljs", function()
  describe("interface", function()
    it("has the required Suite interface fields", function()
      assert.are.equal("ljs", ljs_suite.name)
      assert.are.equal("function", type(ljs_suite.discover))
      assert.are.equal("function", type(ljs_suite.register))
      assert.are.equal("function", type(ljs_suite.tags_for))
    end)
  end)

  describe("discover", function()
    it("returns a non-empty array of work items with the frozen shape", function()
      local items = ljs_suite.discover({})
      assert.is_true(#items > 0)
      for _, wi in ipairs(items) do
        assert.are.equal("ljs", wi.suite)
        assert.is_truthy(wi.id:match("_spec%.lua$"), "id must end in _spec.lua: " .. wi.id)
        assert.are.equal("string", type(wi.payload))
        assert.are.equal(wi.id, wi.payload)
      end
    end)

    it("count matches an independent lfs walk of test/ (DYNAMIC — not hardcoded)", function()
      local expected = collect_expected("test", "_spec%.lua$")
      local items = ljs_suite.discover({})
      assert.are.equal(#expected, #items, "discover count drifted from filesystem")
    end)

    it("ids are repo-root-relative (start with 'test/')", function()
      local items = ljs_suite.discover({})
      for _, wi in ipairs(items) do
        assert.is_truthy(wi.id:find("^test/"), "id should be repo-relative: " .. wi.id)
      end
    end)

    it("ids exactly match the independent walk (set equality)", function()
      local expected = sorted(collect_expected("test", "_spec%.lua$"))
      local got = {}
      for _, wi in ipairs(ljs_suite.discover({})) do got[#got + 1] = wi.id end
      got = sorted(got)
      assert.are.same(expected, got)
    end)

    it("ljs_root narrows the discovery root", function()
      local expected = collect_expected("test/runner", "_spec%.lua$")
      local items = ljs_suite.discover({ ljs_root = "test/runner" })
      assert.are.equal(#expected, #items)
      for _, wi in ipairs(items) do
        assert.is_truthy(wi.id:find("^test/runner/"), "id under test/runner: " .. wi.id)
      end
    end)

    it("ljs_pattern narrows the file pattern", function()
      local expected = collect_expected("test", "parser")
      local items = ljs_suite.discover({ ljs_pattern = "parser" })
      assert.are.equal(#expected, #items)
      for _, wi in ipairs(items) do
        assert.is_truthy(wi.id:find("parser"), "id contains 'parser': " .. wi.id)
      end
    end)

    it("a nonexistent ljs_root returns an empty array (no error)", function()
      local items = ljs_suite.discover({ ljs_root = "does/not/exist" })
      assert.are.same({}, items)
    end)
  end)

  describe("register", function()
    -- Inlined per-test tmpdir lifecycle (replaces busted before_each/after_each).
    local function with_tmpdir(body)
      local dir = os.tmpname()
      os.remove(dir)
      lfs.mkdir(dir)
      local ok, err = pcall(body, dir)
      if lfs.attributes(dir) then
        for f in lfs.dir(dir) do
          if f ~= "." and f ~= ".." then
            os.remove(dir .. "/" .. f)
          end
        end
        lfs.rmdir(dir)
      end
      if not ok then error(err) end
    end

    local function write_spec(tmpdir, name, body)
      local path = tmpdir .. "/" .. name
      local f = assert(io.open(path, "w"))
      f:write(body)
      f:close()
      return path
    end

    local function run_register(work_item)
      local env = executor.make_worker_env(definition, assert_mod)
      local tree = definition.collect(function()
        ljs_suite.register(work_item, env)
      end)
      return executor.run(tree, { suite = "ljs", file = work_item.payload })
    end

    it("loads a spec file and attaches its top-level describe/it to the tree", function()
      with_tmpdir(function(tmpdir)
        definition.reset()
        local path = write_spec(tmpdir, "ok_spec.lua", [[
          describe("group", function()
            it("passes", function() end)
            it("fails", function() assert.is_true(false) end)
          end)
        ]])
        local records = run_register({ suite = "ljs", id = path, payload = path })
        assert.are.equal(2, #records)
        assert.are.equal("pass", records[1].status)
        assert.are.equal("fail", records[2].status)
        assert.are.same({ "group" }, records[1].describe_path)
      end)
    end)

    it("a loadfile failure surfaces as a single synthetic error it named 'load'", function()
      with_tmpdir(function(tmpdir)
        definition.reset()
        local path = write_spec(tmpdir, "broken_spec.lua", "this is not valid lua ((((")
        local records = run_register({ suite = "ljs", id = path, payload = path })
        assert.are.equal(1, #records)
        local r = records[1]
        assert.are.equal("error", r.status)
        assert.is_truthy(r.name:find("load"), "name should be the synthetic 'load' it: " .. r.name)
        assert.is_truthy(r.message:find("loadfile"), "message should mention loadfile: " .. tostring(r.message))
      end)
    end)
  end)

  describe("tags_for", function()
    it("returns an empty set for any work item", function()
      local tags = ljs_suite.tags_for({ suite = "ljs", id = "test/parser_spec.lua", payload = "test/parser_spec.lua" })
      assert.are.same({}, tags)
    end)
  end)

  describe("registry lazy-load", function()
    it("get('ljs') returns a suite with name=='ljs'", function()
      local suite_mod = require("runner.suite")
      suite_mod.reset()
      local s = suite_mod.get("ljs")
      assert.are.equal("ljs", s.name)
    end)
  end)
end)
