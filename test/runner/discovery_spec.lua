local suite_mod = require("runner.suite")
local discovery = require("runner.discovery")

-- Build a fake suite with a controlled discover output + tags_for.
local function fake_suite(name, items, tags_by_id)
  return {
    name = name,
    discover = function() return items end,
    register = function() end,
    tags_for = function(wi)
      return (tags_by_id and tags_by_id[wi.id]) or {}
    end,
  }
end

-- Convenience: build N work items with given tag sets.
-- spec = { { id = "a", tags = { A = true } }, ... }
local function work_items(spec)
  local out = {}
  for _, s in ipairs(spec) do
    out[#out + 1] = { suite = "fake", id = s.id, payload = s.id }
  end
  return out, (function()
    local m = {}
    for _, s in ipairs(spec) do m[s.id] = s.tags or {} end
    return m
  end)()
end

describe("runner.discovery", function()
  describe("collect: suite selection", function()
    it("collect({name}, {}) returns that suite's items in order", function()
      suite_mod.reset()
      local items, tags = work_items({
        { id = "a" }, { id = "b" }, { id = "c" },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, {})
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "a", "b", "c" }, ids)
    end)

    it("collect(nil, {}) returns items from all registered suites in order", function()
      suite_mod.reset()
      local items1 = { { suite = "fake1", id = "x1", payload = "x1" } }
      local items2 = { { suite = "fake2", id = "x2", payload = "x2" } }
      -- Register in a known order. all() yields built-ins first (lazy-loaded),
      -- then user-registered. To avoid pulling in real built-ins here we
      -- register stand-ins for "ljs"/"test262" too.
      suite_mod.register("ljs", fake_suite("ljs", {}, {}))
      suite_mod.register("test262", fake_suite("test262", {}, {}))
      suite_mod.register("fake1", fake_suite("fake1", items1, {}))
      suite_mod.register("fake2", fake_suite("fake2", items2, {}))
      local out = discovery.collect(nil, {})
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "x1", "x2" }, ids)
    end)

    it("collect({unknown}, {}) errors mentioning 'unknown suite'", function()
      suite_mod.reset()
      assert.has_error(function() discovery.collect({ "nope" }, {}) end,
        "runner.discovery: unknown suite nope")
    end)

    it("collect with empty suite_names returns all (default)", function()
      suite_mod.reset()
      suite_mod.register("ljs", fake_suite("ljs", {}, {}))
      suite_mod.register("test262", fake_suite("test262", {}, {}))
      suite_mod.register("only", fake_suite("only", {
        { suite = "only", id = "z", payload = "z" },
      }, {}))
      local out = discovery.collect({}, {})
      assert.are.equal(1, #out)
      assert.are.equal("z", out[1].id)
    end)
  end)

  describe("collect: tag include filter (--tags)", function()
    it("OR within a single group: keeps items with A OR B", function()
      suite_mod.reset()
      local items, tags = work_items({
        { id = "a", tags = { A = true } },
        { id = "b", tags = { B = true } },
        { id = "c", tags = { C = true } },
        { id = "d", tags = {} },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, { tags = { { "A", "B" } } })
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "a", "b" }, ids)
    end)

    it("AND across groups: keeps items with both A AND B", function()
      suite_mod.reset()
      local items, tags = work_items({
        { id = "a", tags = { A = true } },
        { id = "b", tags = { A = true, B = true } },
        { id = "c", tags = { B = true } },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, { tags = { { "A" }, { "B" } } })
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "b" }, ids)
    end)

    it("empty tags keeps everything", function()
      suite_mod.reset()
      local items, tags = work_items({ { id = "a" }, { id = "b" } })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, { tags = {} })
      assert.are.equal(2, #out)
    end)
  end)

  describe("collect: tag exclude filter (--exclude-tags)", function()
    it("OR within a single group: drops items with A OR B", function()
      suite_mod.reset()
      local items, tags = work_items({
        { id = "a", tags = { A = true } },
        { id = "b", tags = { B = true } },
        { id = "c", tags = { C = true } },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, { exclude_tags = { { "A", "B" } } })
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "c" }, ids)
    end)

    it("AND across groups (De Morgan): drops only items with BOTH A AND B", function()
      suite_mod.reset()
      local items, tags = work_items({
        { id = "a", tags = { A = true } },
        { id = "b", tags = { A = true, B = true } },
        { id = "c", tags = { B = true } },
        { id = "d", tags = {} },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, { exclude_tags = { { "A" }, { "B" } } })
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "a", "c", "d" }, ids)
    end)
  end)

  describe("collect: combined tag filters", function()
    it("tags={A} AND exclude_tags={B}: keeps items with A but not B", function()
      suite_mod.reset()
      local items, tags = work_items({
        { id = "a", tags = { A = true } },
        { id = "b", tags = { A = true, B = true } },
        { id = "c", tags = { B = true } },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, {
        tags = { { "A" } },
        exclude_tags = { { "B" } },
      })
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "a" }, ids)
    end)
  end)

  describe("collect: filter / filter_out (--filter / --filter_out)", function()
    it("filter keeps items whose id matches the Lua pattern", function()
      suite_mod.reset()
      local items, tags = work_items({
        { id = "test/parser_spec.lua" },
        { id = "test/codegen_spec.lua" },
        { id = "test/parser_helper.lua" },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, { filter = "parser" })
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "test/parser_spec.lua", "test/parser_helper.lua" }, ids)
    end)

    it("filter_out drops items whose id matches the Lua pattern", function()
      suite_mod.reset()
      local items, tags = work_items({
        { id = "test/parser_spec.lua" },
        { id = "test/codegen_spec.lua" },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, { filter_out = "codegen" })
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      assert.are.same({ "test/parser_spec.lua" }, ids)
    end)
  end)

  describe("collect: filter precedence", function()
    it("tags -> exclude_tags -> filter -> filter_out (applied in order)", function()
      suite_mod.reset()
      -- Items: a(A,keep) b(A,drop) c(B) d(none)
      -- tags={A}: keeps a, b (both have A); drops c, d.
      -- exclude_tags={drop}: drops b (has drop). keeps a.
      -- filter="a": keeps a (id contains 'a').
      -- filter_out="zzz": no effect.
      local items, tags = work_items({
        { id = "alpha", tags = { A = true, keep = true } },
        { id = "abravo", tags = { A = true, drop = true } },
        { id = "charlie", tags = { B = true } },
        { id = "delta", tags = {} },
      })
      suite_mod.register("fake", fake_suite("fake", items, tags))
      local out = discovery.collect({ "fake" }, {
        tags = { { "A" } },
        exclude_tags = { { "drop" } },
        filter = "a",
        filter_out = "zzz",
      })
      local ids = {}
      for _, wi in ipairs(out) do ids[#ids + 1] = wi.id end
      -- Both alpha and abravo contain 'a'; but abravo is excluded by tag 'drop'.
      assert.are.same({ "alpha" }, ids)
    end)
  end)

  describe("passes_filters (public helper)", function()
    -- The pure per-item predicate backing apply_filters, exposed so path-
    -- decidable suites (test262) can opt in to pre-read pruning (#1195).
    -- These specs pin the helper's contract directly; the collect-level
    -- precedence test above pins that apply_filters delegates to it.

    it("returns true when opts is nil", function()
      assert.is_true(discovery.passes_filters({ A = true }, "x", nil))
    end)

    it("returns true when opts is empty", function()
      assert.is_true(discovery.passes_filters({ A = true }, "x", {}))
    end)

    it("tag filter: keeps only items whose tags satisfy every group", function()
      assert.is_true(discovery.passes_filters({ A = true }, "x", { tags = { { "A" } } }))
      assert.is_false(discovery.passes_filters({ B = true }, "x", { tags = { { "A" } } }))
    end)

    it("exclude_tags filter: drops items whose tags hit every group", function()
      assert.is_false(discovery.passes_filters({ A = true }, "x", { exclude_tags = { { "A" } } }))
      assert.is_true(discovery.passes_filters({ B = true }, "x", { exclude_tags = { { "A" } } }))
    end)

    it("filter: keeps only items whose id matches the Lua pattern", function()
      assert.is_true(discovery.passes_filters({}, "alpha", { filter = "alph" }))
      assert.is_false(discovery.passes_filters({}, "beta", { filter = "alph" }))
    end)

    it("filter_out: drops items whose id matches the Lua pattern", function()
      assert.is_false(discovery.passes_filters({}, "alpha", { filter_out = "alph" }))
      assert.is_true(discovery.passes_filters({}, "beta", { filter_out = "alph" }))
    end)

    it("precedence: tags -> exclude_tags -> filter -> filter_out (matches apply_filters)", function()
      -- tags rejects before filter is consulted.
      assert.is_false(discovery.passes_filters(
        { B = true }, "alpha",
        { tags = { { "A" } }, filter = "alph" }
      ))
      -- exclude_tags rejects a tag-survivor before filter is consulted.
      assert.is_false(discovery.passes_filters(
        { A = true, drop = true }, "alpha",
        { tags = { { "A" } }, exclude_tags = { { "drop" } }, filter = "alph" }
      ))
      -- filter rejects a tag/exclude-survivor.
      assert.is_false(discovery.passes_filters(
        { A = true }, "beta",
        { tags = { { "A" } }, filter = "alph" }
      ))
      -- filter_out drops a filter survivor.
      assert.is_false(discovery.passes_filters(
        { A = true }, "alpha",
        { tags = { { "A" } }, filter = "alph", filter_out = "alpha" }
      ))
      -- all four pass.
      assert.is_true(discovery.passes_filters(
        { A = true, keep = true }, "alpha",
        { tags = { { "A" } }, exclude_tags = { { "drop" } }, filter = "alph", filter_out = "zzz" }
      ))
    end)
  end)

  describe("collect: shard slice", function()
    -- Lifted to a describe-local (replaces busted before_each): built once.
    local items = (function()
      local spec = {}
      for i = 1, 10 do spec[i] = { id = string.format("%02d", i) } end
      return work_items(spec)
    end)()

    it("shard_count=3 splits into 3 contiguous slices that reconstruct the list", function()
      suite_mod.reset()
      suite_mod.register("fake", fake_suite("fake", items, {}))
      local s1 = discovery.collect({ "fake" }, { shard_count = 3, shard_index = 1 })
      local s2 = discovery.collect({ "fake" }, { shard_count = 3, shard_index = 2 })
      local s3 = discovery.collect({ "fake" }, { shard_count = 3, shard_index = 3 })
      local function ids(slice)
        local out = {}
        for _, wi in ipairs(slice) do out[#out + 1] = wi.id end
        return out
      end
      -- Contiguous: ceil(10/3)=4 per shard → [1-4],[5-8],[9-10].
      assert.are.same({ "01", "02", "03", "04" }, ids(s1))
      assert.are.same({ "05", "06", "07", "08" }, ids(s2))
      assert.are.same({ "09", "10" }, ids(s3))
      -- Reconstruct.
      local all = {}
      for _, id in ipairs(ids(s1)) do all[#all + 1] = id end
      for _, id in ipairs(ids(s2)) do all[#all + 1] = id end
      for _, id in ipairs(ids(s3)) do all[#all + 1] = id end
      local expected = {}
      for i = 1, 10 do expected[i] = string.format("%02d", i) end
      assert.are.same(expected, all)
    end)

    it("shard_count=1 returns all", function()
      suite_mod.reset()
      suite_mod.register("fake", fake_suite("fake", items, {}))
      local out = discovery.collect({ "fake" }, { shard_count = 1, shard_index = 1 })
      assert.are.equal(10, #out)
    end)

    it("shard_count=nil returns all", function()
      suite_mod.reset()
      suite_mod.register("fake", fake_suite("fake", items, {}))
      local out = discovery.collect({ "fake" }, {})
      assert.are.equal(10, #out)
    end)

    it("shard_index=0 errors", function()
      suite_mod.reset()
      suite_mod.register("fake", fake_suite("fake", items, {}))
      assert.has_error(function()
        discovery.collect({ "fake" }, { shard_count = 3, shard_index = 0 })
      end)
    end)

    it("shard_index > shard_count errors", function()
      suite_mod.reset()
      suite_mod.register("fake", fake_suite("fake", items, {}))
      assert.has_error(function()
        discovery.collect({ "fake" }, { shard_count = 3, shard_index = 4 })
      end)
    end)
  end)

  describe("collect: integration with built-in ljs suite", function()
    it("collect({'ljs'}, {}) returns a non-empty, dynamically-sized list", function()
      suite_mod.reset()
      -- This pulls in the real ljs suite (lazy-load). Count is dynamic.
      local out = discovery.collect({ "ljs" }, {})
      assert.is_true(#out > 0)
      for _, wi in ipairs(out) do
        assert.are.equal("ljs", wi.suite)
        assert.is_truthy(wi.id:find("^test/"))
        assert.is_truthy(wi.id:match("_spec%.lua$"))
      end
    end)
  end)
end)
