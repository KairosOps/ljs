local H = require("test.helpers.transpile")
local R = require("test.helpers.runtime")
local run_js = H.run_js
local eval_js = R.eval_js
local exec_js = R.exec_js

describe("Function Length tests", function()
  it("function expression: zero params has .length 0", function()
    assert.are.equal(0, eval_js([[(function() {}).length]]))
  end)

  it("function expression: one param has .length 1", function()
    assert.are.equal(1, eval_js([[(function(a) {}).length]]))
  end)

  it("function expression: three params has .length 3", function()
    assert.are.equal(3, eval_js([[(function(a, b, c) {}).length]]))
  end)

  it("Function.prototype.length is 0", function()
    assert.are.equal(0, eval_js([[Function.prototype.length]]))
  end)

  it("function declaration has .length", function()
    local out = run_js([[
    function foo(x, y) {}
    console.log(foo.length);
  ]])
    assert.are.equal("2\n", out)
  end)

  it("default parameters: only params before first default count", function()
    assert.are.equal(1, eval_js([[(function(a, b = 1) {}).length]]))
  end)

  it("rest parameter does not count toward .length", function()
    assert.are.equal(0, eval_js([[(function(...args) {}).length]]))
  end)

  it("arrow function: zero params has .length 0", function()
    assert.are.equal(0, eval_js([[(() => {}).length]]))
  end)

  it("arrow function: two params has .length 2", function()
    assert.are.equal(2, eval_js([[( (a, b) => {} ).length]]))
  end)

  it("bind: bound function .length is max(target.length - boundArgs, 0)", function()
    assert.are.equal(2, eval_js([[(function(a, b, c) {}).bind(null, 1).length]]))
  end)

  it("Function.prototype.length is non-writable", function()
    exec_js([[Function.prototype.length = 99;]])
    assert.are.equal(0, eval_js([[Function.prototype.length]]))
  end)

  it("function .length is non-writable", function()
    assert.are.equal(
      2,
      eval_js([[(function() { var f = function(a, b) {}; f.length = 99; return f.length; })()]])
    )
  end)
end)
