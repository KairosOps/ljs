-- Fixture: all-passing spec for golden capture (gtest handler, #1119).
--
-- NOT named *_spec.lua so `just test`'s default glob ignores it; busted runs it
-- only when invoked explicitly (`busted --output=gtest <this file>`) to capture
-- the .gtest.golden. The golden-diff test in output_spec.lua feeds synthetic
-- records that MIRROR this file through our handler and diffs against the golden
-- (with documented masks applied). Keep the structure stable: line numbers and
-- names are mirrored verbatim in the synthetic records.

describe("Sample Pass", function()
  it("passes a basic equality", function()
    assert.are.equal(1, 1)
  end)
  describe("nested group", function()
    it("also passes", function()
      assert.is_true(true)
    end)
  end)
end)
