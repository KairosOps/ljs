local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

local function capture_stdout(fn)
  local old = io.stdout
  local tmp = io.tmpfile()
  io.stdout = tmp
  fn()
  tmp:seek("set")
  local out = tmp:read("*a")
  tmp:close()
  io.stdout = old
  return out
end

-- ============================================================================
-- typeof null / typeof undefined (§13.5.3)
-- ============================================================================

it('typeof null === "object"', function()
  assert_eq(eval_js("typeof null"), "object")
end)

it('typeof undefined === "undefined"', function()
  assert_eq(eval_js("typeof undefined"), "undefined")
end)

-- ============================================================================
-- Strict equality (=== / !==)
-- ============================================================================

it("null === null → true", function()
  assert_eq(eval_js("null === null"), true)
end)

it("undefined === undefined → true", function()
  assert_eq(eval_js("undefined === undefined"), true)
end)

it("null === undefined → false", function()
  assert_eq(eval_js("null === undefined"), false)
end)

it("undefined === null → false", function()
  assert_eq(eval_js("undefined === null"), false)
end)

it("null !== undefined → true", function()
  assert_eq(eval_js("null !== undefined"), true)
end)

-- ============================================================================
-- Loose equality (== / !=) — requires #68
-- ============================================================================

it("null == undefined → true", function()
  assert_eq(eval_js("null == undefined"), true)
end)

it("undefined == null → true", function()
  assert_eq(eval_js("undefined == null"), true)
end)

it("null == null → true", function()
  assert_eq(eval_js("null == null"), true)
end)

it("undefined == undefined → true", function()
  assert_eq(eval_js("undefined == undefined"), true)
end)

it("null != undefined → false", function()
  assert_eq(eval_js("null != undefined"), false)
end)

-- ============================================================================
-- ToNumber coercion via + (§7.1.4)
-- ============================================================================

it("null + 1 → 1 (null coerces to +0)", function()
  assert_eq(eval_js("null + 1"), 1)
end)

it("undefined + 1 → NaN", function()
  local r = eval_js("undefined + 1")
  assert(r ~= r, "expected NaN")
end)

it("null + null → 0", function()
  assert_eq(eval_js("null + null"), 0)
end)

