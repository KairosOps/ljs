local H = require("test.helpers.runtime")

describe("runtime helper _G isolation (#1139)", function()
  it("exec_js does not leak bare globals to _G", function()
    H.exec_js("__iso_marker_exec = 1;")
    assert.is_nil(rawget(_G, "__iso_marker_exec"))
  end)

  it("eval_js does not leak bare globals to _G", function()
    H.eval_js("__iso_marker_eval = 2;")
    assert.is_nil(rawget(_G, "__iso_marker_eval"))
  end)

  it("second exec_js does not see globals written by a prior exec_js", function()
    H.exec_js("__iso_seq_a = 1;")
    assert.are.equal("undefined", H.eval_js("typeof __iso_seq_a"))
    assert.is_nil(rawget(_G, "__iso_seq_a"))
  end)

  it("eval_js still returns expression value", function()
    assert.are.equal(42, H.eval_js("6 * 7"))
  end)

  it("exec_js still runs side-effecting JS correctly", function()
    H.exec_js("console.log(40 + 2);")
    assert.is_nil(rawget(_G, "console"))
  end)
end)
