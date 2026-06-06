local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

it("Symbol() creates a unique symbol", function()
  assert_eq(eval_js("typeof Symbol()"), "symbol")
end)

it("Symbol('foo') creates unique symbols", function()
  assert_eq(eval_js("Symbol('foo') !== Symbol('foo')"), true)
end)

it("Symbol() with no description", function()
  assert_eq(eval_js("typeof Symbol()"), "symbol")
end)

it("new Symbol() throws TypeError", function()
  local ok, err = pcall(exec_js, "return new Symbol();")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("typeof Symbol() is 'symbol'", function()
  assert_eq(eval_js("typeof Symbol('test')"), "symbol")
end)

it("Symbol.for returns same symbol for same key", function()
  assert_eq(eval_js("Symbol.for('key') === Symbol.for('key')"), true)
end)

it("Symbol.for creates different symbols for different keys", function()
  assert_eq(eval_js("Symbol.for('a') !== Symbol.for('b')"), true)
end)

it("Symbol.keyFor returns the key", function()
  assert_eq(eval_js("Symbol.keyFor(Symbol.for('mykey'))"), "mykey")
end)

it("Symbol.keyFor returns undefined for unregistered symbol", function()
  assert_eq(eval_js("Symbol.keyFor(Symbol('test')) === undefined"), true)
end)

it("sym.toString() returns 'Symbol(description)'", function()
  assert_eq(eval_js("Symbol('hello').toString()"), "Symbol(hello)")
end)

it("sym.toString() with no description", function()
  assert_eq(eval_js("Symbol().toString()"), "Symbol()")
end)

it("Symbol as computed property key", function()
  assert_eq(
    exec_js([[
    var sym = Symbol('x');
    var obj = {};
    obj[sym] = 'val';
    return obj[sym];
  ]]),
    "val"
  )
end)

it("Implicit string coercion of symbol throws TypeError", function()
  local ok, err = pcall(exec_js, [[return "foo" + Symbol("bar");]])
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("Well-known symbols exist", function()
  assert_eq(eval_js("typeof Symbol.iterator"), "symbol")
  assert_eq(eval_js("typeof Symbol.toStringTag"), "symbol")
  assert_eq(eval_js("typeof Symbol.toPrimitive"), "symbol")
  assert_eq(eval_js("typeof Symbol.hasInstance"), "symbol")
  assert_eq(eval_js("typeof Symbol.species"), "symbol")
end)

it("Symbol.prototype.valueOf returns the symbol", function()
  assert_eq(
    exec_js([[
    var s = Symbol('v');
    return s.valueOf() === s;
  ]]),
    true
  )
end)

it("Symbol.for coerces key to string", function()
  assert_eq(eval_js("Symbol.for(1) === Symbol.for('1')"), true)
end)

it("Symbol.keyFor throws on non-symbol", function()
  local ok, err = pcall(exec_js, "return Symbol.keyFor('not a symbol');")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("Symbol + number throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('a') + 1;")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("Symbol description property", function()
  assert_eq(eval_js("Symbol('x').description"), "x")
end)

it("Symbol() with no description has undefined description", function()
  assert_eq(eval_js("Symbol().description === undefined"), true)
end)

it("Well-known symbols are unique", function()
  assert_eq(eval_js("Symbol.iterator !== Symbol.toStringTag"), true)
end)

it("Symbol loose equality - symbols are not equal to strings", function()
  assert_eq(eval_js("Symbol('a') == 'Symbol(a)'"), false)
end)

it("Symbol strict equality - same symbol is equal to itself", function()
  assert_eq(
    exec_js([[
    var s = Symbol('x');
    return s === s;
  ]]),
    true
  )
end)

it("Symbol.for and Symbol() create different symbols", function()
  assert_eq(eval_js("Symbol('x') !== Symbol.for('x')"), true)
end)

it("Number(Symbol('x')) throws TypeError", function()
  local ok, err = pcall(exec_js, "return Number(Symbol('x'));")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("Symbol('x') - 1 throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('x') - 1;")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("Symbol('x') * 2 throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('x') * 2;")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("-Symbol('x') throws TypeError", function()
  local ok, err = pcall(exec_js, "return -Symbol('x');")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("Symbol('a') < Symbol('b') throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('a') < Symbol('b');")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

it("Symbol(null).description === 'null'", function()
  assert_eq(eval_js("Symbol(null).description"), "null")
end)

it("Symbol(true).description === 'true'", function()
  assert_eq(eval_js("Symbol(true).description"), "true")
end)

it("Symbol(undefined).description === undefined", function()
  assert_eq(eval_js("Symbol(undefined).description === undefined"), true)
end)
