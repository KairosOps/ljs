-- Fixture: fail+error-bearing spec for golden capture (gtest handler, #1119).
--
-- NOT named *_spec.lua so `just test` ignores it. Exercises the full summary
-- block: PASSED + SKIPPED list + FAILED list + ERROR list + the three trailing
-- footers (incl. the `<E> <ERROR|ERRORS>` footer with NO status keyword). Also
-- drives the fail-message location-prefix mask (luassert failure carries a
-- `file:line:` prefix in busted that our table-binding drops) and the error
-- path (raw error() stays a string, prefix retained on both sides). Keep
-- structure stable: line numbers, names, and messages are mirrored verbatim in
-- the synthetic records.

describe("Sample Fail", function()
  it("passes", function()
    assert.are.equal(1, 1)
  end)
  it("fails an assertion", function()
    assert.are.equal(4, 5)
  end)
  it("errors out", function()
    error("kaboom")
  end)
  pending("is skipped")
end)
