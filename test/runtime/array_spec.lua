local R = require("test.helpers.runtime")
local eval_js, exec_js, transpile_js = R.eval_js, R.exec_js, R.transpile_js

-- ============================================================================
-- Array.prototype.push
-- ============================================================================

it("push returns new length", function()
  assert.are.equal(4, exec_js("return [1, 2, 3].push(4);"))
end)

it("push appends element", function()
  local arr = exec_js("let a = [1, 2]; a.push(99); return a;")
  assert.are.equal(99, arr[3])
  assert.are.equal(3, arr.length)
end)

it("push with multiple args", function()
  assert.are.equal(3, exec_js("return [1].push(2, 3);"))
end)

-- ============================================================================
-- Array.prototype.pop
-- ============================================================================

it("pop returns last element", function()
  assert.are.equal(30, exec_js("return [10, 20, 30].pop();"))
end)

it("pop reduces length", function()
  local arr = exec_js("let a = [1, 2, 3]; a.pop(); return a;")
  assert.are.equal(2, arr.length)
  assert.are.equal(2, arr[2])
end)

it("pop on empty returns undefined", function()
  assert.are.equal(true, exec_js("return [].pop() === undefined;"))
end)

-- ============================================================================
-- Array constructor / literal
-- ============================================================================

it("array literal length and indexing", function()
  local arr = eval_js("[1, 2, 3]")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(3, arr[3])
end)

it("new Array with elements", function()
  local arr = eval_js("new Array(7, 8, 9)")
  assert.are.equal(7, arr[1])
  assert.are.equal(8, arr[2])
  assert.are.equal(9, arr[3])
  assert.are.equal(3, arr.length)
end)

it("new Array(n) creates sparse array with length n (#290)", function()
  local arr = eval_js("new Array(3)")
  assert.are.equal(3, arr.length)
  assert.are.equal(nil, rawget(arr, 1))
  assert.are.equal(nil, rawget(arr, 2))
  assert.are.equal(nil, rawget(arr, 3))
end)

it("new Array(0) creates empty array (#290)", function()
  local arr = eval_js("new Array(0)")
  assert.are.equal(0, arr.length)
end)

it("new Array(string) creates array with that value (#290)", function()
  local arr = eval_js("new Array('hello')")
  assert.are.equal(1, arr.length)
  assert.are.equal("hello", arr[1])
end)

it("new Array('3') creates ['3'] not length-3 array (#516)", function()
  local arr = eval_js("new Array('3')")
  assert.are.equal(1, arr.length)
  assert.are.equal("3", arr[1])
end)

it("new Array(true) creates [true] (#516)", function()
  local arr = eval_js("new Array(true)")
  assert.are.equal(1, arr.length)
  assert.are.equal(true, arr[1])
end)

it("new Array(false) creates [false] (#516)", function()
  local arr = eval_js("new Array(false)")
  assert.are.equal(1, arr.length)
  assert.are.equal(false, arr[1])
end)

it("new Array(null) creates [null] (#516)", function()
  assert.are.equal(
    true,
    exec_js("var a = new Array(null); return a.length === 1 && a[0] === null;")
  )
end)

it("new Array(undefined) creates [undefined] (#516)", function()
  assert.are.equal(
    true,
    exec_js("var a = new Array(undefined); return a.length === 1 && a[0] === undefined;")
  )
end)

it("new Array(3.5) throws RangeError (#290)", function()
  local ok, err = pcall(eval_js, "new Array(3.5)")
  assert(not ok, "expected RangeError")
  assert(err.name == "RangeError", "expected RangeError in: " .. tostring(err.name))
end)

it("new Array(-1) throws RangeError (#290)", function()
  local ok, err = pcall(eval_js, "new Array(-1)")
  assert(not ok, "expected RangeError")
  assert(err.name == "RangeError", "expected RangeError in: " .. tostring(err.name))
end)

it("new Array() creates empty array (#290)", function()
  local arr = eval_js("new Array()")
  assert.are.equal(0, arr.length)
end)

it("Array() as function call creates array with elements (#1052)", function()
  local arr = eval_js("Array(undefined, 1, null, 3)")
  assert.are.equal(4, arr.length)
  assert.are.equal(",1,,3", exec_js("return Array(undefined, 1, null, 3).join();"))
end)

-- ============================================================================
-- Object.prototype.toString
-- ============================================================================

it("toString on empty object", function()
  assert.are.equal("[object Object]", exec_js("return ({}).toString();"))
end)

it("toString on object with properties", function()
  assert.are.equal("[object Object]", exec_js("return ({a: 1}).toString();"))
end)

-- ============================================================================
-- Object.prototype.hasOwnProperty
-- ============================================================================

it("hasOwnProperty true for own key", function()
  assert.are.equal(true, exec_js("return ({a: 1}).hasOwnProperty('a');"))
end)

it("hasOwnProperty false for missing key", function()
  assert.are.equal(false, exec_js("return ({a: 1}).hasOwnProperty('b');"))
end)

-- ============================================================================
-- Object.create
-- ============================================================================

it("Object.create inherits properties", function()
  assert.are.equal(
    "hi",
    exec_js([[
  let proto = { greet: function() { return "hi"; } };
  return Object.create(proto).greet();
    ]])
  )
end)

-- ============================================================================
-- Function.prototype.call / apply
-- ============================================================================

it("Function.prototype.call", function()
  assert.are.equal(42, exec_js("return (function() { return this.x; }).call({x: 42});"))
end)

it("Function.prototype.apply", function()
  assert.are.equal(7, exec_js("return (function(a, b) { return a + b; }).apply(null, [3, 4]);"))
end)

-- ============================================================================
-- Array.isArray
-- ============================================================================

it("Array.isArray on array literal", function()
  assert.are.equal(true, exec_js("return Array.isArray([1, 2, 3]);"))
end)

it("Array.isArray on non-array object", function()
  assert.are.equal(false, exec_js("return Array.isArray({});"))
end)

it("Array.isArray on string", function()
  assert.are.equal(false, exec_js("return Array.isArray('hello');"))
end)

it("Array.isArray on number", function()
  assert.are.equal(false, exec_js("return Array.isArray(42);"))
end)

it("Array.isArray on null", function()
  assert.are.equal(false, exec_js("return Array.isArray(null);"))
end)

it("Array.isArray on new Array", function()
  assert.are.equal(true, exec_js("return Array.isArray(new Array(1, 2));"))
end)

-- ============================================================================
-- Array.from
-- ============================================================================

