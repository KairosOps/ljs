local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

test("Symbol() creates a unique symbol", function()
  assert_eq(eval_js("typeof Symbol()"), "symbol")
end)

test("Symbol('foo') creates unique symbols", function()
  assert_eq(eval_js("Symbol('foo') !== Symbol('foo')"), true)
end)

test("Symbol() with no description", function()
  assert_eq(eval_js("typeof Symbol()"), "symbol")
end)

test("new Symbol() throws TypeError", function()
  local ok, err = pcall(exec_js, "return new Symbol();")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("typeof Symbol() is 'symbol'", function()
  assert_eq(eval_js("typeof Symbol('test')"), "symbol")
end)

test("Symbol.for returns same symbol for same key", function()
  assert_eq(eval_js("Symbol.for('key') === Symbol.for('key')"), true)
end)

test("Symbol.for creates different symbols for different keys", function()
  assert_eq(eval_js("Symbol.for('a') !== Symbol.for('b')"), true)
end)

test("Symbol.keyFor returns the key", function()
  assert_eq(eval_js("Symbol.keyFor(Symbol.for('mykey'))"), "mykey")
end)

test("Symbol.keyFor returns undefined for unregistered symbol", function()
  assert_eq(eval_js("Symbol.keyFor(Symbol('test')) === undefined"), true)
end)

test("sym.toString() returns 'Symbol(description)'", function()
  assert_eq(eval_js("Symbol('hello').toString()"), "Symbol(hello)")
end)

test("sym.toString() with no description", function()
  assert_eq(eval_js("Symbol().toString()"), "Symbol()")
end)

test("Symbol as computed property key", function()
  assert_eq(exec_js([[
    var sym = Symbol('x');
    var obj = {};
    obj[sym] = 'val';
    return obj[sym];
  ]]), "val")
end)

test("Implicit string coercion of symbol throws TypeError", function()
  local ok, err = pcall(exec_js, [[return "foo" + Symbol("bar");]])
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("Well-known symbols exist", function()
  assert_eq(eval_js("typeof Symbol.iterator"), "symbol")
  assert_eq(eval_js("typeof Symbol.toStringTag"), "symbol")
  assert_eq(eval_js("typeof Symbol.toPrimitive"), "symbol")
  assert_eq(eval_js("typeof Symbol.hasInstance"), "symbol")
  assert_eq(eval_js("typeof Symbol.species"), "symbol")
end)

test("Symbol.prototype.valueOf returns the symbol", function()
  assert_eq(exec_js([[
    var s = Symbol('v');
    return s.valueOf() === s;
  ]]), true)
end)

test("Symbol.for coerces key to string", function()
  assert_eq(eval_js("Symbol.for(1) === Symbol.for('1')"), true)
end)

test("Symbol.keyFor throws on non-symbol", function()
  local ok, err = pcall(exec_js, "return Symbol.keyFor('not a symbol');")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("Symbol + number throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('a') + 1;")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("Symbol description property", function()
  assert_eq(eval_js("Symbol('x').description"), "x")
end)

test("Symbol() with no description has undefined description", function()
  assert_eq(eval_js("Symbol().description === undefined"), true)
end)

test("Well-known symbols are unique", function()
  assert_eq(eval_js("Symbol.iterator !== Symbol.toStringTag"), true)
end)

test("Symbol loose equality - symbols are not equal to strings", function()
  assert_eq(eval_js("Symbol('a') == 'Symbol(a)'"), false)
end)

test("Symbol strict equality - same symbol is equal to itself", function()
  assert_eq(exec_js([[
    var s = Symbol('x');
    return s === s;
  ]]), true)
end)

test("Symbol.for and Symbol() create different symbols", function()
  assert_eq(eval_js("Symbol('x') !== Symbol.for('x')"), true)
end)

test("Number(Symbol('x')) throws TypeError", function()
  local ok, err = pcall(exec_js, "return Number(Symbol('x'));")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("Symbol('x') - 1 throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('x') - 1;")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("Symbol('x') * 2 throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('x') * 2;")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("-Symbol('x') throws TypeError", function()
  local ok, err = pcall(exec_js, "return -Symbol('x');")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("Symbol('a') < Symbol('b') throws TypeError", function()
  local ok, err = pcall(exec_js, "return Symbol('a') < Symbol('b');")
  assert_eq(ok, false)
  assert_eq(err.name, "TypeError")
end)

test("Symbol(null).description === 'null'", function()
  assert_eq(eval_js("Symbol(null).description"), "null")
end)

test("Symbol(true).description === 'true'", function()
  assert_eq(eval_js("Symbol(true).description"), "true")
end)

test("Symbol(undefined).description === undefined", function()
  assert_eq(eval_js("Symbol(undefined).description === undefined"), true)
end)