it("null + undefined → NaN", function()
  local r = eval_js("null + undefined")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- String coercion via + (§7.1.18)
-- ============================================================================

it('null + "" → "null"', function()
  assert_eq(eval_js('null + ""'), "null")
end)

it('undefined + "" → "undefined"', function()
  assert_eq(eval_js('undefined + ""'), "undefined")
end)

it('"x" + null → "xnull"', function()
  assert_eq(eval_js('"x" + null'), "xnull")
end)

it('"x" + undefined → "xundefined"', function()
  assert_eq(eval_js('"x" + undefined'), "xundefined")
end)

-- ============================================================================
-- Console output
-- ============================================================================

it("console.log(null) prints 'null'", function()
  local out = capture_stdout(function()
    exec_js("console.log(null);")
  end)
  assert_eq(out, "null\n")
end)

it("console.log(undefined) prints 'undefined'", function()
  local out = capture_stdout(function()
    exec_js("console.log(undefined);")
  end)
  assert_eq(out, "undefined\n")
end)

it("console.log(null, undefined) prints 'null undefined'", function()
  local out = capture_stdout(function()
    exec_js("console.log(null, undefined);")
  end)
  assert_eq(out, "null undefined\n")
end)

-- ============================================================================
-- JSON.stringify (§25.5.4.2)
-- ============================================================================

it("JSON.stringify(null) → 'null'", function()
  assert_eq(eval_js("JSON.stringify(null)"), "null")
end)

it("JSON.stringify({a: undefined}) → '{}'", function()
  assert_eq(exec_js("return JSON.stringify({a: undefined});"), "{}")
end)

it("JSON.stringify([null]) → '[null]'", function()
  assert_eq(eval_js("JSON.stringify([null])"), "[null]")
end)

-- ============================================================================
-- TypeError on member call (§7.2.1)
-- ============================================================================

it("null.toString() throws TypeError", function()
  local ok, _ = pcall(eval_js, "null.toString()")
  assert(not ok, "expected TypeError")
end)

it("undefined.toString() throws TypeError", function()
  local ok, _ = pcall(eval_js, "undefined.toString()")
  assert(not ok, "expected TypeError")
end)

-- ============================================================================
-- Identity: null and undefined are distinct
-- ============================================================================

it("null === null ? 'yes' : 'no' → 'yes'", function()
  assert_eq(eval_js("null === null ? 'yes' : 'no'"), "yes")
end)

it("undefined === undefined ? 'yes' : 'no' → 'yes'", function()
  assert_eq(eval_js("undefined === undefined ? 'yes' : 'no'"), "yes")
end)

-- ============================================================================
-- hasOwnProperty: null values preserved in tables
-- ============================================================================

it("{a: null}.hasOwnProperty('a') → true", function()
  assert_eq(exec_js("var o = {a: null}; return o.hasOwnProperty('a');"), true)
end)

-- ============================================================================
-- Storable undefined: _ljs_undefined sentinel is stored in tables
-- ============================================================================

it("{a: undefined}.hasOwnProperty('a') → true", function()
  assert_eq(exec_js("var o = {a: undefined}; return o.hasOwnProperty('a');"), true)
end)

it('"x" in {x: undefined} → true', function()
  assert_eq(exec_js('return "x" in {x: undefined};'), true)
end)

it('"x" in {x: undefined} works where missing key returns false', function()
  assert_eq(exec_js('return "y" in {x: undefined};'), false)
end)

it("0 in [undefined] → true (sentinel stored, not hole)", function()
  assert_eq(exec_js("return 0 in [undefined];"), true)
end)

it("1 in [undefined, undefined] → true", function()
  assert_eq(exec_js("return 1 in [undefined, undefined];"), true)
end)

-- ============================================================================
-- Conditional: undefined is falsy
-- ============================================================================

it("undefined is falsy", function()
  assert_eq(eval_js("undefined ? 'truthy' : 'falsy'"), "falsy")
end)

-- ============================================================================
-- Phase 3: Boundary Normalization — property reads return _ljs_undefined
-- ============================================================================

it("obj.nonexistent === undefined (property miss returns undefined)", function()
  assert_eq(exec_js("var obj = {a: 1}; return obj.nonexistent === undefined;"), true)
end)

it("obj.nonexistent == null (undefined == null)", function()
  assert_eq(exec_js("var obj = {}; return obj.nonexistent == null;"), true)
end)

it("typeof obj.nonexistent === 'undefined'", function()
  assert_eq(eval_js("typeof ({}).nonexistent"), "undefined")
end)

it("missing property stored in object creates present key", function()
  assert_eq(
    exec_js([[
    var obj1 = {a: 1};
    var obj2 = {};
    obj2.x = obj1.nonexistent;
    return "x" in obj2;
  ]]),
    true
  )
end)

it("arr[999] === undefined for out-of-bounds", function()
  assert_eq(exec_js("var arr = [1, 2, 3]; return arr[10] === undefined;"), true)
end)

it("Object.create(null).nonexistent === undefined", function()
  assert_eq(exec_js("var obj = Object.create(null); return obj.nonexistent === undefined;"), true)
end)

it("Object.create(null) still stores/retrieves own properties", function()
  assert_eq(exec_js("var obj = Object.create(null); obj.x = 1; return obj.x;"), 1)
end)

-- ============================================================================
-- Phase 3: Missing function args normalized to _ljs_undefined
-- ============================================================================

it("missing arg === undefined (param normalization)", function()
  assert_eq(exec_js("function f(a, b) { return b === undefined; } return f(1);"), true)
end)

it("missing arg stored in array doesn't create hole", function()
  assert_eq(
    exec_js([[
    var arr = [];
    function pushIt(x) { arr.push(x); }
    pushIt();
    return 0 in arr;
  ]]),
    true
  )
end)

-- ============================================================================
-- Phase 3: Default params work with undefined
-- ============================================================================

it("default param triggers for missing arg", function()
  assert_eq(exec_js("function f(a = 42) { return a; } return f();"), 42)
end)

it("default param triggers for explicit undefined", function()
  assert_eq(exec_js("function f(a = 42) { return a; } return f(undefined);"), 42)
end)

it("default param does NOT trigger for null", function()
  assert_eq(exec_js("function f(a = 42) { return a === null; } return f(null);"), true)
end)

it("default param with prior regular params", function()
  assert_eq(exec_js("function f(a, b = 10) { return a + b; } return f(5);"), 15)
end)

-- ============================================================================
-- Phase 3: Uninitialized variable declarations
-- ============================================================================

it("var x; x === undefined", function()
  assert_eq(exec_js("var x; return x === undefined;"), true)
end)

it("let y; y === undefined", function()
  assert_eq(exec_js("let y; return y === undefined;"), true)
end)

it("uninitialized var stored in array creates present element", function()
  assert_eq(
    exec_js([[
    var arr = [];
    var x;
    arr.push(x);
    return 0 in arr;
  ]]),
    true
  )
end)

-- ============================================================================
-- Phase 3: Bare return returns undefined
-- ============================================================================

it("bare return; returns undefined", function()
  assert_eq(exec_js("function f() { return; } return f() === undefined;"), true)
end)

it("bare return stored in array creates present element", function()
  assert_eq(
    exec_js([[
    function f() { return; }
    var arr = [];
    arr.push(f());
    return 0 in arr;
  ]]),
    true
  )
end)

-- ============================================================================
-- Phase 4: Runtime Returns — undefined instead of nil
-- ============================================================================

it("[].pop() === undefined", function()
  assert_eq(exec_js("return [].pop() === undefined;"), true)
end)

it("[].pop() stored in array creates present element", function()
  assert_eq(
    exec_js([[
    var arr = [];
    arr.push([].pop());
    return 0 in arr;
  ]]),
    true
  )
end)

it("[].shift() === undefined", function()
  assert_eq(exec_js("return [].shift() === undefined;"), true)
end)

it("[].shift() stored in array creates present element", function()
  assert_eq(
    exec_js([[
    var arr = [];
    arr.push([].shift());
    return 0 in arr;
  ]]),
    true
  )
end)

it("forEach returns undefined (storable)", function()
  assert_eq(
    exec_js([[
    var arr = [];
    arr.push([1].forEach(x => x));
    return 0 in arr;
  ]]),
    true
  )
end)

it("[1,2].at(5) === undefined (out of bounds)", function()
  assert_eq(exec_js("return [1,2].at(5) === undefined;"), true)
end)

it("[1,2,3].find(x => x > 10) === undefined (not found)", function()
  assert_eq(exec_js("return [1,2,3].find(x => x > 10) === undefined;"), true)
end)

it("find not found stored in array creates present element", function()
  assert_eq(
    exec_js([[
    var arr = [];
    arr.push([1].find(x => x > 10));
    return 0 in arr;
  ]]),
    true
  )
end)

it('"hello"[10] === undefined (string index OOB)', function()
  assert_eq(exec_js('return "hello"[10] === undefined;'), true)
end)

it('"hello"["10"] === undefined (string string-key OOB)', function()
  assert_eq(exec_js('return "hello"["10"] === undefined;'), true)
end)

-- ============================================================================
-- Phase 4: Rawget normalization — holes → _ljs_undefined
-- ============================================================================

it("[1,,3].find(x => x === undefined) returns undefined (hole as undefined)", function()
  assert_eq(
    exec_js([[
    var arr = [1, , 3];
    return arr.find(x => x === undefined) === undefined;
  ]]),
    true
  )
end)

it("[1,,3].findIndex(x => x === undefined) returns 1 (hole as undefined)", function()
  assert_eq(exec_js("return [1, , 3].findIndex(x => x === undefined);"), 1)
end)

it("[1,,3].at(1) === undefined (hole at index)", function()
  assert_eq(exec_js("return [1, , 3].at(1) === undefined;"), true)
end)

it("[,2,3].shift() === undefined (hole at first position)", function()
  assert_eq(
    exec_js([[
    var arr = [, 2, 3];
    var result = arr.shift();
    return result === undefined;
  ]]),
    true
  )
end)

-- ============================================================================
-- Phase 4: Iterator normalization
-- ============================================================================

it("iterator done value is undefined", function()
  assert_eq(
    exec_js([[
    var it = [1].values();
    it.next();
    var result = it.next();
    return result.value === undefined && result.done === true;
  ]]),
    true
  )
end)

it("iterator visits holes as undefined (values)", function()
  assert_eq(
    exec_js([[
    var it = [1, , 3].values();
    it.next();
    var result = it.next();
    return result.value === undefined && result.done === false;
  ]]),
    true
  )
end)

it("iterator visits holes as undefined (entries)", function()
  assert_eq(
    exec_js([[
    var it = [1, , 3].entries();
    it.next();
    var result = it.next();
    return result.value[1] === undefined && result.done === false;
  ]]),
    true
  )
end)

it("iterator done on exhausted array", function()
  assert_eq(
    exec_js([[
    var it = [].values();
    var result = it.next();
    return result.value === undefined && result.done === true;
  ]]),
    true
  )
end)

-- ============================================================================
-- Phase 4: Param normalization for runtime functions
-- ============================================================================

it("[undefined].indexOf() === 0 (missing searchElement = undefined)", function()
  assert_eq(exec_js("return [undefined].indexOf();"), 0)
end)

it("[].indexOf() === -1 (missing searchElement, not in array)", function()
  assert_eq(exec_js("return [].indexOf();"), -1)
end)

it("[1, undefined].lastIndexOf() === 1 (missing searchElement = undefined)", function()
  assert_eq(exec_js("return [1, undefined].lastIndexOf();"), 1)
end)

it("[].lastIndexOf() === -1 (missing searchElement, not in array)", function()
  assert_eq(exec_js("return [].lastIndexOf();"), -1)
end)

it("arr.fill() fills with undefined (present elements)", function()
  assert_eq(
    exec_js([[
    var arr = [1, 2, 3];
    arr.fill();
    return arr[0] === undefined && 0 in arr;
  ]]),
    true
  )
end)

it("arr.fill() creates present elements (not holes)", function()
  assert_eq(
    exec_js([[
    var arr = [1, 2, 3];
    arr.fill();
    return 0 in arr && 1 in arr && 2 in arr;
  ]]),
    true
  )
end)
