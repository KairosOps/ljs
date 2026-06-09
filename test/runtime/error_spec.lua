local R = require("test.helpers.runtime")
local eval_js, exec_js, assert_js = R.eval_js, R.exec_js, R.assert_js

-- ============================================================================
-- Error constructor
-- ============================================================================

it("new Error sets message", function()
  local err = eval_js('new Error("boom")')
  assert.are.equal("boom", err.message)
end)

it("new Error stringifies message", function()
  assert.are.equal(true, exec_js("return new Error(42).message === '42';"))
  assert.are.equal(true, exec_js("return new TypeError(true).message === 'true';"))
end)

it("new Error sets name", function()
  local err = eval_js('new Error("boom")')
  assert.are.equal("Error", err.name)
end)

it("new Error without message", function()
  assert.are.equal(true, exec_js("return new Error().message === '';"))
  assert.are.equal(false, exec_js("return new Error().hasOwnProperty('message');"))
  assert.are.equal("Error", exec_js("return new Error().name;"))
end)

it("Error.prototype.message is empty string", function()
  assert_js("Error.prototype.message", "")
end)

it("Error subclasses without message", function()
  assert.are.equal(true, exec_js("return new TypeError().message === '';"))
  assert.are.equal(false, exec_js("return new TypeError().hasOwnProperty('message');"))
  assert.are.equal(true, exec_js("return new RangeError().message === '';"))
  assert.are.equal(false, exec_js("return new RangeError().hasOwnProperty('message');"))
  assert.are.equal(true, exec_js("return new SyntaxError().message === '';"))
  assert.are.equal(false, exec_js("return new SyntaxError().hasOwnProperty('message');"))
  assert.are.equal(true, exec_js("return new ReferenceError().message === '';"))
  assert.are.equal(false, exec_js("return new ReferenceError().hasOwnProperty('message');"))
end)

it("NativeError prototypes have own message property", function()
  assert.are.equal(true, exec_js("return TypeError.prototype.hasOwnProperty('message');"))
  assert.are.equal(true, exec_js("return RangeError.prototype.hasOwnProperty('message');"))
  assert.are.equal(true, exec_js("return SyntaxError.prototype.hasOwnProperty('message');"))
  assert.are.equal(true, exec_js("return ReferenceError.prototype.hasOwnProperty('message');"))
  assert.are.equal(true, exec_js("return EvalError.prototype.hasOwnProperty('message');"))
  assert.are.equal(true, exec_js("return URIError.prototype.hasOwnProperty('message');"))
end)

it("EvalError and URIError exist and behave correctly", function()
  assert.are.equal(true, exec_js("return typeof EvalError === 'function';"))
  assert.are.equal(true, exec_js("return new EvalError('msg').message === 'msg';"))
  assert.are.equal(true, exec_js("return new EvalError().message === '';"))
  assert.are.equal(true, exec_js("return new EvalError() instanceof Error;"))
  assert.are.equal(true, exec_js("return new EvalError() instanceof EvalError;"))
  assert.are.equal(true, exec_js("return EvalError.prototype.name === 'EvalError';"))

  assert.are.equal(true, exec_js("return typeof URIError === 'function';"))
  assert.are.equal(true, exec_js("return new URIError('msg').message === 'msg';"))
  assert.are.equal(true, exec_js("return new URIError().message === '';"))
  assert.are.equal(true, exec_js("return new URIError() instanceof Error;"))
  assert.are.equal(true, exec_js("return new URIError() instanceof URIError;"))
  assert.are.equal(true, exec_js("return URIError.prototype.name === 'URIError';"))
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
  assert.are.equal("bad type", err.message)
  assert.are.equal("TypeError", err.name)
end)

it("TypeError toString", function()
  assert_js('new TypeError("bad type").toString()', "TypeError: bad type")
end)

-- ============================================================================
-- RangeError
-- ============================================================================

it("new RangeError sets message and name", function()
  local err = eval_js('new RangeError("out of range")')
  assert.are.equal("out of range", err.message)
  assert.are.equal("RangeError", err.name)
end)

it("RangeError toString", function()
  assert_js('new RangeError("out of range").toString()', "RangeError: out of range")
end)

-- ============================================================================
-- SyntaxError
-- ============================================================================

it("new SyntaxError sets message and name", function()
  local err = eval_js('new SyntaxError("bad syntax")')
  assert.are.equal("bad syntax", err.message)
  assert.are.equal("SyntaxError", err.name)
end)

it("SyntaxError toString", function()
  assert_js('new SyntaxError("bad syntax").toString()', "SyntaxError: bad syntax")
end)

-- ============================================================================
-- ReferenceError
-- ============================================================================

