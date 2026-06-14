-- Fixture: skip-bearing spec for golden capture (gtest handler, #1119).
--
-- NOT named *_spec.lua so `just test` ignores it. Includes one `pending` (SKIP
-- path) and one tagged pending (`see #977`) to exercise the tag-strip mask in
-- the golden-diff harness (the pre-existing divergence at function_name_spec.lua
-- :487 uses the same `#977` tag form). Keep structure stable: line numbers and
-- names are mirrored verbatim in the synthetic records.

describe("Sample Skip", function()
  it("passes normally", function()
    assert.are.equal(2, 2)
  end)
  pending("is skipped unconditionally")
  pending("documents a parser limitation, see #977")
end)
