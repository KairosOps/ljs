local definition = require("runner.definition")
local executor = require("runner.executor")
local assert_mod = require("luassert")

-- Allowed keys on a result record (handoff §3 frozen schema, amended by #1119
-- to add `line` — used by the output handler's file:line field).
local ALLOWED_KEYS = {
  suite = true,
  file = true,
  describe_path = true,
  name = true,
  status = true,
  duration_ms = true,
  message = true,
  trace = true,
  line = true,
}

local function assert_no_extra_keys(rec)
  for k in pairs(rec) do
    assert.is_truthy(ALLOWED_KEYS[k], "unexpected record key: " .. tostring(k))
  end
end

describe("runner.executor", function()
  describe("failure-tagging helpers", function()
    it("FAILURE_MT is a table", function()
      assert.are.equal("table", type(executor.FAILURE_MT))
    end)

    it("tag_failure builds a value carrying FAILURE_MT", function()
      local e = executor.tag_failure("boom")
      assert.are.equal("table", type(e))
      assert.is_true(executor.is_failure(e))
      assert.are.equal("boom", e.message)
    end)

    it("is_failure rejects plain strings, nil, and foreign tables", function()
      assert.is_false(executor.is_failure("a string"))
      assert.is_false(executor.is_failure(nil))
      assert.is_false(executor.is_failure({ message = "x" }))
    end)

    it("is_failure accepts a tagged value's __tostring output", function()
      local e = executor.tag_failure("the message")
      assert.are.equal("the message", tostring(e))
    end)
  end)

  describe("skip-tagging helpers (#1126)", function()
    it("SKIP_MT is a table", function()
      assert.are.equal("table", type(executor.SKIP_MT))
    end)

    it("tag_skip builds a value carrying SKIP_MT", function()
      local e = executor.tag_skip("boom")
      assert.are.equal("table", type(e))
      assert.is_true(executor.is_skip(e))
      assert.are.equal("boom", e.message)
    end)

    it("is_skip rejects plain strings, nil, and foreign tables", function()
      assert.is_false(executor.is_skip("a string"))
      assert.is_false(executor.is_skip(nil))
      assert.is_false(executor.is_skip({ message = "x" }))
    end)

    it("is_skip REJECTS a tag_failure value (metatable distinctness)", function()
      local f = executor.tag_failure("a failure")
      local s = executor.tag_skip("a skip")
      assert.is_true(executor.is_failure(f))
      assert.is_false(executor.is_skip(f))
      assert.is_true(executor.is_skip(s))
      assert.is_false(executor.is_failure(s))
      assert.are.not_equal(executor.FAILURE_MT, executor.SKIP_MT)
    end)

    it("is_skip accepts a tagged value's __tostring output", function()
      local e = executor.tag_skip("the reason")
      assert.are.equal("the reason", tostring(e))
    end)
  end)

  describe("bind_assert", function()
    it("turns a luassert assertion failure into a tagged failure", function()
      executor.bind_assert(assert_mod)
      local ok, err = pcall(function()
        assert_mod.is_true(false)
      end)
      assert.is_false(ok)
      assert.is_true(executor.is_failure(err))
    end)

    it("leaves raw error() throwing strings", function()
      executor.bind_assert(assert_mod)
      local ok, err = pcall(function()
        error("raw boom")
      end)
      assert.is_false(ok)
      assert.are.equal("string", type(err))
      assert.is_false(executor.is_failure(err))
    end)

    it("is idempotent (re-binding does not break classification)", function()
      executor.bind_assert(assert_mod)
      executor.bind_assert(assert_mod)
      executor.bind_assert(assert_mod)
      local ok, err = pcall(function()
        assert_mod.are.equal(1, 2)
      end)
      assert.is_false(ok)
      assert.is_true(executor.is_failure(err))
    end)
  end)

  describe("make_worker_env", function()
    it("returns a table with describe/it/pending/assert bound", function()
      local env = executor.make_worker_env(definition, assert_mod)
      assert.are.equal("function", type(env.describe))
      assert.are.equal("function", type(env.it))
      assert.are.equal("function", type(env.pending))
      assert.are.equal("table", type(env.assert))
      assert.are.equal(definition.describe, env.describe)
      assert.are.equal(definition.it, env.it)
      assert.are.equal(definition.pending, env.pending)
    end)

    it("binds the assert module so a loaded chunk's assertions tag", function()
      local env = executor.make_worker_env(definition, assert_mod)
      local chunk = assert(load("assert.is_true(false)", "c", "t", env))
      local ok, err = pcall(chunk)
      assert.is_false(ok)
      assert.is_true(executor.is_failure(err))
    end)

    it("provides a _G fallback so loaded chunks can require stdlib (#1120)", function()
      local env = executor.make_worker_env(definition, assert_mod)
      local chunk = assert(load("return require('math')", "c", "t", env))
      local ok, math_mod = pcall(chunk)
      assert.is_true(ok, tostring(math_mod))
      assert.are.equal("table", type(math_mod))
      assert.are.equal("function", type(math_mod.floor))
    end)
  end)

  describe("run: classification", function()
    it("returns no records for an empty tree", function()
      local records = executor.run({}, { suite = "ljs", file = "f.lua" })
      assert.are.same({}, records)
    end)

    it("classifies a passing it as status=pass", function()
      local tree = definition.collect(function()
        definition.it("ok", function() end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(1, #records)
      local r = records[1]
      assert.are.equal("pass", r.status)
      assert.are.equal(nil, r.message)
      assert.are.equal(nil, r.trace)
      assert.are.equal("number", type(r.duration_ms))
      assert.is_true(r.duration_ms >= 0)
    end)

    it("classifies a luassert failure (via make_worker_env) as status=fail", function()
      local env = executor.make_worker_env(definition, assert_mod)
      local chunk = assert(load(
        [[
        describe("group", function()
          it("fails", function()
            assert.is_true(false)
          end)
        end)
      ]],
        "src",
        "t",
        env
      ))
      local tree = definition.collect(chunk)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(1, #records)
      local r = records[1]
      assert.are.equal("fail", r.status)
      assert.are.equal("string", type(r.message))
      assert.is_false(r.message:find("\n", 1, true) ~= nil, "message must be first line only")
      assert.are.equal("string", type(r.trace))
      assert.is_true(#r.trace > 0)
    end)

    it("classifies a raw error() as status=error", function()
      local tree = definition.collect(function()
        definition.it("boom", function()
          error("kaboom")
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(1, #records)
      local r = records[1]
      assert.are.equal("error", r.status)
      assert.are.equal("string", type(r.message))
      assert.is_truthy(r.message:find("kaboom"))
      assert.are.equal("string", type(r.trace))
    end)

    it("classifies a pending node as status=skip without running fn", function()
      local ran = false
      local tree = definition.collect(function()
        definition.pending("todo", function()
          ran = true
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(1, #records)
      local r = records[1]
      assert.are.equal("skip", r.status)
      assert.are.equal(0, r.duration_ms)
      assert.are.equal(nil, r.message)
      assert.are.equal(nil, r.trace)
      assert.is_false(ran)
    end)

    it("treats a body-less it as skip with message='no body'", function()
      local tree = definition.collect(function()
        definition.it("no body")
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(1, #records)
      local r = records[1]
      assert.are.equal("skip", r.status)
      assert.are.equal("no body", r.message)
      assert.are.equal(0, r.duration_ms)
    end)

    it("classifies a body-thrown tag_skip as status=skip with reason message (#1126)", function()
      local tree = definition.collect(function()
        definition.it("skip-body", function()
          error(executor.tag_skip("feature not supported"))
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(1, #records)
      local r = records[1]
      assert.are.equal("skip", r.status)
      assert.are.equal("feature not supported", r.message)
      assert.are.equal(nil, r.trace)
      assert.are.equal("number", type(r.duration_ms))
      assert.is_true(r.duration_ms >= 0)
    end)
  end)

  describe("run: message first-line extraction", function()
    it("keeps only the first line of a multi-line failure message", function()
      local tree = definition.collect(function()
        definition.it("multi", function()
          error(executor.tag_failure("line one\nline two\nline three"))
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal("line one", records[1].message)
    end)

    it("uses '(no message)' when the first line is empty", function()
      local tree = definition.collect(function()
        definition.it("empty", function()
          error(executor.tag_failure("\nsecond line"))
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal("(no message)", records[1].message)
    end)
  end)

  describe("run: describe_path", function()
    it("is empty for a top-level it", function()
      local tree = definition.collect(function()
        definition.it("top", function() end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.same({}, records[1].describe_path)
    end)

    it("accumulates ancestor describe names, excluding the it's own name", function()
      local tree = definition.collect(function()
        definition.describe("Utilities", function()
          definition.describe("escape_string", function()
            definition.it("plain text", function() end)
          end)
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(1, #records)
      local r = records[1]
      assert.are.same({ "Utilities", "escape_string" }, r.describe_path)
      assert.are.equal("plain text", r.name)
    end)
  end)

  describe("run: ordering", function()
    it("emits records in declaration / depth-first order", function()
      local tree = definition.collect(function()
        definition.describe("a", function()
          definition.it("a1", function() end)
          definition.describe("a-b", function()
            definition.it("a-b-1", function() end)
          end)
          definition.it("a2", function() end)
        end)
        definition.it("top", function() end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      local names = {}
      for _, r in ipairs(records) do
        table.insert(names, r.name)
      end
      assert.are.same({ "a1", "a-b-1", "a2", "top" }, names)
    end)
  end)

  describe("run: on_record callback (#1137)", function()
    it("invokes on_record once per leaf in declaration order", function()
      local tree = definition.collect(function()
        definition.describe("a", function()
          definition.it("a1", function() end)
          definition.describe("a-b", function()
            definition.it("a-b-1", function() end)
          end)
          definition.it("a2", function() end)
        end)
        definition.it("top", function() end)
      end)
      local seen = {}
      executor.run(tree, { suite = "ljs", file = "f.lua" }, function(rec)
        seen[#seen + 1] = rec.name
      end)
      assert.are.same({ "a1", "a-b-1", "a2", "top" }, seen)
    end)

    it("returns the same records list whether or not on_record is supplied", function()
      local tree = definition.collect(function()
        definition.it("x", function() end)
        definition.it("y", function() end)
      end)
      local ctx = { suite = "ljs", file = "f.lua" }
      local plain = executor.run(tree, ctx)
      local streamed = executor.run(tree, ctx, function() end)
      assert.are.equal(2, #plain)
      assert.are.equal(2, #streamed)
      for i = 1, 2 do
        assert.are.equal(plain[i].name, streamed[i].name)
        assert.are.equal(plain[i].status, streamed[i].status)
        assert.are.same(plain[i].describe_path, streamed[i].describe_path)
      end
    end)

    it("does not error when on_record is nil or omitted", function()
      local ctx = { suite = "ljs", file = "f.lua" }
      local t1 = definition.collect(function()
        definition.it("ok", function() end)
      end)
      local r1 = executor.run(t1, ctx, nil)
      assert.are.equal(1, #r1)
      local t2 = definition.collect(function()
        definition.it("ok", function() end)
      end)
      local r2 = executor.run(t2, ctx)
      assert.are.equal(1, #r2)
    end)

    it("passes the same record table to on_record that it returns", function()
      local captured
      local tree = definition.collect(function()
        definition.it("x", function() end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" }, function(rec)
        captured = rec
      end)
      assert.is_true(captured == records[1])
    end)
  end)

  describe("run: attribution from ctx", function()
    it("copies suite and file into every record", function()
      local tree = definition.collect(function()
        definition.describe("g", function()
          definition.it("x", function() end)
          definition.it("y", function() end)
        end)
      end)
      local records = executor.run(tree, { suite = "test262", file = "test/parser/x_spec.lua" })
      for _, r in ipairs(records) do
        assert.are.equal("test262", r.suite)
        assert.are.equal("test/parser/x_spec.lua", r.file)
      end
    end)
  end)

  describe("run: line attribution (#1119 amendment)", function()
    it("captures the it() call line in rec.line", function()
      local expected
      local tree = definition.collect(function()
        expected = debug.getinfo(1, "l").currentline + 1
        definition.it("top", function() end) -- captured line
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal("number", type(records[1].line))
      assert.are.equal(expected, records[1].line)
    end)

    it("captures the pending() call line in rec.line", function()
      local expected
      local tree = definition.collect(function()
        expected = debug.getinfo(1, "l").currentline + 1
        definition.pending("todo") -- captured line
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(expected, records[1].line)
    end)

    it("reflects the actual it() line, not the executor/definition internals", function()
      local first, second
      local tree = definition.collect(function()
        definition.describe("g", function()
          first = debug.getinfo(1, "l").currentline + 1
          definition.it("a", function() end) -- first
          second = debug.getinfo(1, "l").currentline + 1
          definition.it("b", function() end) -- second
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert.are.equal(first, records[1].line)
      assert.are.equal(second, records[2].line)
    end)
  end)

  describe("run: record schema", function()
    it("a pass record has exactly the allowed keys", function()
      local tree = definition.collect(function()
        definition.describe("g", function()
          definition.it("ok", function() end)
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert_no_extra_keys(records[1])
    end)

    it("a fail record has exactly the allowed keys", function()
      local tree = definition.collect(function()
        definition.it("f", function()
          error(executor.tag_failure("nope"))
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert_no_extra_keys(records[1])
    end)

    it("an error record has exactly the allowed keys", function()
      local tree = definition.collect(function()
        definition.it("e", function()
          error("boom")
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert_no_extra_keys(records[1])
    end)

    it("a skip record has exactly the allowed keys", function()
      local tree = definition.collect(function()
        definition.pending("sk")
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert_no_extra_keys(records[1])
    end)

    it("a body-signaled skip record has exactly the allowed keys (#1126)", function()
      local tree = definition.collect(function()
        definition.it("sk", function()
          error(executor.tag_skip("reason"))
        end)
      end)
      local records = executor.run(tree, { suite = "ljs", file = "f.lua" })
      assert_no_extra_keys(records[1])
    end)
  end)
end)
