local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

it("Symbol() creates a unique symbol", function()
  assert.are.equal("symbol", eval_js("typeof Symbol()"))
end)

it("Symbol('foo') creates unique symbols", function()
  assert.are.equal(true, eval_js("Symbol('foo') !== Symbol('foo')"))
end)

it("Symbol() with no description", function()
  assert.are.equal("symbol", eval_js("typeof Symbol()"))
end)

it("new Symbol() throws TypeError", function()
  local ok, err = pcall(exec_js, "return new Symbol();")
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("typeof Symbol() is 'symbol'", function()
  assert.are.equal("symbol", eval_js("typeof Symbol('test')"))
end)

it("Symbol.for returns same symbol for same key", function()
  assert.are.equal(true, eval_js("Symbol.for('key') === Symbol.for('key')"))
end)

it("Symbol.for creates different symbols for different keys", function()
  assert.are.equal(true, eval_js("Symbol.for('a') !== Symbol.for('b')"))
end)

it("Symbol.keyFor returns the key", function()
  assert.are.equal("mykey", eval_js("Symbol.keyFor(Symbol.for('mykey'))"))
end)

it("Symbol.keyFor returns undefined for unregistered symbol", function()
  assert.are.equal(true, eval_js("Symbol.keyFor(Symbol('test')) === undefined"))
end)

it("sym.toString() returns 'Symbol(description)'", function()
  assert.are.equal("Symbol(hello)", eval_js("Symbol('hello').toString()"))
end)

it("sym.toString() with no description", function()
  assert.are.equal("Symbol()", eval_js("Symbol().toString()"))
end)

it("Symbol as computed property key", function()
  assert.are.equal("val", exec_js([[
  var sym = Symbol('x');
  var obj = {};
  obj[sym] = 'val';
  return obj[sym];
    ]]))
end)

it("Implicit string coercion of symbol throws TypeError", function()
  local ok, err = pcall(exec_js, [[return "foo" + Symbol("bar");]])
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("Well-known symbols exist", function()
  assert.are.equal("symbol", eval_js("typeof Symbol.iterator"))
  assert.are.equal("symbol", eval_js("typeof Symbol.toStringTag"))
  assert.are.equal("symbol", eval_js("typeof Symbol.toPrimitive"))
  assert.are.equal("symbol", eval_js("typeof Symbol.hasInstance"))
  assert.are.equal("symbol", eval_js("typeof Symbol.species"))
end)

it("Symbol.prototype.valueOf returns the symbol", function()
  assert.are.equal(true, exec_js([[
  var s = Symbol('v');
  return s.valueOf() === s;
    ]]))
end)

it("Symbol.for coerces key to string", function()
  assert.are.equal(true, eval_js("Symbol.for(1) === Symbol.for('1')"))
end)

it("Symbol.keyFor throws on non-symbol", function()
  local ok, err = pcall(exec_js, "return Symbol.keyFor('not a symbol');")
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("Symbol + number throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('a') + 1;")
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("Symbol description property", function()
  assert.are.equal("x", eval_js("Symbol('x').description"))
end)

it("Symbol() with no description has undefined description", function()
  assert.are.equal(true, eval_js("Symbol().description === undefined"))
end)

it("Well-known symbols are unique", function()
  assert.are.equal(true, eval_js("Symbol.iterator !== Symbol.toStringTag"))
end)

it("Symbol loose equality - symbols are not equal to strings", function()
  assert.are.equal(false, eval_js("Symbol('a') == 'Symbol(a)'"))
end)

it("Symbol strict equality - same symbol is equal to itself", function()
  assert.are.equal(true, exec_js([[
  var s = Symbol('x');
  return s === s;
    ]]))
end)

it("Symbol.for and Symbol() create different symbols", function()
  assert.are.equal(true, eval_js("Symbol('x') !== Symbol.for('x')"))
end)

it("Number(Symbol('x')) throws TypeError", function()
  local ok, err = pcall(exec_js, "return Number(Symbol('x'));")
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("Symbol('x') - 1 throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('x') - 1;")
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("Symbol('x') * 2 throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('x') * 2;")
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("-Symbol('x') throws TypeError", function()
  local ok, err = pcall(exec_js, "return -Symbol('x');")
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("Symbol('a') < Symbol('b') throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('a') < Symbol('b');")
  assert.are.equal(false, ok)
  assert.are.equal("TypeError", err.name)
end)

it("Symbol(null).description === 'null'", function()
  assert.are.equal("null", eval_js("Symbol(null).description"))
end)

it("Symbol(true).description === 'true'", function()
  assert.are.equal("true", eval_js("Symbol(true).description"))
end)

it("Symbol(undefined).description === undefined", function()
  assert.are.equal(true, eval_js("Symbol(undefined).description === undefined"))
end)
