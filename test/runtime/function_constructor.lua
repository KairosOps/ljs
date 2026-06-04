local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

test("Function constructor: body only returns value", function()
  assert_eq(eval_js([[Function("return 1")()]]), 1)
end)

test("Function constructor: single param", function()
  assert_eq(eval_js([[Function("a", "return a + 1")(2)]]), 3)
end)

test("Function constructor: comma-separated params in single arg", function()
  assert_eq(eval_js([[Function("a, b", "return a + b")(1, 2)]]), 3)
end)

test("Function constructor: multiple param args", function()
  assert_eq(eval_js([[Function("a", "b", "return a + b")(3, 4)]]), 7)
end)

test("Function constructor: new keyword", function()
  assert_eq(eval_js([[new Function("return 42")()]]), 42)
end)

test("Function constructor: no args returns undefined", function()
  assert_eq(exec_js([[return Function()() === undefined;]]), true)
end)

test("Function constructor: empty body returns undefined", function()
  assert_eq(exec_js([[return Function("")() === undefined;]]), true)
end)

test("Function constructor: Function.length is 1", function()
  assert_eq(eval_js([[Function.length]]), 1)
end)

test("Function constructor: typeof Function is function", function()
  assert_eq(eval_js([[typeof Function]]), "function")
end)

test("Function constructor: result is instanceof Function", function()
  assert_eq(eval_js([[Function("return 1") instanceof Function]]), true)
end)

test("Function constructor: result inherits Function.prototype methods", function()
  assert_eq(eval_js([[typeof Function("return 1").call]]), "function")
  assert_eq(eval_js([[typeof Function("return 1").apply]]), "function")
  assert_eq(eval_js([[typeof Function("return 1").bind]]), "function")
end)

test("Function constructor: SyntaxError on invalid body", function()
  local ok, _ = pcall(function()
    exec_js([[Function("return {")]])
  end)
  assert(not ok, "expected SyntaxError for invalid body")
end)

test("Function constructor: SyntaxError on invalid params", function()
  local ok, _ = pcall(function()
    exec_js([[Function("123bad", "return 1")]])
  end)
  assert(not ok, "expected SyntaxError for invalid params")
end)

test("Function constructor: runtime globals access in dynamic function", function()
  assert_eq(eval_js([[Function("return typeof parseInt")()]]), "function")
  assert_eq(eval_js([[Function("return typeof isNaN")()]]), "function")
  assert_eq(eval_js([[Function("return typeof NaN")()]]), "number")
end)

test("Function constructor: Function self-reference", function()
  assert_eq(eval_js([[Function("return typeof Function")()]]), "function")
end)

test("Function constructor: new with this", function()
  assert_eq(eval_js([[(new (Function("this.x = 1"))()).x]]), 1)
end)

test("Function constructor: Function.prototype.constructor === Function", function()
  assert_eq(eval_js([[Function.prototype.constructor === Function]]), true)
end)

test("Function constructor: SyntaxError on comment injection in params (/* */)", function()
  local ok, _ = pcall(function()
    exec_js([[Function("/*", "*/ ) {")]])
  end)
  assert(not ok, "expected SyntaxError for comment injection")
end)

test("Function constructor: SyntaxError on comment injection in params (*/ alone)", function()
  local ok, _ = pcall(function()
    exec_js([[Function("*/", "return 1")]])
  end)
  assert(not ok, "expected SyntaxError for comment injection")
end)

test("Function constructor: valid params and body still work after separate parse", function()
  assert_eq(eval_js([[Function("a, b", "return a + b")(1, 2)]]), 3)
end)

test("Function constructor: well-formed comments in params are allowed", function()
  assert_eq(eval_js([[Function("a, /* x */ b", "return a + b")(1, 2)]]), 3)
end)

test("Function constructor: well-formed comments in body are allowed", function()
  assert_eq(eval_js([[Function("a", "return a /* comment */ + 1")(5)]]), 6)
end)