it("Array.from on array", function()
  local arr = exec_js("return Array.from([1, 2, 3]);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("Array.from on string", function()
  local arr = exec_js("return Array.from('abc');")
  assert.are.equal(3, arr.length)
  assert.are.equal("a", arr[1])
  assert.are.equal("b", arr[2])
  assert.are.equal("c", arr[3])
end)

it("Array.from on string iterates UTF-8 code points", function()
  local arr = exec_js("return Array.from('caf\\xc3\\xa9');")
  assert.are.equal(4, arr.length)
  assert.are.equal("c", arr[1])
  assert.are.equal("a", arr[2])
  assert.are.equal("f", arr[3])
  assert.are.equal("\xc3\xa9", arr[4])
end)

it("Array.from on string with 4-byte code point", function()
  local arr = exec_js("return Array.from('\\xf0\\x9f\\x98\\x80');")
  assert.are.equal(1, arr.length)
  assert.are.equal("\xf0\x9f\x98\x80", arr[1])
end)

it("Array.from on empty", function()
  local arr = exec_js("return Array.from([]);")
  assert.are.equal(0, arr.length)
end)

it("Array.from with mapFn", function()
  local arr = exec_js("return Array.from([1, 2, 3], function(x) { return x * 2; });")
  assert.are.equal(3, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(4, arr[2])
  assert.are.equal(6, arr[3])
end)

it("Array.from with mapFn and thisArg", function()
  local arr = exec_js([[
    var ctx = { mult: 10 };
    return Array.from([1, 2], function(x) { return x * this.mult; }, ctx);
  ]])
  assert.are.equal(2, arr.length)
  assert.are.equal(10, arr[1])
  assert.are.equal(20, arr[2])
end)

it("Array.from(null) throws TypeError (#513)", function()
  local ok, err = pcall(exec_js, "return Array.from(null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Array.from(undefined) throws TypeError (#513)", function()
  local ok, err = pcall(exec_js, "return Array.from(undefined);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Array.from([1, 2], undefined) -> [1, 2]", function()
  local arr = exec_js("return Array.from([1, 2], undefined);")
  assert.are.equal(2, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
end)

it("Array.from([1, 2], null) -> TypeError", function()
  local ok, err = pcall(exec_js, "return Array.from([1, 2], null);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Array.from([1, 2], 123) -> TypeError", function()
  local ok, err = pcall(exec_js, "return Array.from([1, 2], 123);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("Array.from([1, 2], x => x * 2) -> [2, 4]", function()
  local arr = exec_js("return Array.from([1, 2], x => x * 2);")
  assert.are.equal(2, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(4, arr[2])
end)

it("Array.from throws RangeError when length >= 2^32 with element (#1186)", function()
  local ok, err = pcall(eval_js, "Array.from({0:12,length:4294967296});")
  assert(not ok, "expected RangeError")
  assert(err.name == "RangeError", "expected RangeError in: " .. tostring(err.name))
end)

it("Array.from throws RangeError when length >= 2^32 sparse (#1186)", function()
  local ok, err = pcall(eval_js, "Array.from({length:4294967296});")
  assert(not ok, "expected RangeError")
  assert(err.name == "RangeError", "expected RangeError in: " .. tostring(err.name))
end)

-- ============================================================================
-- Array.of
-- ============================================================================

it("Array.of with args", function()
  local arr = exec_js("return Array.of(1, 2, 3);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("Array.of single arg", function()
  local arr = exec_js("return Array.of(42);")
  assert.are.equal(1, arr.length)
  assert.are.equal(42, arr[1])
end)

it("Array.of no args", function()
  local arr = exec_js("return Array.of();")
  assert.are.equal(0, arr.length)
end)

it("Array.of with mixed types", function()
  local arr = exec_js("return Array.of(1, 'hello', true);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal("hello", arr[2])
  assert.are.equal(true, arr[3])
end)

-- ============================================================================
-- Array.prototype.join
-- ============================================================================

it("join default separator is comma", function()
  assert.are.equal("1,2,3", exec_js("return [1, 2, 3].join();"))
end)

it("join with custom separator", function()
  assert.are.equal("1-2-3", exec_js("return [1, 2, 3].join('-');"))
end)

it("join empty array returns empty string", function()
  assert.are.equal("", exec_js("return [].join();"))
end)

it("join single element", function()
  assert.are.equal("42", exec_js("return [42].join();"))
end)

it("join with strings", function()
  assert.are.equal("a,b,c", exec_js("return ['a', 'b', 'c'].join(',');"))
end)

it("join with mixed types", function()
  assert.are.equal("1,two,true", exec_js("return [1, 'two', true].join(',');"))
end)

it("join with empty separator", function()
  assert.are.equal("123", exec_js("return [1, 2, 3].join('');"))
end)

it("join with nested arrays", function()
  assert.are.equal("1,2,3", exec_js("return [1, [2, 3]].join();"))
end)

it("join converts null to empty string", function()
  assert.are.equal("1,,2", exec_js("return [1, null, 2].join();"))
end)

it("join with null and custom separator", function()
  assert.are.equal("-", exec_js("return [null, null].join('-');"))
end)

it("join converts undefined to empty string", function()
  assert.are.equal("1,,2", exec_js("return [1, undefined, 2].join();"))
end)

it("join with null and undefined mixed", function()
  assert.are.equal(",,1", exec_js("return [null, undefined, 1].join();"))
end)

it("join with single null element", function()
  assert.are.equal("", exec_js("return [null].join();"))
end)

it("join with number separator", function()
  assert.are.equal("11213", exec_js("return [1, 2, 3].join(1);"))
end)

it("join with boolean separator", function()
  assert.are.equal("1true2true3", exec_js("return [1, 2, 3].join(true);"))
end)

it("join with null separator", function()
  assert.are.equal("1null2null3", exec_js("return [1, 2, 3].join(null);"))
end)

it("join with undefined separator uses default comma", function()
  assert.are.equal("1,2,3", exec_js("return [1, 2, 3].join(undefined);"))
end)

it("toString with null element", function()
  assert.are.equal(",1", exec_js("return [null, 1].toString();"))
end)

-- ============================================================================
-- Array.prototype.toString
-- ============================================================================

it("toString calls join with comma", function()
  assert.are.equal("1,2,3", exec_js("return [1, 2, 3].toString();"))
end)

it("toString on empty array", function()
  assert.are.equal("", exec_js("return [].toString();"))
end)

it("toString on single element", function()
  assert.are.equal("42", exec_js("return [42].toString();"))
end)

it("toString with strings", function()
  assert.are.equal("a,b", exec_js("return ['a', 'b'].toString();"))
end)

it("toString with mixed types", function()
  assert.are.equal("1,two,true", exec_js("return [1, 'two', true].toString();"))
end)

it("toString falls back to Object.prototype.toString when join is null", function()
  assert.are.equal(
    "[object Array]",
    exec_js("let arr = [1, 2, 3]; arr.join = null; return arr.toString();")
  )
end)

it("toString falls back to Object.prototype.toString when join is a number", function()
  assert.are.equal(
    "[object Array]",
    exec_js("let arr = [1, 2, 3]; arr.join = 42; return arr.toString();")
  )
end)

it("toString falls back to Object.prototype.toString when join is a string", function()
  assert.are.equal(
    "[object Array]",
    exec_js("let arr = [1, 2, 3]; arr.join = 'hello'; return arr.toString();")
  )
end)

it("toString uses custom join when join is callable", function()
  assert.are.equal(
    "custom",
    exec_js(
      "let arr = [1, 2, 3]; arr.join = function() { return 'custom'; }; return arr.toString();"
    )
  )
end)

-- ============================================================================
-- Array .length update on index assignment (#160)
-- ============================================================================

it("index assignment beyond bounds updates length", function()
  assert.are.equal(6, exec_js("var a = []; a[5] = 1; return a.length;"))
end)

it("index 0 assignment updates length", function()
  assert.are.equal(1, exec_js("var a = []; a[0] = 'x'; return a.length;"))
end)

it("within-bounds assignment preserves length", function()
  assert.are.equal(3, exec_js("var a = [1, 2, 3]; a[1] = 99; return a.length;"))
end)

it("multiple gap assignments", function()
  assert.are.equal(6, exec_js("var a = []; a[2] = 'a'; a[5] = 'b'; return a.length;"))
end)

it("sparse array length (#191)", function()
  local arr = eval_js("[1,,3]")
  assert.are.equal(3, arr.length)
end)

it("sparse array element after hole (#191)", function()
  assert.are.equal(3, exec_js("return [1,,3][2];"))
end)

it("sparse array hole is undefined (#191)", function()
  assert.are.equal(true, exec_js("return [1,,3][1] === undefined;"))
end)

it("index assignment on new Array", function()
  assert.are.equal(4, exec_js("var a = new Array(); a[3] = 1; return a.length;"))
end)

-- ============================================================================
-- Array.prototype.map
-- ============================================================================

it("map basic doubling", function()
  local arr = exec_js("return [1, 2, 3].map(function(x) { return x * 2; });")
  assert.are.equal(3, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(4, arr[2])
  assert.are.equal(6, arr[3])
end)

it("map with index argument", function()
  local arr = exec_js("return [10, 20, 30].map(function(x, i) { return x + i; });")
  assert.are.equal(3, arr.length)
  assert.are.equal(10, arr[1])
  assert.are.equal(21, arr[2])
  assert.are.equal(32, arr[3])
end)

it("map with array argument", function()
  local arr = exec_js("return [1, 2].map(function(x, i, a) { return x + a.length; });")
  assert.are.equal(2, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(4, arr[2])
end)

it("map with thisArg", function()
  local arr = exec_js([[
    var ctx = { m: 10 };
    return [1, 2, 3].map(function(x) { return x * this.m; }, ctx);
  ]])
  assert.are.equal(3, arr.length)
  assert.are.equal(10, arr[1])
  assert.are.equal(20, arr[2])
  assert.are.equal(30, arr[3])
end)

it("map returns new array", function()
  local arr = exec_js([=[
    var orig = [1, 2, 3];
    orig.map(function(x) { return x * 2; });
    return [orig[0], orig[1], orig[2]];
  ]=])
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("map on empty array", function()
  local arr = exec_js("return [].map(function(x) { return x; });")
  assert.are.equal(0, arr.length)
end)

it("map sparse array preserves length", function()
  local arr = exec_js("return [1,,3].map(function(x) { return x * 2; });")
  assert.are.equal(3, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(true, exec_js("return [1,,3].map(function(x){return x*2;})[1] === undefined;"))
  assert.are.equal(6, arr[3])
end)

it("map sparse array skips holes in callback", function()
  local arr = exec_js([[
    var count = 0;
    [1,,3].map(function(x) { count++; return x; });
    return count;
  ]])
  assert.are.equal(2, arr)
end)

it("map throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].map(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("map throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].map();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("map with arrow function callback", function()
  local arr = exec_js("return [1, 2, 3].map(x => x * 2);")
  assert.are.equal(3, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(4, arr[2])
  assert.are.equal(6, arr[3])
end)

it("map throws RangeError when length >= 2^32 (#1186)", function()
  local ok1, err1 = pcall(
    eval_js,
    "Array.prototype.map.call({0:12,length:4294967296}, function(v,i,o){return v>10})"
  )
  assert(not ok1, "expected RangeError for length 2^32")
  assert(err1.name == "RangeError", "expected RangeError in: " .. tostring(err1.name))
  local ok2, err2 =
    pcall(eval_js, "Array.prototype.map.call({length:4294967297}, function(v,i,o){return v>10})")
  assert(not ok2, "expected RangeError for length 2^32+1")
  assert(err2.name == "RangeError", "expected RangeError in: " .. tostring(err2.name))
end)

-- ============================================================================
-- Array.prototype.slice
-- ============================================================================

it("slice with start and end", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].slice(1, 3);")
  assert.are.equal(2, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(3, arr[2])
end)

it("slice with no args returns full copy", function()
  local arr = exec_js("return [1, 2, 3].slice();")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("slice with only start", function()
  local arr = exec_js("return [1, 2, 3, 4].slice(2);")
  assert.are.equal(2, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(4, arr[2])
end)

it("slice with negative start", function()
  local arr = exec_js("return [1, 2, 3].slice(-2);")
  assert.are.equal(2, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(3, arr[2])
end)

it("slice with negative end", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].slice(1, -1);")
  assert.are.equal(3, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(3, arr[2])
  assert.are.equal(4, arr[3])
end)

it("slice with both negative", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].slice(-3, -1);")
  assert.are.equal(2, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(4, arr[2])
end)

it("slice start beyond length returns empty", function()
  local arr = exec_js("return [1, 2, 3].slice(10);")
  assert.are.equal(0, arr.length)
end)

it("slice large negative start clamped to 0", function()
  local arr = exec_js("return [1, 2, 3].slice(-100);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(3, arr[3])
end)

it("slice empty range start equals end", function()
  local arr = exec_js("return [1, 2, 3].slice(1, 1);")
  assert.are.equal(0, arr.length)
end)

it("slice empty array", function()
  local arr = exec_js("return [].slice(0, 2);")
  assert.are.equal(0, arr.length)
end)

it("slice sparse array preserves holes", function()
  local arr = exec_js("return [1,,3].slice(0, 3);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(true, exec_js("return [1,,3].slice(0, 3)[1] === undefined;"))
  assert.are.equal(3, arr[3])
end)

it("slice result is independent of original", function()
  local arr = exec_js([=[
    var orig = [1, 2, 3];
    var copy = orig.slice();
    orig[1] = 99;
    return [copy[1], orig[1]];
  ]=])
  assert.are.equal(2, arr[1])
  assert.are.equal(99, arr[2])
end)

it("slice throws RangeError when length >= 2^32 (#1186)", function()
  local ok, err = pcall(eval_js, "Array.prototype.slice.call({0:12,length:4294967296})")
  assert(not ok, "expected RangeError")
  assert(err.name == "RangeError", "expected RangeError in: " .. tostring(err.name))
end)

-- ============================================================================
-- Array.prototype.concat
-- ============================================================================

it("concat two arrays", function()
  local arr = exec_js("return [1, 2].concat([3, 4]);")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
end)

it("concat array with non-array args", function()
  local arr = exec_js("return [1, 2].concat(3, 4);")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
end)

it("concat multiple arrays", function()
  local arr = exec_js("return [].concat([1], [2], [3]);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("concat no args returns copy", function()
  local arr = exec_js("return [1, 2].concat();")
  assert.are.equal(2, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
end)

it("concat nested arrays not deeply flattened", function()
  local arr = exec_js("return [1, [2, [3]]].concat([4, [5]]);")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal("table", type(arr[2]))
  assert.are.equal(4, arr[3])
  assert.are.equal("table", type(arr[4]))
end)

it("concat with primitives", function()
  local arr = exec_js("return [].concat(1, 'hello', true);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal("hello", arr[2])
  assert.are.equal(true, arr[3])
end)

it("concat sparse arrays preserves holes", function()
  local arr = exec_js("return [1,,3].concat([4,,6]);")
  assert.are.equal(6, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(true, exec_js("return [1,,3].concat([4,,6])[1] === undefined;"))
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
  assert.are.equal(true, exec_js("return [1,,3].concat([4,,6])[4] === undefined;"))
  assert.are.equal(6, arr[6])
end)

it("concat result is independent of originals", function()
  local arr = exec_js([=[
    var a = [1, 2];
    var b = [3, 4];
    var c = a.concat(b);
    a[0] = 99;
    b[0] = 88;
    return [c[0], c[1], c[2], c[3]];
  ]=])
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
end)

it("concat spreads array-like with Symbol.isConcatSpreadable (#986)", function()
  local arr = exec_js([=[
    var obj = {};
    obj[Symbol.isConcatSpreadable] = true;
    obj[0] = "a";
    obj[1] = "b";
    obj.length = 2;
    return [].concat(obj);
  ]=])
  assert.are.equal(2, arr.length)
  assert.are.equal("a", arr[1])
  assert.are.equal("b", arr[2])
end)

it("concat does not spread array-like without Symbol.isConcatSpreadable (#986)", function()
  local arr = exec_js([=[
    var obj = {0: "a", 1: "b", length: 2};
    return [].concat(obj);
  ]=])
  assert.are.equal(1, arr.length)
  assert.are.equal("table", type(arr[1]))
end)

it("concat respects Symbol.isConcatSpreadable = false on arrays (#986)", function()
  local arr = exec_js([=[
    var arr = [1, 2];
    arr[Symbol.isConcatSpreadable] = false;
    return [].concat(arr);
  ]=])
  assert.are.equal(1, arr.length)
  assert.are.equal("table", type(arr[1]))
end)

it("concat spreads this value when spreadable (#986)", function()
  local arr = exec_js([=[
    var obj = {};
    obj[Symbol.isConcatSpreadable] = true;
    obj[0] = "x";
    obj[1] = "y";
    obj.length = 2;
    return Array.prototype.concat.call(obj, [3]);
  ]=])
  assert.are.equal(3, arr.length)
  assert.are.equal("x", arr[1])
  assert.are.equal("y", arr[2])
  assert.are.equal(3, arr[3])
end)

it("concat does not spread primitives (#986)", function()
  local arr = exec_js('return [].concat(1, "hi", true);')
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal("hi", arr[2])
  assert.are.equal(true, arr[3])
end)

-- ============================================================================
-- Array.prototype.at
-- ============================================================================

it("at positive index", function()
  assert.are.equal(1, exec_js("return [1, 2, 3].at(0);"))
end)

it("at positive index middle", function()
  assert.are.equal(2, exec_js("return [1, 2, 3].at(1);"))
end)

it("at negative index returns last element", function()
  assert.are.equal(3, exec_js("return [1, 2, 3].at(-1);"))
end)

it("at negative index second to last", function()
  assert.are.equal(2, exec_js("return [1, 2, 3].at(-2);"))
end)

it("at out of bounds positive returns undefined", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].at(3) === undefined;"))
end)

it("at out of bounds negative returns undefined", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].at(-4) === undefined;"))
end)

it("at with no args returns first element", function()
  assert.are.equal(1, exec_js("return [1, 2, 3].at();"))
end)

it("at truncates fractional index", function()
  assert.are.equal(2, exec_js("return [1, 2, 3].at(1.5);"))
end)

it("at truncates negative fractional index", function()
  assert.are.equal(3, exec_js("return [1, 2, 3].at(-1.5);"))
end)

it("at on empty array returns undefined", function()
  assert.are.equal(true, exec_js("return [].at(0) === undefined;"))
end)

it("at with NaN returns first element", function()
  assert.are.equal(1, exec_js("return [1, 2, 3].at(NaN);"))
end)

it("at with Infinity returns undefined", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].at(Infinity) === undefined;"))
end)

it("at with -Infinity returns undefined", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].at(-Infinity) === undefined;"))
end)

it("at on sparse array hole returns undefined", function()
  assert.are.equal(true, exec_js("return [1,,3].at(1) === undefined;"))
end)

-- ============================================================================
-- Array.prototype.some
-- ============================================================================

it("some returns true when any element matches", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].some(function(x) { return x > 2; });"))
end)

it("some returns false when no element matches", function()
  assert.are.equal(false, exec_js("return [1, 2, 3].some(function(x) { return x > 10; });"))
end)

it("some returns false for empty array", function()
  assert.are.equal(false, exec_js("return [].some(function(x) { return true; });"))
end)

it("some short-circuits on first match", function()
  local count = exec_js([[
    var count = 0;
    [1, 2, 3].some(function(x) { count++; return x === 2; });
    return count;
  ]])
  assert.are.equal(2, count)
end)

it("some with thisArg", function()
  assert.are.equal(
    true,
    exec_js([[
  var ctx = { threshold: 3 };
  return [1, 2, 4].some(function(x) { return x > this.threshold; }, ctx);
    ]])
  )
end)

it("some skips holes in sparse array", function()
  local count = exec_js([[
    var count = 0;
    [1,,3].some(function(x) { count++; return false; });
    return count;
  ]])
  assert.are.equal(2, count)
end)

it("some with index and array arguments", function()
  local result = exec_js([=[
    var indices = [];
    var lens = [];
    [10, 20].some(function(v, i, a) { indices.push(i); lens.push(a.length); return false; });
    return [indices[0], indices[1], lens[0], lens[1]];
  ]=])
  assert.are.equal(0, result[1])
  assert.are.equal(1, result[2])
  assert.are.equal(2, result[3])
  assert.are.equal(2, result[4])
end)

it("some throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].some(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("some throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].some();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("some with arrow function callback", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].some(x => x > 2);"))
end)

it("some with callback returning 0 is falsy (#243)", function()
  assert.are.equal(false, exec_js("return [0].some(x => x);"))
end)

it("some with callback returning empty string is falsy (#243)", function()
  assert.are.equal(false, exec_js("return [''].some(x => x);"))
end)

it("some with callback returning 1 is truthy (#243)", function()
  assert.are.equal(true, exec_js("return [1].some(x => x);"))
end)

-- ============================================================================
-- Array.prototype.every
-- ============================================================================

it("every returns true when all elements match", function()
  assert.are.equal(true, exec_js("return [2, 4, 6].every(function(x) { return x % 2 === 0; });"))
end)

it("every returns false when any element fails", function()
  assert.are.equal(false, exec_js("return [2, 3, 6].every(function(x) { return x % 2 === 0; });"))
end)

it("every returns true for empty array", function()
  assert.are.equal(true, exec_js("return [].every(function(x) { return false; });"))
end)

it("every short-circuits on first mismatch", function()
  local count = exec_js([[
    var count = 0;
    [1, 2, 3].every(function(x) { count++; return x !== 2; });
    return count;
  ]])
  assert.are.equal(2, count)
end)

it("every with thisArg", function()
  assert.are.equal(
    true,
    exec_js([[
  var ctx = { max: 5 };
  return [1, 2, 3].every(function(x) { return x < this.max; }, ctx);
    ]])
  )
end)

it("every skips holes in sparse array", function()
  local count = exec_js([[
    var count = 0;
    [1,,3].every(function(x) { count++; return true; });
    return count;
  ]])
  assert.are.equal(2, count)
end)

it("every with index and array arguments", function()
  local result = exec_js([=[
    var indices = [];
    var lens = [];
    [10, 20].every(function(v, i, a) { indices.push(i); lens.push(a.length); return true; });
    return [indices[0], indices[1], lens[0], lens[1]];
  ]=])
  assert.are.equal(0, result[1])
  assert.are.equal(1, result[2])
  assert.are.equal(2, result[3])
  assert.are.equal(2, result[4])
end)

it("every throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].every(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("every throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].every();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("every with arrow function callback", function()
  assert.are.equal(true, exec_js("return [2, 4, 6].every(x => x % 2 === 0);"))
end)

it("every with callback returning 0 is falsy (#243)", function()
  assert.are.equal(false, exec_js("return [0].every(x => x);"))
end)

it("every with callback returning empty string is falsy (#243)", function()
  assert.are.equal(false, exec_js("return [''].every(x => x);"))
end)

it("every with callback returning 1 is truthy (#243)", function()
  assert.are.equal(true, exec_js("return [1].every(x => x);"))
end)

-- ============================================================================
-- Array.prototype.indexOf
-- ============================================================================

it("indexOf finds element", function()
  assert.are.equal(1, exec_js("return [1, 2, 3].indexOf(2);"))
end)

it("indexOf returns -1 when not found", function()
  assert.are.equal(-1, exec_js("return [1, 2, 3].indexOf(99);"))
end)

it("indexOf finds first occurrence", function()
  assert.are.equal(1, exec_js("return [1, 2, 2, 3].indexOf(2);"))
end)

it("indexOf with fromIndex", function()
  assert.are.equal(3, exec_js("return [1, 2, 3, 2].indexOf(2, 2);"))
end)

it("indexOf negative fromIndex", function()
  assert.are.equal(2, exec_js("return [1, 2, 3, 4].indexOf(3, -2);"))
end)

it("indexOf NaN not found", function()
  assert.are.equal(-1, exec_js("return [1, NaN, 3].indexOf(NaN);"))
end)

it("indexOf skips holes and finds later element", function()
  assert.are.equal(2, exec_js("return [1,,3].indexOf(3);"))
end)

it("indexOf empty array returns -1", function()
  assert.are.equal(-1, exec_js("return [].indexOf(1);"))
end)

it("indexOf fromIndex beyond length returns -1", function()
  assert.are.equal(-1, exec_js("return [1, 2, 3].indexOf(1, 10);"))
end)

it("indexOf NaN fromIndex treated as 0", function()
  assert.are.equal(0, exec_js("return [1, 2, 3].indexOf(1, NaN);"))
end)

it("indexOf Infinity fromIndex returns -1", function()
  assert.are.equal(-1, exec_js("return [1, 2, 3].indexOf(1, Infinity);"))
end)

it("indexOf -Infinity fromIndex treated as 0", function()
  assert.are.equal(0, exec_js("return [1, 2, 3].indexOf(1, -Infinity);"))
end)

-- ============================================================================
-- Array.prototype.lastIndexOf
-- ============================================================================

it("lastIndexOf finds element", function()
  assert.are.equal(1, exec_js("return [1, 2, 3].lastIndexOf(2);"))
end)

it("lastIndexOf returns -1 when not found", function()
  assert.are.equal(-1, exec_js("return [1, 2, 3].lastIndexOf(99);"))
end)

it("lastIndexOf finds last occurrence", function()
  assert.are.equal(2, exec_js("return [1, 2, 2, 3].lastIndexOf(2);"))
end)

it("lastIndexOf with fromIndex", function()
  assert.are.equal(1, exec_js("return [1, 2, 3, 2].lastIndexOf(2, 2);"))
end)

it("lastIndexOf negative fromIndex", function()
  assert.are.equal(3, exec_js("return [1, 2, 3, 4].lastIndexOf(4, -1);"))
end)

it("lastIndexOf NaN not found", function()
  assert.are.equal(-1, exec_js("return [1, NaN, 3].lastIndexOf(NaN);"))
end)

it("lastIndexOf skips holes", function()
  assert.are.equal(2, exec_js("return [1,,3].lastIndexOf(3);"))
end)

it("lastIndexOf empty array returns -1", function()
  assert.are.equal(-1, exec_js("return [].lastIndexOf(1);"))
end)

it("lastIndexOf -Infinity fromIndex returns -1", function()
  assert.are.equal(-1, exec_js("return [1, 2, 3].lastIndexOf(1, -Infinity);"))
end)

it("lastIndexOf Infinity fromIndex searches from end", function()
  assert.are.equal(2, exec_js("return [1, 2, 3].lastIndexOf(3, Infinity);"))
end)

it("lastIndexOf NaN fromIndex starts at 0", function()
  assert.are.equal(-1, exec_js("return [2, 1, 1].lastIndexOf(1, NaN);"))
end)

-- ============================================================================
-- Array.prototype.includes
-- ============================================================================

it("includes finds element", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].includes(2);"))
end)

it("includes returns false when not found", function()
  assert.are.equal(false, exec_js("return [1, 2, 3].includes(99);"))
end)

it("includes finds NaN via SameValueZero", function()
  assert.are.equal(true, exec_js("return [1, NaN, 3].includes(NaN);"))
end)

it("includes with fromIndex", function()
  assert.are.equal(false, exec_js("return [1, 2, 3].includes(1, 1);"))
end)

it("includes negative fromIndex", function()
  assert.are.equal(true, exec_js("return [1, 2, 3, 4].includes(3, -2);"))
end)

it("includes treats holes as undefined", function()
  assert.are.equal(true, exec_js("return [1,,3].includes(undefined);"))
end)

it("includes empty array returns false", function()
  assert.are.equal(false, exec_js("return [].includes(1);"))
end)

it("includes Infinity fromIndex returns false", function()
  assert.are.equal(false, exec_js("return [1, 2, 3].includes(1, Infinity);"))
end)

it("includes -Infinity fromIndex treated as 0", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].includes(1, -Infinity);"))
end)

it("includes NaN fromIndex treated as 0", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].includes(1, NaN);"))
end)

it("includes with string element", function()
  assert.are.equal(true, exec_js("return ['a', 'b', 'c'].includes('b');"))
end)

it("includes does not use strict equality for NaN", function()
  assert.are.equal(true, exec_js("return [NaN].includes(NaN);"))
end)

-- ============================================================================
-- indexOf/lastIndexOf/includes fromIndex coercion (issue #1191)
-- fromIndex must go through ToNumber (via _ljs_to_number), not Lua tonumber
-- ============================================================================

it("indexOf string 'Infinity' fromIndex returns -1", function()
  assert.are.equal(-1, exec_js('return [1,2,3].indexOf(1, "Infinity");'))
end)

it("indexOf string '+Infinity' fromIndex returns -1", function()
  assert.are.equal(-1, exec_js('return [1,2,3].indexOf(1, "+Infinity");'))
end)

it("indexOf string '-Infinity' fromIndex treated as 0", function()
  assert.are.equal(0, exec_js('return [1,2,3].indexOf(1, "-Infinity");'))
end)

it("indexOf boolean true fromIndex treated as 1", function()
  assert.are.equal(2, exec_js("return [1,2,3].indexOf(3, true);"))
end)

it("indexOf boolean false fromIndex treated as 0", function()
  assert.are.equal(0, exec_js("return [1,2,3].indexOf(1, false);"))
end)

it("lastIndexOf string 'Infinity' fromIndex searches from end", function()
  assert.are.equal(2, exec_js('return [1,2,3].lastIndexOf(3, "Infinity");'))
end)

it("lastIndexOf string '-Infinity' fromIndex returns -1", function()
  assert.are.equal(-1, exec_js('return [1,2,3].lastIndexOf(1, "-Infinity");'))
end)

it("lastIndexOf boolean true fromIndex treated as 1", function()
  assert.are.equal(1, exec_js("return [1,2,1].lastIndexOf(2, true);"))
end)

it("includes string 'Infinity' fromIndex returns false", function()
  assert.are.equal(false, exec_js('return [1,2,3].includes(1, "Infinity");'))
end)

it("includes boolean true fromIndex starts at 1", function()
  assert.are.equal(false, exec_js("return [42,43].includes(42, true);"))
end)

it("includes object fromIndex coerces via valueOf", function()
  assert.are.equal(true, exec_js("return [42,43].includes(43, {valueOf:function(){return 1;}});"))
end)

-- ============================================================================
-- Array.prototype.find
-- ============================================================================

it("find returns first matching element", function()
  assert.are.equal(2, exec_js("return [1, 2, 3].find(function(x) { return x > 1; });"))
end)

it("find returns undefined when nothing matches", function()
  assert.are.equal(
    true,
    exec_js("return [1, 2, 3].find(function(x) { return x > 10; }) === undefined;")
  )
end)

it("find with index argument", function()
  assert.are.equal(20, exec_js("return [10, 20, 30].find(function(x, i) { return i === 1; });"))
end)

it("find with array argument", function()
  assert.are.equal(3, exec_js("return [1, 2, 3].find(function(x, i, a) { return x === a[2]; });"))
end)

it("find with thisArg", function()
  assert.are.equal(
    3,
    exec_js([[
  var ctx = { threshold: 2 };
  return [1, 2, 3].find(function(x) { return x > this.threshold; }, ctx);
    ]])
  )
end)

it("find throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].find(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("find throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].find();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("find with arrow function callback", function()
  assert.are.equal(2, exec_js("return [1, 2, 3].find(x => x > 1);"))
end)

it("find with callback returning 0 is falsy (#243)", function()
  assert.are.equal(1, exec_js("return [0, 1].find(x => x);"))
end)

it("find with callback returning empty string is falsy (#243)", function()
  assert.are.equal("a", exec_js("return ['', 'a'].find(x => x);"))
end)

it("find with all falsy elements returns undefined (#243)", function()
  assert.are.equal(true, exec_js("return [0].find(x => x) === undefined;"))
end)

it("find does not skip holes", function()
  assert.are.equal(
    true,
    exec_js([=[
  var found = false;
  [1,,3].find(function(x) { if (x === undefined) found = true; return false; });
  return found;
    ]=])
  )
end)

it("find on empty array returns undefined", function()
  assert.are.equal(true, exec_js("return [].find(function() { return true; }) === undefined;"))
end)

-- ============================================================================
-- Array.prototype.findIndex
-- ============================================================================

it("findIndex returns index of first match", function()
  assert.are.equal(1, exec_js("return [1, 2, 3].findIndex(function(x) { return x > 1; });"))
end)

it("findIndex returns -1 when nothing matches", function()
  assert.are.equal(-1, exec_js("return [1, 2, 3].findIndex(function(x) { return x > 10; });"))
end)

it("findIndex with index argument", function()
  assert.are.equal(1, exec_js("return [10, 20, 30].findIndex(function(x, i) { return i === 1; });"))
end)

it("findIndex with array argument", function()
  assert.are.equal(
    2,
    exec_js("return [1, 2, 3].findIndex(function(x, i, a) { return x === a[2]; });")
  )
end)

it("findIndex with thisArg", function()
  assert.are.equal(
    2,
    exec_js([[
  var ctx = { threshold: 2 };
  return [1, 2, 3].findIndex(function(x) { return x > this.threshold; }, ctx);
    ]])
  )
end)

it("findIndex throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].findIndex(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("findIndex throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].findIndex();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("findIndex with arrow function callback", function()
  assert.are.equal(1, exec_js("return [1, 2, 3].findIndex(x => x > 1);"))
end)

it("findIndex with callback returning 0 is falsy (#243)", function()
  assert.are.equal(1, exec_js("return [0, 1].findIndex(x => x);"))
end)

it("findIndex with callback returning empty string is falsy (#243)", function()
  assert.are.equal(1, exec_js("return ['', 'a'].findIndex(x => x);"))
end)

it("findIndex with all falsy elements returns -1 (#243)", function()
  assert.are.equal(-1, exec_js("return [0].findIndex(x => x);"))
end)

it("findIndex does not skip holes", function()
  assert.are.equal(
    true,
    exec_js([=[
  var found = false;
  [1,,3].findIndex(function(x) { if (x === undefined) found = true; return false; });
  return found;
    ]=])
  )
end)

it("findIndex on empty array returns -1", function()
  assert.are.equal(-1, exec_js("return [].findIndex(function() { return true; });"))
end)

-- ============================================================================
-- Array.prototype.forEach
-- ============================================================================

it("forEach basic iteration", function()
  local result = exec_js([=[
    var result = [];
    [1, 2, 3].forEach(function(x) { result.push(x * 2); });
    return result;
  ]=])
  assert.are.equal(3, result.length)
  assert.are.equal(2, result[1])
  assert.are.equal(4, result[2])
  assert.are.equal(6, result[3])
end)

it("forEach with index argument", function()
  local result = exec_js([=[
    var result = [];
    [10, 20, 30].forEach(function(x, i) { result.push(i); });
    return result;
  ]=])
  assert.are.equal(3, result.length)
  assert.are.equal(0, result[1])
  assert.are.equal(1, result[2])
  assert.are.equal(2, result[3])
end)

it("forEach with array argument", function()
  local result = exec_js([=[
    var result = [];
    [1, 2].forEach(function(x, i, a) { result.push(a.length); });
    return result;
  ]=])
  assert.are.equal(2, result.length)
  assert.are.equal(2, result[1])
  assert.are.equal(2, result[2])
end)

it("forEach with thisArg", function()
  local result = exec_js([[
    var ctx = { mult: 10 };
    var result = [];
    [1, 2, 3].forEach(function(x) { result.push(x * this.mult); }, ctx);
    return result;
  ]])
  assert.are.equal(3, result.length)
  assert.are.equal(10, result[1])
  assert.are.equal(20, result[2])
  assert.are.equal(30, result[3])
end)

it("forEach returns undefined", function()
  assert.are.equal(true, exec_js("return [1, 2, 3].forEach(function() {}) === undefined;"))
end)

it("forEach on empty array does nothing", function()
  local result = exec_js([=[
    var count = 0;
    [].forEach(function() { count++; });
    return count;
  ]=])
  assert.are.equal(0, result)
end)

it("forEach skips holes in sparse array", function()
  local result = exec_js([=[
    var result = [];
    [1,,3].forEach(function(x) { result.push(x); });
    return result;
  ]=])
  assert.are.equal(2, result.length)
  assert.are.equal(1, result[1])
  assert.are.equal(3, result[2])
end)

it("forEach throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].forEach(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("forEach throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].forEach();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("forEach with arrow function callback", function()
  local result = exec_js([=[
    var result = [];
    [1, 2, 3].forEach(x => result.push(x * 2));
    return result;
  ]=])
  assert.are.equal(3, result.length)
  assert.are.equal(2, result[1])
  assert.are.equal(4, result[2])
  assert.are.equal(6, result[3])
end)

-- ============================================================================
-- Array.prototype.filter
-- ============================================================================

it("filter basic filtering", function()
  local arr = exec_js("return [1, 2, 3, 4].filter(function(x) { return x > 2; });")
  assert.are.equal(2, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(4, arr[2])
end)

it("filter with index argument", function()
  local arr = exec_js("return [10, 20, 30].filter(function(x, i) { return i > 0; });")
  assert.are.equal(2, arr.length)
  assert.are.equal(20, arr[1])
  assert.are.equal(30, arr[2])
end)

it("filter with array argument", function()
  local arr = exec_js("return [1, 2, 3].filter(function(x, i, a) { return x >= a.length; });")
  assert.are.equal(1, arr.length)
  assert.are.equal(3, arr[1])
end)

it("filter with thisArg", function()
  local arr = exec_js([[
    var ctx = { threshold: 2 };
    return [1, 2, 3, 4].filter(function(x) { return x > this.threshold; }, ctx);
  ]])
  assert.are.equal(2, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(4, arr[2])
end)

it("filter returns new array", function()
  local arr = exec_js([=[
    var orig = [1, 2, 3];
    var filtered = orig.filter(function(x) { return x > 1; });
    return [orig.length, filtered.length];
  ]=])
  assert.are.equal(3, arr[1])
  assert.are.equal(2, arr[2])
end)

it("filter on empty array", function()
  local arr = exec_js("return [].filter(function(x) { return true; });")
  assert.are.equal(0, arr.length)
end)

it("filter skips holes in sparse array", function()
  local result = exec_js([=[
    var result = [];
    [1,,3].filter(function(x) { result.push(x); return true; });
    return result;
  ]=])
  assert.are.equal(2, result.length)
  assert.are.equal(1, result[1])
  assert.are.equal(3, result[2])
end)

it("filter throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].filter(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("filter throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].filter();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("filter with arrow function callback", function()
  local arr = exec_js("return [1, 2, 3, 4].filter(x => x % 2 === 0);")
  assert.are.equal(2, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(4, arr[2])
end)

it("filter uses _ljs_to_boolean for callback result (#243)", function()
  local arr = exec_js("return [0, 1, '', 'a', null, 2].filter(x => x);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal("a", arr[2])
  assert.are.equal(2, arr[3])
end)

-- ============================================================================
-- Array.prototype.reduce
-- ============================================================================

it("reduce basic sum", function()
  assert.are.equal(6, exec_js("return [1, 2, 3].reduce(function(acc, x) { return acc + x; });"))
end)

it("reduce with initialValue", function()
  assert.are.equal(
    16,
    exec_js("return [1, 2, 3].reduce(function(acc, x) { return acc + x; }, 10);")
  )
end)

it("reduce with index argument", function()
  assert.are.equal(
    3,
    exec_js("return [10, 20, 30].reduce(function(acc, x, i) { return acc + i; }, 0);")
  )
end)

it("reduce with array argument", function()
  assert.are.equal(
    3,
    exec_js("return [1, 2, 3].reduce(function(acc, x, i, a) { return a.length; }, 0);")
  )
end)

it("reduce on empty array with initialValue returns initialValue", function()
  assert.are.equal(42, exec_js("return [].reduce(function() {}, 42);"))
end)

it("reduce on single element without initialValue returns element", function()
  assert.are.equal(7, exec_js("return [7].reduce(function() {});"))
end)

it("reduce throws TypeError on empty array without initialValue", function()
  local ok, err = pcall(exec_js, "return [].reduce(function() {});")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("reduce skips holes in sparse array", function()
  assert.are.equal(4, exec_js("return [1,,3].reduce(function(acc, x) { return acc + x; });"))
end)

it("reduce throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].reduce(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("reduce throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].reduce();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("reduce with arrow function callback", function()
  assert.are.equal(6, exec_js("return [1, 2, 3].reduce((acc, x) => acc + x);"))
end)

it("reduce sparse array finds first present element as initial accumulator", function()
  assert.are.equal(5, exec_js("return [,2,3].reduce(function(acc, x) { return acc + x; });"))
end)

-- ============================================================================
-- Array.prototype.reduceRight
-- ============================================================================

it("reduceRight basic sum right-to-left", function()
  assert.are.equal(
    6,
    exec_js("return [1, 2, 3].reduceRight(function(acc, x) { return acc + x; });")
  )
end)

it("reduceRight with initialValue", function()
  assert.are.equal(
    16,
    exec_js("return [1, 2, 3].reduceRight(function(acc, x) { return acc + x; }, 10);")
  )
end)

it("reduceRight iterates indices in descending order", function()
  assert.are.equal(
    3,
    exec_js("return [10, 20, 30].reduceRight(function(acc, x, i) { return acc + i; }, 0);")
  )
end)

it("reduceRight passes array as fourth argument", function()
  assert.are.equal(
    3,
    exec_js("return [1, 2, 3].reduceRight(function(acc, x, i, a) { return a.length; }, 0);")
  )
end)

it("reduceRight empty array with initialValue returns initialValue", function()
  assert.are.equal(42, exec_js("return [].reduceRight(function() {}, 42);"))
end)

it("reduceRight single element without initialValue returns element", function()
  assert.are.equal(7, exec_js("return [7].reduceRight(function() {});"))
end)

it("reduceRight throws TypeError on empty array without initialValue", function()
  local ok, err = pcall(exec_js, "return [].reduceRight(function() {});")
  assert.are.equal(false, ok)
end)

it("reduceRight skips holes in sparse array", function()
  assert.are.equal(4, exec_js("return [1,,3].reduceRight(function(acc, x) { return acc + x; });"))
end)

it("reduceRight throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].reduceRight(42);")
  assert.are.equal(false, ok)
end)

it("reduceRight throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].reduceRight();")
  assert.are.equal(false, ok)
end)

it("reduceRight sparse array finds last present element as initial accumulator", function()
  assert.are.equal(3, exec_js("return [1,2,].reduceRight(function(acc, x) { return acc + x; });"))
end)

-- ============================================================================
-- Array.prototype.keys
-- ============================================================================

it("keys returns iterator with next method", function()
  local it = exec_js("return [10, 20, 30].keys();")
  assert.are.equal(true, type(it.next) == "table" or type(it.next) == "function")
end)

it("keys iterator yields indices", function()
  local it = exec_js("return [10, 20, 30].keys();")
  local r1 = it.next()
  assert.are.equal(0, r1.value)
  assert.are.equal(false, r1.done)
  local r2 = it.next()
  assert.are.equal(1, r2.value)
  assert.are.equal(false, r2.done)
  local r3 = it.next()
  assert.are.equal(2, r3.value)
  assert.are.equal(false, r3.done)
  local r4 = it.next()
  assert.are.equal(true, r4.done)
end)

it("keys on empty array returns immediately done iterator", function()
  local it = exec_js("return [].keys();")
  local r = it.next()
  assert.are.equal(true, r.done)
end)

-- ============================================================================
-- Array.prototype.values
-- ============================================================================

it("values returns iterator with next method", function()
  local it = exec_js("return [10, 20, 30].values();")
  assert.are.equal(true, type(it.next) == "table" or type(it.next) == "function")
end)

it("values iterator yields element values", function()
  local it = exec_js("return [10, 20, 30].values();")
  local r1 = it.next()
  assert.are.equal(10, r1.value)
  assert.are.equal(false, r1.done)
  local r2 = it.next()
  assert.are.equal(20, r2.value)
  assert.are.equal(false, r2.done)
  local r3 = it.next()
  assert.are.equal(30, r3.value)
  assert.are.equal(false, r3.done)
  local r4 = it.next()
  assert.are.equal(true, r4.done)
end)

it("values on empty array returns immediately done iterator", function()
  local it = exec_js("return [].values();")
  local r = it.next()
  assert.are.equal(true, r.done)
end)

-- ============================================================================
-- Array.prototype.entries
-- ============================================================================

it("entries returns iterator with next method", function()
  local it = exec_js("return [10, 20, 30].entries();")
  assert.are.equal(true, type(it.next) == "table" or type(it.next) == "function")
end)

it("entries iterator yields [index, value] pairs", function()
  local it = exec_js("return [10, 20, 30].entries();")
  local r1 = it.next()
  assert.are.equal(false, r1.done)
  assert.are.equal(0, r1.value[1])
  assert.are.equal(10, r1.value[2])
  assert.are.equal(2, r1.value.length)
  local r2 = it.next()
  assert.are.equal(false, r2.done)
  assert.are.equal(1, r2.value[1])
  assert.are.equal(20, r2.value[2])
  local r3 = it.next()
  assert.are.equal(false, r3.done)
  assert.are.equal(2, r3.value[1])
  assert.are.equal(30, r3.value[2])
  local r4 = it.next()
  assert.are.equal(true, r4.done)
end)

it("entries on empty array returns immediately done iterator", function()
  local it = exec_js("return [].entries();")
  local r = it.next()
  assert.are.equal(true, r.done)
end)

-- ============================================================================
-- Array.prototype.flat
-- ============================================================================

it("flat basic flatten one level", function()
  local arr = exec_js("return [1, [2, 3], 4].flat();")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
end)

it("flat with depth 2", function()
  local arr = exec_js("return [1, [2, [3]]].flat(2);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("flat default depth is 1", function()
  local arr = exec_js("return [1, [2, [3]]].flat();")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal("table", type(arr[3]))
end)

it("flat(undefined) uses default depth 1", function()
  local arr = exec_js("return [1, [2, [3]]].flat(undefined);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal("table", type(arr[3]))
end)

it("flat(null) uses depth 0", function()
  local arr = exec_js("return [1, [2, [3]]].flat(null);")
  assert.are.equal(2, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal("table", type(arr[2]))
end)

it("flat with depth 0 returns shallow copy", function()
  local arr = exec_js("return [1, [2, 3]].flat(0);")
  assert.are.equal(2, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal("table", type(arr[2]))
end)

it("flat deeply nested with Infinity", function()
  local arr = exec_js("return [1, [2, [3, [4]]]].flat(Infinity);")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
end)

it("flat on empty array", function()
  local arr = exec_js("return [].flat();")
  assert.are.equal(0, arr.length)
end)

it("flat skips holes in sparse array", function()
  local arr = exec_js("return [1,,3].flat();")
  assert.are.equal(2, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(3, arr[2])
end)

it("flat negative depth treated as 0", function()
  local arr = exec_js("return [1, [2, 3]].flat(-1);")
  assert.are.equal(2, arr.length)
  assert.are.equal("table", type(arr[2]))
end)

it("flat returns new array", function()
  local arr = exec_js([=[
    var orig = [1, [2, 3]];
    var flat = orig.flat();
    return [orig.length, flat.length];
  ]=])
  assert.are.equal(2, arr[1])
  assert.are.equal(3, arr[2])
end)

-- ============================================================================
-- Array.prototype.flatMap
-- ============================================================================

it("flatMap basic map and flatten", function()
  local arr = exec_js("return [1, 2, 3].flatMap(function(x) { return [x, x * 2]; });")
  assert.are.equal(6, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(2, arr[3])
  assert.are.equal(4, arr[4])
  assert.are.equal(3, arr[5])
  assert.are.equal(6, arr[6])
end)

it("flatMap with non-array return values", function()
  local arr = exec_js("return [1, 2, 3].flatMap(function(x) { return x; });")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("flatMap with thisArg", function()
  local arr = exec_js([[
    var ctx = { mult: 10 };
    return [1, 2].flatMap(function(x) { return [x * this.mult]; }, ctx);
  ]])
  assert.are.equal(2, arr.length)
  assert.are.equal(10, arr[1])
  assert.are.equal(20, arr[2])
end)

it("flatMap with index argument", function()
  local arr = exec_js("return [10, 20].flatMap(function(x, i) { return [x, i]; });")
  assert.are.equal(4, arr.length)
  assert.are.equal(10, arr[1])
  assert.are.equal(0, arr[2])
  assert.are.equal(20, arr[3])
  assert.are.equal(1, arr[4])
end)

it("flatMap on empty array", function()
  local arr = exec_js("return [].flatMap(function(x) { return [x]; });")
  assert.are.equal(0, arr.length)
end)

it("flatMap skips holes in sparse array", function()
  local arr = exec_js("return [1,,3].flatMap(function(x) { return [x]; });")
  assert.are.equal(2, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(3, arr[2])
end)

it("flatMap throws TypeError on non-function", function()
  local ok, err = pcall(exec_js, "return [].flatMap(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("flatMap throws TypeError on missing callback", function()
  local ok, err = pcall(exec_js, "return [].flatMap();")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("flatMap with arrow function callback", function()
  local arr = exec_js("return [1, 2, 3].flatMap(x => [x, x * 2]);")
  assert.are.equal(6, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(2, arr[3])
  assert.are.equal(4, arr[4])
  assert.are.equal(3, arr[5])
  assert.are.equal(6, arr[6])
end)

-- ============================================================================
-- Array.prototype.reverse
-- ============================================================================

it("reverse basic", function()
  local arr = exec_js("return [1, 2, 3].reverse();")
  assert.are.equal(3, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(1, arr[3])
end)

it("reverse returns same reference", function()
  local arr = exec_js([=[
    var a = [1, 2, 3];
    var r = a.reverse();
    return a === r;
  ]=])
  assert.are.equal(true, arr)
end)

it("reverse empty array", function()
  local arr = exec_js("return [].reverse();")
  assert.are.equal(0, arr.length)
end)

it("reverse single element", function()
  local arr = exec_js("return [42].reverse();")
  assert.are.equal(1, arr.length)
  assert.are.equal(42, arr[1])
end)

it("reverse even length", function()
  local arr = exec_js("return [1, 2, 3, 4].reverse();")
  assert.are.equal(4, arr.length)
  assert.are.equal(4, arr[1])
  assert.are.equal(3, arr[2])
  assert.are.equal(2, arr[3])
  assert.are.equal(1, arr[4])
end)

it("reverse sparse array", function()
  local arr = exec_js("return [1,,3].reverse();")
  assert.are.equal(3, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(true, exec_js("return [1,,3].reverse()[1] === undefined;"))
  assert.are.equal(1, arr[3])
end)

-- ============================================================================
-- Array.prototype.fill
-- ============================================================================

it("fill basic", function()
  local arr = exec_js("return [1, 2, 3].fill(0);")
  assert.are.equal(3, arr.length)
  assert.are.equal(0, arr[1])
  assert.are.equal(0, arr[2])
  assert.are.equal(0, arr[3])
end)

it("fill with start", function()
  local arr = exec_js("return [1, 2, 3, 4].fill(0, 2);")
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(0, arr[3])
  assert.are.equal(0, arr[4])
end)

it("fill with start and end", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].fill(0, 1, 3);")
  assert.are.equal(1, arr[1])
  assert.are.equal(0, arr[2])
  assert.are.equal(0, arr[3])
  assert.are.equal(4, arr[4])
  assert.are.equal(5, arr[5])
end)

it("fill with negative start", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].fill(0, -3);")
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(0, arr[3])
  assert.are.equal(0, arr[4])
  assert.are.equal(0, arr[5])
end)

it("fill with negative end", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].fill(0, 1, -1);")
  assert.are.equal(1, arr[1])
  assert.are.equal(0, arr[2])
  assert.are.equal(0, arr[3])
  assert.are.equal(0, arr[4])
  assert.are.equal(5, arr[5])
end)

it("fill returns same reference", function()
  local arr = exec_js([=[
    var a = [1, 2, 3];
    var r = a.fill(0);
    return a === r;
  ]=])
  assert.are.equal(true, arr)
end)

it("fill on empty array", function()
  local arr = exec_js("return [].fill(0);")
  assert.are.equal(0, arr.length)
end)

-- ============================================================================
-- Array.prototype.copyWithin
-- ============================================================================

it("copyWithin basic forward copy", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].copyWithin(0, 3);")
  assert.are.equal(5, arr.length)
  assert.are.equal(4, arr[1])
  assert.are.equal(5, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
  assert.are.equal(5, arr[5])
end)

it("copyWithin with target and start and end", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].copyWithin(0, 3, 4);")
  assert.are.equal(4, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
  assert.are.equal(5, arr[5])
end)

it("copyWithin with negative indices", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].copyWithin(-2, -3);")
  assert.are.equal(3, arr[4])
  assert.are.equal(4, arr[5])
end)

it("copyWithin with overlap copies correctly", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].copyWithin(1, 0, 3);")
  assert.are.equal(1, arr[1])
  assert.are.equal(1, arr[2])
  assert.are.equal(2, arr[3])
  assert.are.equal(3, arr[4])
  assert.are.equal(5, arr[5])
end)

it("copyWithin returns same reference", function()
  assert.are.equal(
    true,
    exec_js([[
    var a = [1, 2, 3];
    return a.copyWithin(0, 1) === a;
  ]])
  )
end)

it("copyWithin on empty array", function()
  local arr = exec_js("return [].copyWithin(0, 0);")
  assert.are.equal(0, arr.length)
end)

it("copyWithin with target beyond length does nothing", function()
  local arr = exec_js("return [1, 2, 3].copyWithin(5, 0);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
end)

it("copyWithin with sparse array", function()
  local arr = exec_js("var a = [1, , 3, , 5]; return a.copyWithin(0, 2);")
  assert.are.equal(5, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(nil, rawget(arr, 2))
  assert.are.equal(5, arr[3])
end)

-- ============================================================================
-- Array.prototype.shift
-- ============================================================================

it("shift removes and returns first element", function()
  local val = exec_js("return [1, 2, 3].shift();")
  assert.are.equal(1, val)
end)

it("shift reduces length", function()
  local arr = exec_js([=[
    var a = [1, 2, 3];
    a.shift();
    return a;
  ]=])
  assert.are.equal(2, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(3, arr[2])
end)

it("shift on empty returns undefined", function()
  assert.are.equal(true, exec_js("return [].shift() === undefined;"))
end)

it("shift single element", function()
  local arr = exec_js([=[
    var a = [42];
    a.shift();
    return a;
  ]=])
  assert.are.equal(0, arr.length)
end)

it("shift sparse array", function()
  local arr = exec_js([=[
    var a = [1,,3];
    a.shift();
    return a;
  ]=])
  assert.are.equal(2, arr.length)
  assert.are.equal(true, exec_js("var a=[1,,3]; a.shift(); return a[0]===undefined;"))
  assert.are.equal(3, arr[2])
end)

-- ============================================================================
-- Array.prototype.unshift
-- ============================================================================

it("unshift prepends element", function()
  local arr = exec_js([=[
    var a = [2, 3];
    a.unshift(1);
    return a;
  ]=])
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("unshift returns new length", function()
  assert.are.equal(3, exec_js("return [2, 3].unshift(1);"))
end)

it("unshift with multiple args", function()
  local arr = exec_js([=[
    var a = [4, 5];
    a.unshift(1, 2, 3);
    return a;
  ]=])
  assert.are.equal(5, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
  assert.are.equal(5, arr[5])
end)

it("unshift with no args returns length", function()
  assert.are.equal(3, exec_js("return [1, 2, 3].unshift();"))
end)

it("unshift on empty array", function()
  local arr = exec_js([=[
    var a = [];
    a.unshift(1);
    return a;
  ]=])
  assert.are.equal(1, arr.length)
  assert.are.equal(1, arr[1])
end)

it("unshift on sparse array", function()
  local arr = exec_js([=[
    var a = [,,3];
    a.unshift(0);
    return a;
  ]=])
  assert.are.equal(4, arr.length)
  assert.are.equal(0, arr[1])
  assert.are.equal(
    true,
    exec_js("var a=[,,3]; a.unshift(0); return a[1]===undefined && a[2]===undefined;")
  )
  assert.are.equal(3, arr[4])
end)

-- ============================================================================
-- Array.prototype.splice
-- ============================================================================

it("splice delete only", function()
  local arr = exec_js([=[
    var a = [1, 2, 3, 4, 5];
    a.splice(1, 2);
    return a;
  ]=])
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(4, arr[2])
  assert.are.equal(5, arr[3])
end)

it("splice returns deleted elements", function()
  local arr = exec_js("return [1, 2, 3, 4, 5].splice(1, 2);")
  assert.are.equal(2, arr.length)
  assert.are.equal(2, arr[1])
  assert.are.equal(3, arr[2])
end)

it("splice insert only", function()
  local arr = exec_js([=[
    var a = [1, 4];
    a.splice(1, 0, 2, 3);
    return a;
  ]=])
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(4, arr[4])
end)

it("splice delete and insert", function()
  local arr = exec_js([=[
    var a = [1, 2, 5];
    a.splice(1, 1, 3, 4);
    return a;
  ]=])
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(3, arr[2])
  assert.are.equal(4, arr[3])
  assert.are.equal(5, arr[4])
end)

it("splice negative start", function()
  local arr = exec_js([=[
    var a = [1, 2, 3, 4, 5];
    a.splice(-2, 1);
    return a;
  ]=])
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(5, arr[4])
end)

it("splice deleteCount exceeds remaining", function()
  local arr = exec_js([=[
    var a = [1, 2, 3];
    a.splice(1, 100);
    return a;
  ]=])
  assert.are.equal(1, arr.length)
  assert.are.equal(1, arr[1])
end)

it("splice no args", function()
  local arr = exec_js([=[
    var a = [1, 2, 3];
    a.splice();
    return a;
  ]=])
  assert.are.equal(3, arr.length)
end)

it("splice with no deleteCount", function()
  local arr = exec_js([=[
    var a = [1, 2, 3];
    a.splice(1);
    return a;
  ]=])
  assert.are.equal(1, arr.length)
  assert.are.equal(1, arr[1])
end)

it("splice at end inserts", function()
  local arr = exec_js([=[
    var a = [1, 2];
    a.splice(2, 0, 3);
    return a;
  ]=])
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("splice throws RangeError when length >= 2^32 (#1186)", function()
  local ok, err = pcall(eval_js, "Array.prototype.splice.call({0:12,length:4294967296}, 0)")
  assert(not ok, "expected RangeError")
  assert(err.name == "RangeError", "expected RangeError in: " .. tostring(err.name))
end)

-- ============================================================================
-- Array.prototype.sort
-- ============================================================================

it("sort with numeric comparator", function()
  local arr = exec_js([=[
    return [3, 1, 2].sort(function(a, b) { return a - b; });
  ]=])
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("sort default string comparison", function()
  local arr = exec_js("return [3, 1, 10, 2].sort();")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(10, arr[2])
  assert.are.equal(2, arr[3])
  assert.are.equal(3, arr[4])
end)

it("sort empty array", function()
  local arr = exec_js("return [].sort();")
  assert.are.equal(0, arr.length)
end)

it("sort single element", function()
  local arr = exec_js("return [42].sort();")
  assert.are.equal(1, arr.length)
  assert.are.equal(42, arr[1])
end)

it("sort returns same reference", function()
  local arr = exec_js([=[
    var a = [3, 1, 2];
    var r = a.sort();
    return a === r;
  ]=])
  assert.are.equal(true, arr)
end)

it("sort stability", function()
  local arr = exec_js([=[
    var items = [
      { name: 'a', val: 1 },
      { name: 'b', val: 1 },
      { name: 'c', val: 2 },
      { name: 'd', val: 2 }
    ];
    items.sort(function(a, b) { return a.val - b.val; });
    return [items[0].name, items[1].name, items[2].name, items[3].name];
  ]=])
  assert.are.equal("a", arr[1])
  assert.are.equal("b", arr[2])
  assert.are.equal("c", arr[3])
  assert.are.equal("d", arr[4])
end)

it("sort sparse array removes holes", function()
  local arr = exec_js([=[
    var a = [3,,1,,2];
    a.sort();
    return a;
  ]=])
  assert.are.equal(5, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(
    true,
    exec_js("var a=[3,,1,,2]; a.sort(); return a[3]===undefined && a[4]===undefined;")
  )
end)

it("sort throws TypeError on non-callable comparator", function()
  local ok, err = pcall(exec_js, "return [].sort(42);")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
end)

it("sort comparator returning NaN treated as 0", function()
  local arr = exec_js([=[
    return [1, 2, 3].sort(function() { return NaN; });
  ]=])
  assert.are.equal(3, arr.length)
end)

it("sort with arrow function comparator", function()
  local arr = exec_js("return [3, 1, 2].sort((a, b) => a - b);")
  assert.are.equal(3, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
end)

it("sort strings default", function()
  local arr = exec_js("return ['banana', 'apple', 'cherry'].sort();")
  assert.are.equal(3, arr.length)
  assert.are.equal("apple", arr[1])
  assert.are.equal("banana", arr[2])
  assert.are.equal("cherry", arr[3])
end)

it("sort with no comparator on mixed numbers", function()
  local arr = exec_js("return [10, 2, 30, 1].sort();")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(10, arr[2])
  assert.are.equal(2, arr[3])
  assert.are.equal(30, arr[4])
end)

it("sort moves undefined to end with numbers", function()
  local arr = exec_js("return [3, undefined, 1, 2].sort();")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(3, arr[3])
  assert.are.equal(true, exec_js("return [3, undefined, 1, 2].sort()[4] === undefined;"))
end)

it("sort moves multiple undefined to end", function()
  local arr = exec_js("return [undefined, 3, undefined, 1].sort();")
  assert.are.equal(4, arr.length)
  assert.are.equal(1, arr[1])
  assert.are.equal(3, arr[2])
  assert.are.equal(
    true,
    exec_js("var a=[undefined,3,undefined,1].sort(); return a[3]===undefined && a[4]===undefined;")
  )
end)

it("sort moves undefined to end with custom comparator", function()
  local arr = exec_js("return [3, undefined, 1, 2].sort(function(a, b) { return b - a; });")
  assert.are.equal(4, arr.length)
  assert.are.equal(3, arr[1])
  assert.are.equal(2, arr[2])
  assert.are.equal(1, arr[3])
  assert.are.equal(
    true,
    exec_js("return [3, undefined, 1, 2].sort(function(a,b){return b-a;})[4] === undefined;")
  )
end)

it("sort moves undefined to end with string values", function()
  local arr = exec_js('return ["zzzz", undefined, "a"].sort();')
  assert.are.equal(3, arr.length)
  assert.are.equal("a", arr[1])
  assert.are.equal("zzzz", arr[2])
  assert.are.equal(true, exec_js('return ["zzzz", undefined, "a"].sort()[3] === undefined;'))
end)

-- ============================================================================
-- Code generation checks
-- ============================================================================

it("member call emits _ljs_call_member", function()
  local code = transpile_js("arr.push(1);")
  assert(code:find("_ljs_call_member"), "expected _ljs_call_member in output")
end)

it("new emits _ljs_new", function()
  local code = transpile_js("new Array(1, 2);")
  assert(code:find("_ljs_new"), "expected _ljs_new in output")
end)

-- ============================================================================
-- Object.prototype.toLocaleString
-- ============================================================================

it("Object.prototype.toLocaleString delegates to toString", function()
  assert.are.equal("[object Object]", exec_js("return ({}).toLocaleString();"))
end)

it("Object.prototype.toLocaleString uses custom toString", function()
  assert.are.equal(
    "custom",
    exec_js("return ({toString: function() { return 'custom'; }}).toLocaleString();")
  )
end)

-- ============================================================================
-- Array.prototype.toLocaleString
-- ============================================================================

it("toLocaleString basic", function()
  assert.are.equal("1,2,3", exec_js("return [1, 2, 3].toLocaleString();"))
end)

it("toLocaleString empty array", function()
  assert.are.equal("", exec_js("return [].toLocaleString();"))
end)

it("toLocaleString single element", function()
  assert.are.equal("42", exec_js("return [42].toLocaleString();"))
end)

it("toLocaleString mixed types", function()
  assert.are.equal("1,two,true", exec_js("return [1, 'two', true].toLocaleString();"))
end)

it("toLocaleString with null and undefined", function()
  assert.are.equal("1,,,3", exec_js("return [1, null, undefined, 3].toLocaleString();"))
end)

it("toLocaleString sparse array", function()
  assert.are.equal("1,,3", exec_js("var a = [1, , 3]; return a.toLocaleString();"))
end)

it("toLocaleString nested arrays", function()
  assert.are.equal("1,2,3,4", exec_js("return [[1,2],[3,4]].toLocaleString();"))
end)

it("toLocaleString with object having toString", function()
  assert.are.equal(
    "a",
    exec_js("return [{toString: function() { return 'a'; }}].toLocaleString();")
  )
end)

it("toLocaleString generic call", function()
  local out = exec_js([[
    var obj = {};
    obj[0] = 'a'; obj[1] = 'b'; obj[2] = 'c';
    obj.length = 3;
    return Array.prototype.toLocaleString.call(obj);
  ]])
  assert.are.equal("a,b,c", out)
end)

-- ============================================================================
-- for-in on arrays (#289)
-- ============================================================================

it("for-in on array yields 0-based keys (#289)", function()
  assert.are.equal(
    "012",
    exec_js([[
  var r = "";
  for (var k in [10, 20, 30]) { r += k; }
  return r;
    ]])
  )
end)

it("for-in on single-element array (#289)", function()
  assert.are.equal(
    "0",
    exec_js([[
  var r = "";
  for (var k in [10]) { r += k; }
  return r;
    ]])
  )
end)

it("for-in on sparse array yields only existing keys (#289)", function()
  assert.are.equal(
    "5",
    exec_js([[
  var arr = []; arr[5] = 'x';
  var r = "";
  for (var k in arr) { r += k; }
  return r;
    ]])
  )
end)

it("for-in on empty array yields nothing (#289)", function()
  assert.are.equal(
    "",
    exec_js([[
  var r = "";
  for (var k in []) { r += k; }
  return r;
    ]])
  )
end)

it("for-in on object still works (#289)", function()
  local result = exec_js([[
    var keys = [];
    for (var k in {a: 1, b: 2}) { keys.push(k); }
    keys.sort();
    return keys.join(",");
  ]])
  assert.are.equal("a,b", result)
end)

-- ============================================================================
-- for-in on strings (#350)
-- ============================================================================

it("for-in on string yields 0-based keys (#350)", function()
  assert.are.equal(
    "012",
    exec_js([[
  var r = "";
  for (var k in "abc") { r += k; }
  return r;
    ]])
  )
end)

it("for-in on single-char string (#350)", function()
  assert.are.equal(
    "0",
    exec_js([[
  var r = "";
  for (var k in "x") { r += k; }
  return r;
    ]])
  )
end)

it("for-in on empty string yields nothing (#350)", function()
  assert.are.equal(
    "",
    exec_js([[
  var r = "";
  for (var k in "") { r += k; }
  return r;
    ]])
  )
end)

it("for-in on string variable (#350)", function()
  assert.are.equal(
    "01234",
    exec_js([[
  var s = "hello";
  var r = "";
  for (var k in s) { r += k; }
  return r;
    ]])
  )
end)

-- for-in on boxed strings (#393)
-- ============================================================================

it("for-in on new String yields index keys (#393)", function()
  assert.are.equal(
    "012",
    exec_js([[
  var r = "";
  for (var k in new String("abc")) { r += k; }
  return r;
    ]])
  )
end)

it("for-in on new String with extra property (#393)", function()
  assert.are.equal(
    "012custom",
    exec_js([[
  var s = new String("abc");
  s.custom = "x";
  var r = "";
  for (var k in s) { r += k; }
  return r;
    ]])
  )
end)

it("for-in on new String('') yields nothing (#393)", function()
  assert.are.equal(
    "",
    exec_js([[
  var r = "";
  for (var k in new String("")) { r += k; }
  return r;
    ]])
  )
end)

-- ============================================================================
-- for-in insertion order on object literals (#824)
-- ============================================================================

it("for-in on object literal preserves insertion order (#824)", function()
  assert.are.equal(
    "x,y,zoom",
    exec_js([[
    var keys = [];
    for (var k in {x: 1, y: 2, zoom: 3}) { keys.push(k); }
    return keys.join(",");
  ]])
  )
end)

it("for-in on empty object literal yields nothing (#824)", function()
  assert.are.equal(
    "",
    exec_js([[
    var r = "";
    for (var k in {}) { r += k; }
    return r;
  ]])
  )
end)

it("for-in on single-property object literal (#824)", function()
  assert.are.equal(
    "a",
    exec_js([[
    var keys = [];
    for (var k in {a: 42}) { keys.push(k); }
    return keys.join(",");
  ]])
  )
end)

it("for-in on object literal with non-alphabetical keys preserves order (#824)", function()
  assert.are.equal(
    "b,a,c",
    exec_js([[
    var keys = [];
    for (var k in {b: 1, a: 2, c: 3}) { keys.push(k); }
    return keys.join(",");
  ]])
  )
end)

-- ============================================================================
-- Array-like objects: length coercion (ToLength) — #987
-- ============================================================================

describe("array-like objects (#987)", function()
  it("forEach with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      var result = [];
      Array.prototype.forEach.call(obj, function(v) { result.push(v); });
      return result.length === 2 && result[0] === "a" && result[1] === "b";
    ]])
    )
  end)

  it("map with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: 1, 1: 2, length: "2"};
      var result = Array.prototype.map.call(obj, function(v) { return v * 10; });
      return result.length === 2 && result[0] === 10 && result[1] === 20;
    ]])
    )
  end)

  it("filter with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: 1, 1: 2, 2: 3, length: "3"};
      var result = Array.prototype.filter.call(obj, function(v) { return v > 1; });
      return result.length === 2 && result[0] === 2 && result[1] === 3;
    ]])
    )
  end)

  it("reduce with string length", function()
    assert.are.equal(
      6,
      exec_js([[
      var obj = {0: 1, 1: 2, 2: 3, length: "3"};
      return Array.prototype.reduce.call(obj, function(a, b) { return a + b; });
    ]])
    )
  end)

  it("some with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: 1, 1: 2, length: "2"};
      return Array.prototype.some.call(obj, function(v) { return v > 1; });
    ]])
    )
  end)

  it("every with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: 1, 1: 2, length: "2"};
      return Array.prototype.every.call(obj, function(v) { return v > 0; });
    ]])
    )
  end)

  it("indexOf with string length", function()
    assert.are.equal(
      1,
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      return Array.prototype.indexOf.call(obj, "b");
    ]])
    )
  end)

  it("includes with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      return Array.prototype.includes.call(obj, "b");
    ]])
    )
  end)

  it("find with string length", function()
    assert.are.equal(
      2,
      exec_js([[
      var obj = {0: 1, 1: 2, length: "2"};
      return Array.prototype.find.call(obj, function(v) { return v > 1; });
    ]])
    )
  end)

  it("findIndex with string length", function()
    assert.are.equal(
      1,
      exec_js([[
      var obj = {0: 1, 1: 2, length: "2"};
      return Array.prototype.findIndex.call(obj, function(v) { return v > 1; });
    ]])
    )
  end)

  it("slice with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: "a", 1: "b", 2: "c", length: "3"};
      var result = Array.prototype.slice.call(obj, 1);
      return result.length === 2 && result[0] === "b" && result[1] === "c";
    ]])
    )
  end)

  it("reverse with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      Array.prototype.reverse.call(obj);
      return obj[0] === "b" && obj[1] === "a";
    ]])
    )
  end)

  it("join with string length", function()
    assert.are.equal(
      "a,b",
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      return Array.prototype.join.call(obj);
    ]])
    )
  end)

  it("push with undefined length (array-like)", function()
    assert.are.equal(
      1,
      exec_js([[
      var obj = {0: "a", 1: "b"};
      return Array.prototype.push.call(obj, "c");
    ]])
    )
  end)

  it("pop with string length", function()
    assert.are.equal(
      "b",
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      return Array.prototype.pop.call(obj);
    ]])
    )
  end)

  it("at with string length", function()
    assert.are.equal(
      "b",
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      return Array.prototype.at.call(obj, 1);
    ]])
    )
  end)

  it("fill with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      Array.prototype.fill.call(obj, "x");
      return obj[0] === "x" && obj[1] === "x";
    ]])
    )
  end)

  it("copyWithin with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: "a", 1: "b", 2: "c", length: "3"};
      Array.prototype.copyWithin.call(obj, 0, 1);
      return obj[0] === "b" && obj[1] === "c";
    ]])
    )
  end)

  it("shift with string length", function()
    assert.are.equal(
      "a",
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      return Array.prototype.shift.call(obj);
    ]])
    )
  end)

  it("unshift with string length", function()
    assert.are.equal(
      4,
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      return Array.prototype.unshift.call(obj, "x", "y");
    ]])
    )
  end)

  it("splice with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: "a", 1: "b", 2: "c", length: "3"};
      var removed = Array.prototype.splice.call(obj, 1, 1);
      return removed.length === 1 && removed[0] === "b";
    ]])
    )
  end)

  it("sort with string length", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: 3, 1: 1, 2: 2, length: "3"};
      Array.prototype.sort.call(obj);
      return obj[0] === 1 && obj[1] === 2 && obj[2] === 3;
    ]])
    )
  end)

  it("flat with string length on inner array", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: 1, 1: 2, length: "2"};
      var result = Array.prototype.flat.call(obj);
      return result.length === 2 && result[0] === 1 && result[1] === 2;
    ]])
    )
  end)

  it("reduceRight with string length", function()
    assert.are.equal(
      6,
      exec_js([[
      var obj = {0: 1, 1: 2, 2: 3, length: "3"};
      return Array.prototype.reduceRight.call(obj, function(a, b) { return a + b; });
    ]])
    )
  end)

  it("lastIndexOf with string length", function()
    assert.are.equal(
      2,
      exec_js([[
      var obj = {0: "a", 1: "b", 2: "a", length: "3"};
      return Array.prototype.lastIndexOf.call(obj, "a");
    ]])
    )
  end)

  it("forEach with undefined length", function()
    assert.are.equal(
      0,
      exec_js([[
      var obj = {};
      var count = 0;
      Array.prototype.forEach.call(obj, function() { count++; });
      return count;
    ]])
    )
  end)

  it("Array.from with string length property", function()
    assert.are.equal(
      true,
      exec_js([[
      var obj = {0: "a", 1: "b", length: "2"};
      var arr = Array.from(obj);
      return arr.length === 2 && arr[0] === "a" && arr[1] === "b";
    ]])
    )
  end)

  it("forEach with length: null", function()
    assert.are.equal(
      0,
      exec_js([[
      var obj = {0: "a", length: null};
      var count = 0;
      Array.prototype.forEach.call(obj, function() { count++; });
      return count;
    ]])
    )
  end)

  it("forEach with length: NaN", function()
    assert.are.equal(
      0,
      exec_js([[
      var obj = {0: "a", length: 0/0};
      var count = 0;
      Array.prototype.forEach.call(obj, function() { count++; });
      return count;
    ]])
    )
  end)

  it("forEach with length: true", function()
    assert.are.equal(
      1,
      exec_js([[
      var obj = {0: "a", length: true};
      var count = 0;
      Array.prototype.forEach.call(obj, function() { count++; });
      return count;
    ]])
    )
  end)

  it('forEach with length: "-1"', function()
    assert.are.equal(
      0,
      exec_js([[
      var obj = {0: "a", length: "-1"};
      var count = 0;
      Array.prototype.forEach.call(obj, function() { count++; });
      return count;
    ]])
    )
  end)

  it("forEach with length: valueOf", function()
    assert.are.equal(
      2,
      exec_js([[
      var obj = {0: "a", 1: "b", length: {valueOf: function() { return 2; }}};
      var count = 0;
      Array.prototype.forEach.call(obj, function() { count++; });
      return count;
    ]])
    )
  end)
