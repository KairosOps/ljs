local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

it("Function constructor: body only returns value", function()
  assert.are.equal(1, eval_js([[Function("return 1")()]]))
end)

it("Function constructor: single param", function()
  assert.are.equal(3, eval_js([[Function("a", "return a + 1")(2)]]))
end)

it("Function constructor: comma-separated params in single arg", function()
  assert.are.equal(3, eval_js([[Function("a, b", "return a + b")(1, 2)]]))
end)

it("Function constructor: multiple param args", function()
  assert.are.equal(7, eval_js([[Function("a", "b", "return a + b")(3, 4)]]))
end)

it("Function constructor: new keyword", function()
  assert.are.equal(42, eval_js([[new Function("return 42")()]]))
end)

it("Function constructor: no args returns undefined", function()
  assert.are.equal(true, exec_js([[return Function()() === undefined;]]))
end)

it("Function constructor: empty body returns undefined", function()
  assert.are.equal(true, exec_js([[return Function("")() === undefined;]]))
end)

it("Function constructor: Function.length is 1", function()
  assert.are.equal(1, eval_js([[Function.length]]))
end)

it("Function constructor: typeof Function is function", function()
  assert.are.equal("function", eval_js([[typeof Function]]))
end)

it("Function constructor: result is instanceof Function", function()
  assert.are.equal(true, eval_js([[Function("return 1") instanceof Function]]))
end)

it("Function constructor: result inherits Function.prototype methods", function()
  assert.are.equal("function", eval_js([[typeof Function("return 1").call]]))
  assert.are.equal("function", eval_js([[typeof Function("return 1").apply]]))
  assert.are.equal("function", eval_js([[typeof Function("return 1").bind]]))
end)

it("Function constructor: SyntaxError on invalid body", function()
  local ok, _ = pcall(function()
    exec_js([[Function("return {")]])
  end)
  assert(not ok, "expected SyntaxError for invalid body")
end)

it("Function constructor: SyntaxError on invalid params", function()
  local ok, _ = pcall(function()
    exec_js([[Function("123bad", "return 1")]])
  end)
  assert(not ok, "expected SyntaxError for invalid params")
end)

it("Function constructor: runtime globals access in dynamic function", function()
  assert.are.equal("function", eval_js([[Function("return typeof parseInt")()]]))
  assert.are.equal("function", eval_js([[Function("return typeof isNaN")()]]))
  assert.are.equal("number", eval_js([[Function("return typeof NaN")()]]))
end)

it("Function constructor: Function self-reference", function()
  assert.are.equal("function", eval_js([[Function("return typeof Function")()]]))
end)

it("Function constructor: new with this", function()
  assert.are.equal(1, eval_js([[(new (Function("this.x = 1"))()).x]]))
end)

it("Function constructor: Function.prototype.constructor === Function", function()
  assert.are.equal(true, eval_js([[Function.prototype.constructor === Function]]))
end)

it("Function constructor: SyntaxError on comment injection in params (/* */)", function()
  local ok, _ = pcall(function()
    exec_js([[Function("/*", "*/ ) {")]])
  end)
  assert(not ok, "expected SyntaxError for comment injection")
end)

it("Function constructor: SyntaxError on comment injection in params (*/ alone)", function()
  local ok, _ = pcall(function()
    exec_js([[Function("*/", "return 1")]])
  end)
  assert(not ok, "expected SyntaxError for comment injection")
end)

it("Function constructor: valid params and body still work after separate parse", function()
  assert.are.equal(3, eval_js([[Function("a, b", "return a + b")(1, 2)]]))
end)

it("Function constructor: well-formed comments in params are allowed", function()
  assert.are.equal(3, eval_js([[Function("a, /* x */ b", "return a + b")(1, 2)]]))
end)

it("Function constructor: well-formed comments in body are allowed", function()
  assert.are.equal(6, eval_js([[Function("a", "return a /* comment */ + 1")(5)]]))
end)

describe("Function constructor transpiler errors are proper Error objects (#900)", function()
  it("new Function('let x; let x;') throws SyntaxError object", function()
    local ok, err = pcall(eval_js, 'new Function("let x; let x;")')
    assert(not ok, "expected error from duplicate let in Function constructor")
    assert(type(err) == "table", "expected error object, got: " .. type(err))
    assert(err.name == "SyntaxError", "expected SyntaxError, got: " .. tostring(err.name))
  end)

  it("caught Function constructor error is instanceof SyntaxError", function()
    local result = exec_js([[
      try { new Function("let x; let x;") } catch(e) { return e instanceof SyntaxError; }
    ]])
    assert.are.equal(true, result)
  end)

  it("caught Function constructor error typeof is 'object'", function()
    local result = exec_js([[
      try { new Function("let x; let x;") } catch(e) { return typeof e; }
    ]])
    assert.are.equal("object", result)
  end)
end)
