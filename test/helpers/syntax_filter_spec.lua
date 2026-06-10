local syntax_filter = require("test.helpers.syntax_filter")

describe("syntax_filter", function()
  describe("should_skip_by_syntax", function()
    it("detects generator function* declaration", function()
      local skip, reason = syntax_filter.should_skip_by_syntax("function* foo() { yield 1; }")
      assert.is_true(skip)
      assert.are.equal("generator syntax (function*)", reason)
    end)

    it("detects generator function * with spaces", function()
      local skip, reason = syntax_filter.should_skip_by_syntax("function * foo() { yield 1; }")
      assert.is_true(skip)
      assert.are.equal("generator syntax (function*)", reason)
    end)

    it("detects async function declaration", function()
      local skip, reason =
        syntax_filter.should_skip_by_syntax("async function foo() { await bar(); }")
      assert.is_true(skip)
      assert.are.equal("async function syntax", reason)
    end)

    it("detects async generator function*", function()
      local skip, reason = syntax_filter.should_skip_by_syntax("async function* gen() { yield 1; }")
      assert.is_true(skip)
    end)

    it("does not flag normal function", function()
      local skip, reason = syntax_filter.should_skip_by_syntax("var x = function() { return 1; }")
      assert.is_false(skip)
      assert.is_nil(reason)
    end)

    it("does not flag plain source without unsupported syntax", function()
      local skip, reason = syntax_filter.should_skip_by_syntax("var x = 1 + 2; console.log(x);")
      assert.is_false(skip)
      assert.is_nil(reason)
    end)

    it("detects generator syntax inside frontmatter block", function()
      local source = "/*---\nfeatures: [hashbang]\n---*/\nfunction* gen() { yield 1; }"
      local skip, reason = syntax_filter.should_skip_by_syntax(source)
      assert.is_true(skip)
      assert.are.equal("generator syntax (function*)", reason)
    end)
  end)
end)