end)

describe("sparse array holes / prototype chain (#988)", function()
  it("every visits inherited Array.prototype property", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[1] = 42;
      var visited = [];
      var result = [, , ,].every(function(v, i) { visited.push(v); return true; });
      var ok = visited.length === 1 && visited[0] === 42;
      delete Array.prototype[1];
      return ok && result;
    ]=])
    )
  end)

  it("every skips holes without inherited property", function()
    assert.are.equal(
      true,
      exec_js([=[
      var visited = [];
      [1, , 3].every(function(v) { visited.push(v); return true; });
      return visited.length === 2 && visited[0] === 1 && visited[1] === 3;
    ]=])
    )
  end)

  it("some visits inherited Array.prototype property", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[1] = 42;
      var visited = [];
      var result = [, , ,].some(function(v) { visited.push(v); return v === 42; });
      var ok = visited.length === 1 && visited[0] === 42;
      delete Array.prototype[1];
      return ok && result;
    ]=])
    )
  end)

  it("forEach visits inherited Array.prototype property", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[1] = 42;
      var visited = [];
      [, , ,].forEach(function(v) { visited.push(v); });
      var ok = visited.length === 1 && visited[0] === 42;
      delete Array.prototype[1];
      return ok;
    ]=])
    )
  end)

  it("map visits inherited Array.prototype property", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[1] = 42;
      var result = [, , ,].map(function(v) { return v * 2; });
      var ok = result.length === 3 && result[0] === undefined && result[1] === 84 && result[2] === undefined;
      delete Array.prototype[1];
      return ok;
    ]=])
    )
  end)

  it("filter visits inherited Array.prototype property", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[1] = 42;
      var visited = [];
      var result = [, , ,].filter(function(v) { visited.push(v); return v > 0; });
      var ok = visited.length === 1 && visited[0] === 42 && result.length === 1 && result[0] === 42;
      delete Array.prototype[1];
      return ok;
    ]=])
    )
  end)

  it("reduce visits inherited Array.prototype property", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[1] = 42;
      var result = [, , ,].reduce(function(acc, v) { return acc + v; }, 0);
      delete Array.prototype[1];
      return result === 42;
    ]=])
    )
  end)

  it("reduce without initialValue uses inherited property as accumulator", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[0] = 10;
      var result = [, , ,].reduce(function(acc, v) { return acc + v; });
      delete Array.prototype[0];
      return result === 10;
    ]=])
    )
  end)

  it("reduceRight visits inherited Array.prototype property", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[1] = 42;
      var result = [, , ,].reduceRight(function(acc, v) { return acc + v; }, 0);
      delete Array.prototype[1];
      return result === 42;
    ]=])
    )
  end)

  it("reduceRight without initialValue uses inherited property as accumulator", function()
    assert.are.equal(
      true,
      exec_js([=[
      Array.prototype[2] = 10;
      var result = [, , ,].reduceRight(function(acc, v) { return acc + v; });
      delete Array.prototype[2];
      return result === 10;
    ]=])
    )
  end)

  it("every on array-like with inherited properties", function()
    assert.are.equal(
      true,
      exec_js([=[
      var proto = {0: "a", 1: "b"};
      var obj = Object.create(proto);
      obj.length = 2;
      var visited = [];
      Array.prototype.every.call(obj, function(v) { visited.push(v); return true; });
      return visited.length === 2 && visited[0] === "a" && visited[1] === "b";
    ]=])
    )
  end)

  it("every on array-like via Object.defineProperty getter", function()
    assert.are.equal(
      true,
      exec_js([=[
      var obj = {length: 1};
      Object.defineProperty(obj, "0", { get: function() { return 99; } });
      var visited = [];
      Array.prototype.every.call(obj, function(v) { visited.push(v); return true; });
      return visited.length === 1 && visited[0] === 99;
    ]=])
    )
  end)

  it("forEach on array-like via Object.defineProperty getter", function()
    assert.are.equal(
      true,
      exec_js([=[
      var obj = {length: 1};
      Object.defineProperty(obj, "0", { get: function() { return 99; } });
      var visited = [];
      Array.prototype.forEach.call(obj, function(v) { visited.push(v); });
      return visited.length === 1 && visited[0] === 99;
    ]=])
    )
  end)

  it("map on array-like via Object.defineProperty getter", function()
    assert.are.equal(
      true,
      exec_js([=[
      var obj = {length: 1};
      Object.defineProperty(obj, "0", { get: function() { return 99; } });
      var result = Array.prototype.map.call(obj, function(v) { return v * 2; });
      return result.length === 1 && result[0] === 198;
    ]=])
    )
  end)

  it("filter on array-like via Object.defineProperty getter", function()
    assert.are.equal(
      true,
      exec_js([=[
      var obj = {length: 1};
      Object.defineProperty(obj, "0", { get: function() { return 99; } });
      var result = Array.prototype.filter.call(obj, function(v) { return v > 50; });
      return result.length === 1 && result[0] === 99;
    ]=])
    )
  end)

  it("some on array-like via Object.defineProperty getter", function()
    assert.are.equal(
      true,
      exec_js([=[
      var obj = {length: 1};
      Object.defineProperty(obj, "0", { get: function() { return 99; } });
      return Array.prototype.some.call(obj, function(v) { return v > 50; });
    ]=])
    )
  end)

  it("reduce on array-like via Object.defineProperty getter", function()
    assert.are.equal(
      99,
      exec_js([=[
      var obj = {length: 1};
      Object.defineProperty(obj, "0", { get: function() { return 99; } });
      return Array.prototype.reduce.call(obj, function(a, v) { return a + v; }, 0);
    ]=])
    )
  end)

  it("reduceRight on array-like via Object.defineProperty getter", function()
    assert.are.equal(
      99,
      exec_js([=[
      var obj = {length: 1};
      Object.defineProperty(obj, "0", { get: function() { return 99; } });
      return Array.prototype.reduceRight.call(obj, function(a, v) { return a + v; }, 0);
    ]=])
    )
  end)

  it("every still returns true for empty array", function()
    assert.are.equal(true, exec_js("return [].every(function() { return false; });"))
  end)

  it("some still returns false for empty array", function()
    assert.are.equal(false, exec_js("return [].some(function() { return true; });"))
  end)

  it("map still preserves holes in output", function()
    assert.are.equal(
      true,
      exec_js([=[
      var result = [1,,3].map(function(x) { return x * 2; });
      return result.length === 3 && result[0] === 2 && result[1] === undefined && result[2] === 6;
    ]=])
    )
  end)
