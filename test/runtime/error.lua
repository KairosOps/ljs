local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq, assert_js = R.test, R.assert_eq, R.assert_js
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- Error constructor
-- ============================================================================

it("new Error sets message", function()
  local err = eval_js('new Error("boom")')
  assert_eq(err.message, "boom")
end)

it("new Error stringifies message", function()
  assert_eq(exec_js("return new Error(42).message === '42';"), true)
  assert_eq(exec_js("return new TypeError(true).message === 'true';"), true)
end)

it("new Error sets name", function()
  local err = eval_js('new Error("boom")')
  assert_eq(err.name, "Error")
end)

it("new Error without message", function()
  assert_eq(exec_js("return new Error().message === '';"), true)
  assert_eq(exec_js("return new Error().hasOwnProperty('message');"), false)
  assert_eq(exec_js("return new Error().name;"), "Error")
end)

it("Error.prototype.message is empty string", function()
  assert_js("Error.prototype.message", "")
end)

it("Error subclasses without message", function()
  assert_eq(exec_js("return new TypeError().message === '';"), true)
  assert_eq(exec_js("return new TypeError().hasOwnProperty('message');"), false)
  assert_eq(exec_js("return new RangeError().message === '';"), true)
  assert_eq(exec_js("return new RangeError().hasOwnProperty('message');"), false)
  assert_eq(exec_js("return new SyntaxError().message === '';"), true)
  assert_eq(exec_js("return new SyntaxError().hasOwnProperty('message');"), false)
  assert_eq(exec_js("return new ReferenceError().message === '';"), true)
  assert_eq(exec_js("return new ReferenceError().hasOwnProperty('message');"), false)
end)

it("NativeError prototypes have own message property", function()
  assert_eq(exec_js("return TypeError.prototype.hasOwnProperty('message');"), true)
  assert_eq(exec_js("return RangeError.prototype.hasOwnProperty('message');"), true)
  assert_eq(exec_js("return SyntaxError.prototype.hasOwnProperty('message');"), true)
  assert_eq(exec_js("return ReferenceError.prototype.hasOwnProperty('message');"), true)
  assert_eq(exec_js("return EvalError.prototype.hasOwnProperty('message');"), true)
  assert_eq(exec_js("return URIError.prototype.hasOwnProperty('message');"), true)
end)

it("EvalError and URIError exist and behave correctly", function()
  assert_eq(exec_js("return typeof EvalError === 'function';"), true)
  assert_eq(exec_js("return new EvalError('msg').message === 'msg';"), true)
  assert_eq(exec_js("return new EvalError().message === '';"), true)
  assert_eq(exec_js("return new EvalError() instanceof Error;"), true)
  assert_eq(exec_js("return new EvalError() instanceof EvalError;"), true)
  assert_eq(exec_js("return EvalError.prototype.name === 'EvalError';"), true)

  assert_eq(exec_js("return typeof URIError === 'function';"), true)
  assert_eq(exec_js("return new URIError('msg').message === 'msg';"), true)
  assert_eq(exec_js("return new URIError().message === '';"), true)
  assert_eq(exec_js("return new URIError() instanceof Error;"), true)
  assert_eq(exec_js("return new URIError() instanceof URIError;"), true)
  assert_eq(exec_js("return URIError.prototype.name === 'URIError';"), true)
end)

-- ============================================================================
-- Error.prototype.toString
-- ============================================================================

it("Error toString with message", function()
  assert_js('new Error("boom").toString()', "Error: boom")
end)

it("Error toString without message", function()
  assert_js("new Error().toString()", "Error")
end)

it("Error toString with empty message", function()
  assert_js('new Error("").toString()', "Error")
end)

it("TypeError toString with empty message", function()
  assert_js('new TypeError("").toString()', "TypeError")
end)

it("RangeError toString with empty message", function()
  assert_js('new RangeError("").toString()', "RangeError")
end)

it("Error toString with number message", function()
  assert_js("new Error(42).toString()", "Error: 42")
end)

-- ============================================================================
-- TypeError
-- ============================================================================

it("new TypeError sets message and name", function()
  local err = eval_js('new TypeError("bad type")')
  assert_eq(err.message, "bad type")
  assert_eq(err.name, "TypeError")
end)

