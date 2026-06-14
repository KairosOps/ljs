-- Tests for runner.output — output-handler registry + gtest formatter (#1119).
--
-- The gtest handler must be byte-compatible with real `busted --output=gtest`
-- (modulo the documented masks in the golden-diff harness). Format unit tests
-- use hand-crafted records and a buffer-collecting `write`; golden-diff tests
-- feed synthetic records that mirror test/runner/fixtures/sample_*.lua and diff
-- against captured `.gtest.golden` files.

local output = require("runner.output")

-- Buffer-collecting write + counting flush, injected via output.get opts.
local function make_buf_io()
  local buf = {}
  return {
    write = function(s)
      buf[#buf + 1] = s
    end,
    flush = function() end,
    collect = function()
      return table.concat(buf)
    end,
    raw = buf,
  }
end

local function make_counting_flush()
  local n = 0
  return {
    write = function() end,
    flush = function()
      n = n + 1
    end,
    count = function()
      return n
    end,
  }
end

describe("runner.output registry", function()
  it("get('gtest') returns a handler with the 4 callbacks", function()
    local h = output.get("gtest", { write = function() end, flush = function() end })
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_start))
    assert.are.equal("function", type(h.test_end))
    assert.are.equal("function", type(h.suite_end))
  end)

  it("get() with no args defaults to gtest", function()
    local h = output.get(nil, { write = function() end, flush = function() end })
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_end))
  end)

  it("get() with truly no arguments defaults to gtest", function()
    local h = output.get()
    assert.are.equal("function", type(h.suite_start))
    assert.are.equal("function", type(h.test_end))
  end)

  it("get('bogus') raises an error mentioning the handler name and 'gtest'", function()
    local ok, err = pcall(function()
      output.get("bogus", { write = function() end, flush = function() end })
    end)
    assert.is_false(ok)
    assert.is_truthy(tostring(err):find("gtest", 1, true), "error should mention gtest: " .. tostring(err))
    assert.is_truthy(tostring(err):find("bogus", 1, true), "error should mention the bad name: " .. tostring(err))
  end)
end)