end)

-- ============================================================================
-- Array.prototype method .length / .name / prop-desc (issue #1043)
-- Per ES spec §23.1.3 + §17 (built-in objects rule):
--   * each method slot: {writable:true, enumerable:false, configurable:true}
--   * method.length/name: {writable:false, enumerable:false, configurable:true}
--   * .length value = number of formal params before first optional/rest
-- ============================================================================

describe("Array.prototype method .length/.name/descriptors (#1043)", function()
  local methods = {
    { "at", 1 },
    { "concat", 1 },
    { "copyWithin", 2 },
    { "entries", 0 },
    { "every", 1 },
    { "fill", 1 },
    { "filter", 1 },
    { "find", 1 },
    { "findIndex", 1 },
    { "flat", 0 },
    { "flatMap", 1 },
    { "forEach", 1 },
    { "includes", 1 },
    { "indexOf", 1 },
    { "join", 1 },
    { "keys", 0 },
    { "lastIndexOf", 1 },
    { "map", 1 },
    { "pop", 0 },
    { "push", 1 },
    { "reduce", 1 },
    { "reduceRight", 1 },
    { "reverse", 0 },
    { "shift", 0 },
    { "slice", 2 },
    { "some", 1 },
    { "sort", 1 },
    { "splice", 2 },
    { "toLocaleString", 0 },
    { "toString", 0 },
    { "unshift", 1 },
    { "values", 0 },
  }
  for _, t in ipairs(methods) do
    local name, len = t[1], t[2]

    it(name .. ".length === " .. len, function()
      assert.are.equal(len, exec_js("return Array.prototype." .. name .. ".length;"))
    end)

    it(name .. '..name === "' .. name .. '"', function()
      assert.are.equal(name, exec_js("return Array.prototype." .. name .. ".name;"))
    end)

    it("Array.prototype." .. name .. " slot is writable/non-enum/configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(Array.prototype,'"
        .. name
        .. "');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable;"
      assert.are.equal("true,false,true", exec_js(js))
    end)

    it(name .. ".length descriptor is non-writable/non-enum/configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(Array.prototype."
        .. name
        .. ",'length');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
      assert.are.equal("false,false,true," .. len, exec_js(js))
    end)
  end
end)

-- ============================================================================
-- Array constructor / Array.prototype.{constructor,length} / Array statics
-- descriptor + name/length values (#1099)
-- Per ES spec §23.1.1, §23.1.2, §23.1.3, §23.1.3.3 + §18:
--   * Array.name === "Array", Array.length === 1 (special override in §23.1.2)
--   * Array.prototype.constructor slot: {writable:true, enumerable:false, configurable:true}
--   * Array.prototype.length: {value:0, writable:true, enumerable:false, configurable:false}
--   * each static slot: {writable:true, enumerable:false, configurable:true}
-- ============================================================================

describe("Array constructor name/length descriptors (#1099)", function()
  it("Array.name === 'Array'", function()
    assert.are.equal("Array", exec_js("return Array.name;"))
  end)
  it("Array.length === 1", function()
    assert.are.equal(1, exec_js("return Array.length;"))
  end)
  it("Array.length slot is non-writable/non-enum/configurable, value 1", function()
    local js = "var d=Object.getOwnPropertyDescriptor(Array,'length');"
      .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
    assert.are.equal("false,false,true,1", exec_js(js))
  end)
end)

describe("Array.prototype.constructor descriptor (#1099)", function()
  it("Array.prototype.constructor === Array", function()
    assert.are.equal(true, exec_js("return Array.prototype.constructor === Array;"))
  end)
  it("Array.prototype.constructor slot is writable/non-enum/configurable", function()
    local js = "var d=Object.getOwnPropertyDescriptor(Array.prototype,'constructor');"
      .. "return d.writable + ',' + d.enumerable + ',' + d.configurable;"
    assert.are.equal("true,false,true", exec_js(js))
  end)
end)

describe("Array.prototype.length descriptor (#1099)", function()
  it("Array.prototype.length === 0", function()
    assert.are.equal(0, exec_js("return Array.prototype.length;"))
  end)
  it("Array.prototype.length slot is writable/non-enum/NON-configurable, value 0", function()
    local js = "var d=Object.getOwnPropertyDescriptor(Array.prototype,'length');"
      .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
    assert.are.equal("true,false,false,0", exec_js(js))
  end)
end)

describe("Array static method .length/.name/descriptors (#1099)", function()
  local statics = { { "isArray", 1 }, { "from", 1 }, { "of", 0 } }
  for _, t in ipairs(statics) do
    local name, len = t[1], t[2]

    it("Array." .. name .. ".length === " .. len, function()
      assert.are.equal(len, exec_js("return Array." .. name .. ".length;"))
    end)
    it("Array." .. name .. '.name === "' .. name .. '"', function()
      assert.are.equal(name, exec_js("return Array." .. name .. ".name;"))
    end)
    it("Array." .. name .. " slot is writable/non-enum/configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(Array,'"
        .. name
        .. "');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable;"
      assert.are.equal("true,false,true", exec_js(js))
    end)
    it(name .. ".length descriptor is non-writable/non-enum/configurable", function()
      local js = "var d=Object.getOwnPropertyDescriptor(Array."
        .. name
        .. ",'length');"
        .. "return d.writable + ',' + d.enumerable + ',' + d.configurable + ',' + d.value;"
      assert.are.equal("false,false,true," .. len, exec_js(js))
    end)
  end
end)

-- ============================================================================
-- Array.prototype methods with primitive `this` (ToObject coercion) (#1042)
-- ============================================================================
-- Per ES spec, every Array.prototype method's step 1 is ToObject(this value):
-- primitives are boxed into wrapper objects (Boolean/Number/String) and
-- null/undefined throw a TypeError. These specs guard the primitive-this path.
describe("Array.prototype methods with primitive this (#1042)", function()
  -- iteration methods (boolean this: length 0, callback never invoked) -------
  it("forEach.call(true) does not invoke callback", function()
    assert.are.equal(
      true,
      exec_js([[
      var calls = 0;
      Array.prototype.forEach.call(true, function() { calls++; });
      return calls === 0;
    ]])
    )
  end)

  it("map.call('ab', fn) yields ['a','b']", function()
    local arr = exec_js("return Array.prototype.map.call('ab', function(x) { return x; });")
    assert.are.equal(2, arr.length)
    assert.are.equal("a", arr[1])
    assert.are.equal("b", arr[2])
  end)

  it("filter.call(true) returns []", function()
    local arr = exec_js("return Array.prototype.filter.call(true, function() { return true; });")
    assert.are.equal(0, arr.length)
  end)

  it("some.call(true) returns false", function()
    assert.are.equal(
      false,
      exec_js("return Array.prototype.some.call(true, function() { return true; });")
    )
  end)

  it("every.call(true) returns true", function()
    assert.are.equal(
      true,
      exec_js("return Array.prototype.every.call(true, function() { return false; });")
    )
  end)

  it("reduce.call(true, fn, -1) returns initial value", function()
    assert.are.equal(
      -1,
      exec_js("return Array.prototype.reduce.call(true, function() { throw 'x'; }, -1);")
    )
  end)

  it("reduceRight.call(true, fn, -1) returns initial value", function()
    assert.are.equal(
      -1,
      exec_js("return Array.prototype.reduceRight.call(true, function() { throw 'x'; }, -1);")
    )
  end)

  it("find.call('ab') finds 'b'", function()
    assert.are.equal(
      "b",
      exec_js("return Array.prototype.find.call('ab', function(x) { return x === 'b'; });")
    )
  end)

  it("findIndex.call('ab') returns 1 for 'b'", function()
    assert.are.equal(
      1,
      exec_js("return Array.prototype.findIndex.call('ab', function(x) { return x === 'b'; });")
    )
  end)

  -- join --------------------------------------------------------------------
  it("join.call(true) returns ''", function()
    assert.are.equal("", exec_js("return Array.prototype.join.call(true);"))
  end)

  -- at ----------------------------------------------------------------------
  it("at.call('abc', 1) returns 'b'", function()
    assert.are.equal("b", exec_js("return Array.prototype.at.call('abc', 1);"))
  end)

  -- search (string-box synthesized chars) -----------------------------------
  it("indexOf.call('ab', 'a') returns 0", function()
    assert.are.equal(0, exec_js("return Array.prototype.indexOf.call('ab', 'a');"))
  end)

  it("lastIndexOf.call('ab', 'b') returns 1", function()
    assert.are.equal(1, exec_js("return Array.prototype.lastIndexOf.call('ab', 'b');"))
  end)

  it("includes.call('abc', 'b') returns true", function()
    assert.are.equal(true, exec_js("return Array.prototype.includes.call('abc', 'b');"))
  end)

  -- flat / flatMap ----------------------------------------------------------
  it("flat.call(true) returns []", function()
    local arr = exec_js("return Array.prototype.flat.call(true);")
    assert.are.equal(0, arr.length)
  end)

  it("flatMap.call(true, fn) returns []", function()
    local arr = exec_js("return Array.prototype.flatMap.call(true, function(x) { return x; });")
    assert.are.equal(0, arr.length)
  end)

  -- concat (boxes `this` only; args stay primitive) -------------------------
  it("concat.call(true)[0] instanceof Boolean", function()
    assert.are.equal(
      true,
      exec_js("return Array.prototype.concat.call(true)[0] instanceof Boolean;")
    )
  end)

  it("concat.call(true, 1, 2) keeps args primitive", function()
    local arr = exec_js("return Array.prototype.concat.call(true, 1, 2);")
    assert.are.equal(3, arr.length)
    assert.are.equal(1, arr[2])
    assert.are.equal(2, arr[3])
  end)

  -- mutation methods that return the receiver (boxed) -----------------------
  it("reverse.call(true) instanceof Boolean", function()
    assert.are.equal(true, exec_js("return Array.prototype.reverse.call(true) instanceof Boolean;"))
  end)

  it("fill.call(true) instanceof Boolean", function()
    assert.are.equal(true, exec_js("return Array.prototype.fill.call(true) instanceof Boolean;"))
  end)

  it("copyWithin.call(true) instanceof Boolean", function()
    assert.are.equal(
      true,
      exec_js("return Array.prototype.copyWithin.call(true) instanceof Boolean;")
    )
  end)

  it("sort.call(true) instanceof Boolean", function()
    assert.are.equal(true, exec_js("return Array.prototype.sort.call(true) instanceof Boolean;"))
  end)

  it("pop.call(true) returns undefined", function()
    assert.are.equal(true, exec_js("return Array.prototype.pop.call(true) === undefined;"))
  end)

  it("push.call(true) returns 0", function()
    assert.are.equal(0, exec_js("return Array.prototype.push.call(true);"))
  end)

  it("shift.call(true) returns undefined", function()
    assert.are.equal(true, exec_js("return Array.prototype.shift.call(true) === undefined;"))
  end)

  it("unshift.call(true) returns 0", function()
    assert.are.equal(0, exec_js("return Array.prototype.unshift.call(true);"))
  end)

  it("splice.call(true) returns []", function()
    local arr = exec_js("return Array.prototype.splice.call(true);")
    assert.are.equal(0, arr.length)
  end)

  -- iterators ---------------------------------------------------------------
  it("entries.call(true) returns an iterator without crashing", function()
    assert.are.equal(
      true,
      exec_js([[
      var it = Array.prototype.entries.call(true);
      return typeof it.next === 'function';
    ]])
    )
  end)

  -- TypeError on null/undefined this (ToObject throws) ----------------------
  it("forEach.call(null) throws TypeError", function()
    local ok, err = pcall(exec_js, "return Array.prototype.forEach.call(null, function() {});")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
  end)

  it("map.call(undefined) throws TypeError", function()
    local ok, err = pcall(exec_js, "return Array.prototype.map.call(undefined, function() {});")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
  end)

  it("at.call(undefined) throws TypeError", function()
    local ok, err = pcall(exec_js, "return Array.prototype.at.call(undefined);")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
  end)

  it("join.call(null) throws TypeError", function()
    local ok, err = pcall(exec_js, "return Array.prototype.join.call(null);")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
  end)

  it("fill.call(null) throws TypeError", function()
    local ok, err = pcall(exec_js, "return Array.prototype.fill.call(null);")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
  end)

  it("keys.call(null) throws TypeError", function()
    local ok, err = pcall(exec_js, "return Array.prototype.keys.call(null);")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
  end)

  it("values.call(undefined) throws TypeError", function()
    local ok, err = pcall(exec_js, "return Array.prototype.values.call(undefined);")
    assert(not ok, "expected TypeError")
    assert(err.name == "TypeError", "expected TypeError in: " .. tostring(err.name))
  end)

  -- side-effect ordering: ToObject runs before fromIndex coercion ----------
  it("indexOf.call(undefined, _, fromIndex) throws before fromIndex coerced", function()
    local res = exec_js([[
      var coerced = false;
      var fromIndex = { valueOf: function() { coerced = true; return 0; } };
      var threw = false;
      try { Array.prototype.indexOf.call(undefined, undefined, fromIndex); }
      catch (e) { threw = (e instanceof TypeError); }
      return threw && !coerced ? "ok" : "threw=" + threw + " coerced=" + coerced;
    ]])
    assert.are.equal("ok", res)
  end)
end)