it("TypeError toString", function()
  assert_js('new TypeError("bad type").toString()', "TypeError: bad type")
end)

-- ============================================================================
-- RangeError
-- ============================================================================

it("new RangeError sets message and name", function()
  local err = eval_js('new RangeError("out of range")')
  assert_eq(err.message, "out of range")
  assert_eq(err.name, "RangeError")
end)

it("RangeError toString", function()
  assert_js('new RangeError("out of range").toString()', "RangeError: out of range")
end)

-- ============================================================================
-- SyntaxError
-- ============================================================================

it("new SyntaxError sets message and name", function()
  local err = eval_js('new SyntaxError("bad syntax")')
  assert_eq(err.message, "bad syntax")
  assert_eq(err.name, "SyntaxError")
end)

it("SyntaxError toString", function()
  assert_js('new SyntaxError("bad syntax").toString()', "SyntaxError: bad syntax")
end)

-- ============================================================================
-- ReferenceError
-- ============================================================================

it("new ReferenceError sets message and name", function()
  local err = eval_js('new ReferenceError("not defined")')
  assert_eq(err.message, "not defined")
  assert_eq(err.name, "ReferenceError")
end)

it("ReferenceError toString", function()
  assert_js('new ReferenceError("not defined").toString()', "ReferenceError: not defined")
end)

-- ============================================================================
-- constructor
-- ============================================================================

it("Error.prototype.constructor is Error", function()
  assert_js("Error.prototype.constructor === Error", true)
end)

it("TypeError.prototype.constructor is TypeError", function()
  assert_js("TypeError.prototype.constructor === TypeError", true)
end)

it("RangeError.prototype.constructor is RangeError", function()
  assert_js("RangeError.prototype.constructor === RangeError", true)
end)

it("new TypeError().constructor is TypeError", function()
  assert_js("new TypeError().constructor === TypeError", true)
end)

it("new RangeError().constructor is RangeError", function()
  assert_js("new RangeError().constructor === RangeError", true)
end)

it("new SyntaxError().constructor is SyntaxError", function()
  assert_js("new SyntaxError().constructor === SyntaxError", true)
end)

it("new ReferenceError().constructor is ReferenceError", function()
  assert_js("new ReferenceError().constructor === ReferenceError", true)
end)

-- ============================================================================
-- instanceof
-- ============================================================================

it("TypeError instanceof TypeError", function()
  assert_js("new TypeError('x') instanceof TypeError", true)
end)

it("TypeError instanceof Error", function()
  assert_js("new TypeError('x') instanceof Error", true)
end)

it("Error not instanceof TypeError", function()
  assert_js("new Error('x') instanceof TypeError", false)
end)

it("RangeError instanceof Error", function()
  assert_js("new RangeError('x') instanceof Error", true)
end)

it("SyntaxError instanceof Error", function()
  assert_js("new SyntaxError('x') instanceof Error", true)
end)

it("ReferenceError instanceof Error", function()
  assert_js("new ReferenceError('x') instanceof Error", true)
end)

-- ============================================================================
-- Error.prototype.stack
-- ============================================================================

it("new Error().stack is a string", function()
  assert_eq(type(eval_js('new Error("boom").stack')), "string")
end)

it("new Error().stack starts with Error: message", function()
  local stack = eval_js('new Error("boom").stack')
  assert_eq(stack:sub(1, 10), "Error: boo")
end)

it("new Error().stack without message starts with Error", function()
  local stack = eval_js("new Error().stack")
  assert_eq(stack:sub(1, 5), "Error")
end)

it("new TypeError().stack starts with TypeError: message", function()
  local stack = eval_js('new TypeError("bad").stack')
  assert_eq(stack:sub(1, 14), "TypeError: bad")
end)

it("new RangeError().stack starts with RangeError: message", function()
  local stack = eval_js('new RangeError("out").stack')
  assert_eq(stack:sub(1, 15), "RangeError: out")
end)

it("stack contains at least one frame line", function()
  local stack = eval_js('new Error("x").stack')
  local _, count = stack:gsub("\n", "\n")
  assert_eq(count >= 1, true, "expected at least 2 lines in stack, got: " .. stack)
end)

it("Error.prototype.stack is undefined", function()
  assert_js("typeof Error.prototype.stack === 'undefined'", true)
end)
