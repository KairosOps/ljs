local H = require("test.helpers.transpile")
local run_js = H.run_js

describe("Issue 600 tests", function()
  it("for-in arguments should not enumerate length (#600)", function()
    local out = run_js([[
    function f() {
      for (var x in arguments) {
        if (x === "length") {
          console.log("FAIL");
          return;
        }
      }
      console.log("OK");
    }
    f(1, 2, 3);
  ]])
    assert.are.equal("OK\n", out)
  end)

  it("for-in arguments should not enumerate callee (#600)", function()
    local out = run_js([[
    function f() {
      for (var x in arguments) {
        if (x === "callee") {
          console.log("FAIL");
          return;
        }
      }
      console.log("OK");
    }
    f(1, 2, 3);
  ]])
    assert.are.equal("OK\n", out)
  end)

  it("Object.keys(arguments) should not include length or callee (#600)", function()
    local out = run_js([[
    function f() {
      console.log(Object.keys(arguments).join(","));
    }
    f(10, 20, 30);
  ]])
    assert.are.equal("0,1,2\n", out)
  end)

  it("arguments.length should still be readable (#600)", function()
    local out = run_js([[
    function f() {
      console.log(arguments.length);
    }
    f(1, 2, 3);
  ]])
    assert.are.equal("3\n", out)
  end)

  it("arguments.callee should still be readable (#600)", function()
    local out = run_js([[
    function f() {
      console.log(arguments.callee === f);
    }
    f(1, 2);
  ]])
    assert.are.equal("true\n", out)
  end)
end)
