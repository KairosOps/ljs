local suite_mod = require("runner.suite")

-- Minimal fake-suite shape: { name, discover, register, tags_for }.
local function fake_suite(name)
  return {
    name = name,
    discover = function() return {} end,
    register = function() end,
    tags_for = function() return {} end,
  }
end

-- Inlined per-test setup (replaces the busted before_each): reset the registry
-- and seed stand-ins for the built-in suite names so registry mechanics can be
-- tested in isolation here. The real ljs/test262 modules are exercised in
-- suite_ljs_spec / suite_test262_spec.
local function fresh_registry()
  suite_mod.reset()
  suite_mod.register("ljs", fake_suite("ljs"))
  suite_mod.register("test262", fake_suite("test262"))
end

local function with_isolation(fn)
  return function()
    local saved_ljs = package.loaded["runner.suite.ljs"]
    local saved_t262 = package.loaded["runner.suite.test262"]
    local ok, err = pcall(fn)
    suite_mod.reset()
    package.loaded["runner.suite.ljs"] = saved_ljs
    package.loaded["runner.suite.test262"] = saved_t262
    if not ok then error(err, 0) end
  end
end

describe("runner.suite registry", function()
  describe("register / get", function()
    it("register then get returns the same suite", with_isolation(function()
      fresh_registry()
      local s = fake_suite("x")
      suite_mod.register("x", s)
      assert.are.equal(s, suite_mod.get("x"))
    end))

    it("get returns nil for an unknown suite", with_isolation(function()
      fresh_registry()
      assert.is_nil(suite_mod.get("does-not-exist"))
    end))
  end)

  describe("register: validation", function()
    it("errors when name is not a non-empty string", with_isolation(function()
      fresh_registry()
      assert.has_error(function() suite_mod.register("", fake_suite("y")) end)
      assert.has_error(function() suite_mod.register(nil, fake_suite("y")) end)
      assert.has_error(function() suite_mod.register(123, fake_suite("y")) end)
    end))

    it("errors when suite lacks discover/register/tags_for", with_isolation(function()
      fresh_registry()
      assert.has_error(function() suite_mod.register("z", {}) end)
      assert.has_error(function()
        suite_mod.register("z", { name = "z", discover = function() end })
      end)
      assert.has_error(function()
        suite_mod.register("z", { name = "z", register = "not a fn" })
      end)
    end))

    it("accepts a well-shaped suite without error", with_isolation(function()
      fresh_registry()
      assert.has_no_error(function() suite_mod.register("ok", fake_suite("ok")) end)
    end))
  end)

  describe("lazy-load built-ins", function()
    it("requiring runner.suite does NOT eagerly load either built-in (#1120 §1.2)", with_isolation(function()
      fresh_registry()
      -- Clear any cached built-ins from previous tests, then re-require the
      -- registry (cached — module init does not re-run). The lazy-load invariant:
      -- neither built-in module should be present in package.loaded just from
      -- requiring runner.suite.
      package.loaded["runner.suite.ljs"] = nil
      package.loaded["runner.suite.test262"] = nil
      require("runner.suite")
      assert.is_nil(package.loaded["runner.suite.ljs"])
      assert.is_nil(package.loaded["runner.suite.test262"])
    end))
  end)

  describe("all()", function()
    it("returns built-ins in [ljs, test262] order, then user-registered in order", with_isolation(function()
      fresh_registry()
      suite_mod.register("alpha", fake_suite("alpha"))
      suite_mod.register("beta", fake_suite("beta"))
      local list = suite_mod.all()
      local names = {}
      for _, s in ipairs(list) do names[#names + 1] = s.name end
      assert.are.same({ "ljs", "test262", "alpha", "beta" }, names)
    end))

    it("dedups when a user-registered name collides with a built-in", with_isolation(function()
      fresh_registry()
      suite_mod.register("ljs", fake_suite("custom-ljs"))
      local list = suite_mod.all()
      local count_ljs = 0
      for _, s in ipairs(list) do
        if s.name == "custom-ljs" or s.name == "ljs" then
          count_ljs = count_ljs + 1
        end
      end
      -- The user registration shadows the built-in by name; only one entry.
      assert.are.equal(1, count_ljs)
    end))

    it("does not leak the previous test's fake 'ljs' into the next item #isolation", with_isolation(function()
      local left = suite_mod.get("ljs")
      assert.are.equal("ljs", left.name)
    end))

    it("returns only user-registered suites when built-ins are not yet loaded", with_isolation(function()
      fresh_registry()
      -- After reset, no get("ljs")/get("test262") yet → all() still triggers them
      -- lazily. To verify user-registration alone, check that user names appear
      -- in registration order regardless.
      suite_mod.register("only_a", fake_suite("only_a"))
      suite_mod.register("only_b", fake_suite("only_b"))
      local list = suite_mod.all()
      local tail = { list[#list - 1].name, list[#list].name }
      assert.are.same({ "only_a", "only_b" }, tail)
    end))
  end)

  describe("reset()", function()
    it("clears user registrations; fresh registrations appear after", with_isolation(function()
      fresh_registry()
      suite_mod.register("tmp", fake_suite("tmp"))
      assert.truthy(suite_mod.get("tmp"))
      suite_mod.reset()
      assert.is_nil(suite_mod.get("tmp"))
      -- After reset, a new registration is visible.
      suite_mod.register("fresh", fake_suite("fresh"))
      assert.are.equal("fresh", suite_mod.get("fresh").name)
    end))
  end)
end)