it("new ReferenceError sets message and name", function()
  local err = eval_js('new ReferenceError("not defined")')
  assert.are.equal("not defined", err.message)
  assert.are.equal("ReferenceError", err.name)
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
-- constructor .name (§20.5.6.2)
-- ============================================================================

it("Error constructor .name is 'Error'", function()
  assert_js("Error.name", "Error")
end)

it("TypeError constructor .name is 'TypeError'", function()
  assert_js("TypeError.name", "TypeError")
end)

it("RangeError constructor .name is 'RangeError'", function()
  assert_js("RangeError.name", "RangeError")
end)

it("SyntaxError constructor .name is 'SyntaxError'", function()
  assert_js("SyntaxError.name", "SyntaxError")
end)

it("ReferenceError constructor .name is 'ReferenceError'", function()
  assert_js("ReferenceError.name", "ReferenceError")
end)

it("EvalError constructor .name is 'EvalError'", function()
  assert_js("EvalError.name", "EvalError")
end)

it("URIError constructor .name is 'URIError'", function()
  assert_js("URIError.name", "URIError")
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
  assert.are.equal("string", type(eval_js('new Error("boom").stack')))
end)

it("new Error().stack starts with Error: message", function()
  local stack = eval_js('new Error("boom").stack')
  assert.are.equal("Error: boo", stack:sub(1, 10))
end)

it("new Error().stack without message starts with Error", function()
  local stack = eval_js("new Error().stack")
  assert.are.equal("Error", stack:sub(1, 5))
end)

it("new TypeError().stack starts with TypeError: message", function()
  local stack = eval_js('new TypeError("bad").stack')
  assert.are.equal("TypeError: bad", stack:sub(1, 14))
end)

it("new RangeError().stack starts with RangeError: message", function()
  local stack = eval_js('new RangeError("out").stack')
  assert.are.equal("RangeError: out", stack:sub(1, 15))
end)

it("stack contains at least one frame line", function()
  local stack = eval_js('new Error("x").stack')
  local _, count = stack:gsub("\n", "\n")
  assert.are.equal(true, count >= 1, "expected at least 2 lines in stack, got: " .. stack)
end)

it("Error.prototype.stack is undefined", function()
  assert_js("typeof Error.prototype.stack === 'undefined'", true)
end)

-- ============================================================================
-- Error constructors without new (issue #849)
-- ============================================================================

it("Error() without new returns Error instance with message", function()
  assert.are.equal(true, exec_js("return Error('boom').message === 'boom';"))
end)

it("Error() without new is instanceof Error", function()
  assert.are.equal(true, exec_js("return Error('x') instanceof Error;"))
end)

it("Error() without new has correct name", function()
  assert.are.equal("Error", exec_js("return Error('x').name;"))
end)

it("Error() without new has stack", function()
  assert.are.equal("string", type(eval_js("Error('x').stack")))
end)

it("Error() without new without message", function()
  assert.are.equal(true, exec_js("return Error().message === '';"))
  assert.are.equal("Error", exec_js("return Error().name;"))
end)

it("TypeError() without new works", function()
  assert.are.equal(true, exec_js("return TypeError('bad').message === 'bad';"))
  assert.are.equal(true, exec_js("return TypeError('x') instanceof TypeError;"))
  assert.are.equal(true, exec_js("return TypeError('x') instanceof Error;"))
  assert.are.equal("TypeError", exec_js("return TypeError('x').name;"))
end)

it("SyntaxError() without new works", function()
  assert.are.equal(true, exec_js("return SyntaxError('bad').message === 'bad';"))
  assert.are.equal(true, exec_js("return SyntaxError('x') instanceof SyntaxError;"))
  assert.are.equal(true, exec_js("return SyntaxError('x') instanceof Error;"))
end)

it("RangeError() without new works", function()
  assert.are.equal(true, exec_js("return RangeError('out').message === 'out';"))
  assert.are.equal(true, exec_js("return RangeError('x') instanceof RangeError;"))
  assert.are.equal(true, exec_js("return RangeError('x') instanceof Error;"))
end)

it("ReferenceError() without new works", function()
  assert.are.equal(true, exec_js("return ReferenceError('ref').message === 'ref';"))
  assert.are.equal(true, exec_js("return ReferenceError('x') instanceof ReferenceError;"))
  assert.are.equal(true, exec_js("return ReferenceError('x') instanceof Error;"))
end)

it("EvalError() without new works", function()
  assert.are.equal(true, exec_js("return EvalError('eval').message === 'eval';"))
  assert.are.equal(true, exec_js("return EvalError('x') instanceof EvalError;"))
  assert.are.equal(true, exec_js("return EvalError('x') instanceof Error;"))
end)

it("URIError() without new works", function()
  assert.are.equal(true, exec_js("return URIError('uri').message === 'uri';"))
  assert.are.equal(true, exec_js("return URIError('x') instanceof URIError;"))
  assert.are.equal(true, exec_js("return URIError('x') instanceof Error;"))
end)

it("TypeError() without new without message", function()
  assert.are.equal(true, exec_js("return TypeError().message === '';"))
  assert.are.equal("TypeError", exec_js("return TypeError().name;"))
end)
