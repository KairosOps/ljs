local H = require("test.helpers.transpile")

describe("transpile helper _G isolation (#1136)", function()
  it("run_js does not leak bare globals to _G", function()
    H.run_js("__iso_marker_run = 1;")
    assert.is_nil(rawget(_G, "__iso_marker_run"))
  end)

  it("eval_js does not leak bare globals to _G", function()
    H.eval_js("__iso_marker_eval = 2;")
    assert.is_nil(rawget(_G, "__iso_marker_eval"))
  end)

  it("second run_js does not see globals written by a prior run_js", function()
    H.run_js("__iso_seq_a = 1;")
    H.run_js("__iso_seq_b = __iso_seq_a + 1;")
    assert.is_nil(rawget(_G, "__iso_seq_a"))
    assert.is_nil(rawget(_G, "__iso_seq_b"))
  end)

  it("non-leaky run_js still produces correct output", function()
    local out = H.run_js("console.log(40 + 2);")
    assert.are.equal("42", (out:gsub("%s+$", "")))
  end)

  it("eval_js still returns expression value", function()
    assert.are.equal(42, H.eval_js("6 * 7"))
  end)
end)
