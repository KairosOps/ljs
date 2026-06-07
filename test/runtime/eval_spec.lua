local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

it("typeof eval is 'function'", function()
  assert.are.equal("function", eval_js("typeof eval"))
end)

it("eval('1 + 2') returns 3", function()
  assert.are.equal(3, eval_js("eval('1 + 2')"))
end)

it("eval(42) returns 42 (non-string passthrough)", function()
  assert.are.equal(42, eval_js("eval(42)"))
end)

it("eval(undefined) returns undefined", function()
  local result = eval_js("eval(undefined)")
  assert.are.equal(true, eval_js("eval(undefined) === undefined"))
end)

it("eval(null) returns null", function()
  assert.are.equal(true, eval_js("eval(null) === null"))
end)

it("eval('hello') returns 'hello'", function()
  assert.are.equal("hello", eval_js("eval(\"'hello'\")"))
end)

it("eval('var x = 5; x * 2') returns 10", function()
  assert.are.equal(10, eval_js("eval('var x = 5; x * 2')"))
end)

it("eval with syntax error throws SyntaxError", function()
  local ok, err = pcall(eval_js, 'eval("syntax { error")')
  assert.are.equal(false, ok)
  assert.are.equal("SyntaxError", err.name)
end)

it("eval can access global Math", function()
  assert.are.equal(3, eval_js("eval('Math.floor(3.7)')"))
end)
