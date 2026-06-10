local H = require("test.helpers.transpile")
local run_js = H.run_js

describe("trailing comma in call arguments — transpile", function()
  it("foo(1,) transpiles and runs correctly", function()
    local output = run_js([[
      function foo(x) { return x * 2; }
      console.log(foo(1,));
    ]])
    assert.are.equal("2\n", output)
  end)

  it("foo(1, 2,) transpiles and runs correctly", function()
    local output = run_js([[
      function add(a, b) { return a + b; }
      console.log(add(1, 2,));
    ]])
    assert.are.equal("3\n", output)
  end)

  it("new Foo(42,) transpiles and runs correctly", function()
    local output = run_js([[
      function Foo(x) { this.val = x; }
      console.log(new Foo(42,).val);
    ]])
    assert.are.equal("42\n", output)
  end)

  it("optional chaining call with trailing comma transpiles", function()
    local output = run_js([[
      var obj = { fn: function(x) { return x + 1; } };
      console.log(obj?.fn(5,));
    ]])
    assert.are.equal("6\n", output)
  end)

  it("spread with trailing comma transpiles", function()
    local output = run_js([[
      function sum(a, b) { return a + b; }
      var args = [3, 4];
      console.log(sum(...args,));
    ]])
    assert.are.equal("7\n", output)
  end)
end)
