local R = require("test.helpers.runtime")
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
  assert.are.equal("object", eval_js("typeof null"))
end)

it('typeof undefined === "undefined"', function()
  assert.are.equal("undefined", eval_js("typeof undefined"))
end)

-- ============================================================================
-- Strict equality (=== / !==)
-- ============================================================================

it("null === null → true", function()
  assert.are.equal(true, eval_js("null === null"))
end)

it("undefined === undefined → true", function()
  assert.are.equal(true, eval_js("undefined === undefined"))
end)

it("null === undefined → false", function()
  assert.are.equal(false, eval_js("null === undefined"))
end)

it("undefined === null → false", function()
  assert.are.equal(false, eval_js("undefined === null"))
end)

it("null !== undefined → true", function()
  assert.are.equal(true, eval_js("null !== undefined"))
end)

-- ============================================================================
-- Loose equality (== / !=) — requires #68
-- ============================================================================

it("null == undefined → true", function()
  assert.are.equal(true, eval_js("null == undefined"))
end)

it("undefined == null → true", function()
  assert.are.equal(true, eval_js("undefined == null"))
end)

it("null == null → true", function()
  assert.are.equal(true, eval_js("null == null"))
end)

it("undefined == undefined → true", function()
  assert.are.equal(true, eval_js("undefined == undefined"))
end)

it("null != undefined → false", function()
  assert.are.equal(false, eval_js("null != undefined"))
end)

-- ============================================================================
-- ToNumber coercion via + (§7.1.4)
-- ============================================================================

it("null + 1 → 1 (null coerces to +0)", function()
  assert.are.equal(1, eval_js("null + 1"))
end)

it("undefined + 1 → NaN", function()
  local r = eval_js("undefined + 1")
  assert(r ~= r, "expected NaN")
end)

it("null + null → 0", function()
  assert.are.equal(0, eval_js("null + null"))
end)

it("null + undefined → NaN", function()
  local r = eval_js("null + undefined")
  assert(r ~= r, "expected NaN")
end)

-- ============================================================================
-- String coercion via + (§7.1.18)
-- ============================================================================

it('null + "" → "null"', function()
  assert.are.equal("null", eval_js('null + ""'))
end)

it('undefined + "" → "undefined"', function()
  assert.are.equal("undefined", eval_js('undefined + ""'))
end)

it('"x" + null → "xnull"', function()
  assert.are.equal("xnull", eval_js('"x" + null'))
end)

it('"x" + undefined → "xundefined"', function()
  assert.are.equal("xundefined", eval_js('"x" + undefined'))
end)

-- ============================================================================
-- Console output
-- ============================================================================

it("console.log(null) prints 'null'", function()
  local out = capture_stdout(function()
    exec_js("console.log(null);")
  end)
  assert.are.equal("null\n", out)
end)

it("console.log(undefined) prints 'undefined'", function()
  local out = capture_stdout(function()
    exec_js("console.log(undefined);")
  end)
  assert.are.equal("undefined\n", out)
end)

it("console.log(null, undefined) prints 'null undefined'", function()
  local out = capture_stdout(function()
    exec_js("console.log(null, undefined);")
  end)
  assert.are.equal("null undefined\n", out)
end)

-- ============================================================================
-- JSON.stringify (§25.5.4.2)
-- ============================================================================

it("JSON.stringify(null) → 'null'", function()
  assert.are.equal("null", eval_js("JSON.stringify(null)"))
end)

it("JSON.stringify({a: undefined}) → '{}'", function()
  assert.are.equal("{}", exec_js("return JSON.stringify({a: undefined});"))
end)

it("JSON.stringify([null]) → '[null]'", function()
  assert.are.equal("[null]", eval_js("JSON.stringify([null])"))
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
  assert.are.equal("yes", eval_js("null === null ? 'yes' : 'no'"))
end)

it("undefined === undefined ? 'yes' : 'no' → 'yes'", function()
  assert.are.equal("yes", eval_js("undefined === undefined ? 'yes' : 'no'"))
end)

-- ============================================================================
-- hasOwnProperty: null values preserved in tables
-- ============================================================================

it("{a: null}.hasOwnProperty('a') → true", function()
  assert.are.equal(true, exec_js("var o = {a: null}; return o.hasOwnProperty('a');"))
end)

-- ============================================================================
-- Storable undefined: _ljs_undefined sentinel is stored in tables
-- ============================================================================

it("{a: undefined}.hasOwnProperty('a') → true", function()
  assert.are.equal(true, exec_js("var o = {a: undefined}; return o.hasOwnProperty('a');"))
end)

it('"x" in {x: undefined} → true', function()
  assert.are.equal(true, exec_js('return "x" in {x: undefined};'))
end)

it('"x" in {x: undefined} works where missing key returns false', function()
  assert.are.equal(false, exec_js('return "y" in {x: undefined};'))
end)

it("0 in [undefined] → true (sentinel stored, not hole)", function()
  assert.are.equal(true, exec_js("return 0 in [undefined];"))
end)

it("1 in [undefined, undefined] → true", function()
  assert.are.equal(true, exec_js("return 1 in [undefined, undefined];"))
end)

-- ============================================================================
-- Conditional: undefined is falsy
-- ============================================================================

it("undefined is falsy", function()
  assert.are.equal("falsy", eval_js("undefined ? 'truthy' : 'falsy'"))
end)

-- ============================================================================
-- Phase 3: Boundary Normalization — property reads return _ljs_undefined
-- ============================================================================

it("obj.nonexistent === undefined (property miss returns undefined)", function()
  assert.are.equal(true, exec_js("var obj = {a: 1}; return obj.nonexistent === undefined;"))
end)

it("obj.nonexistent == null (undefined == null)", function()
  assert.are.equal(true, exec_js("var obj = {}; return obj.nonexistent == null;"))
end)

it("typeof obj.nonexistent === 'undefined'", function()
  assert.are.equal("undefined", eval_js("typeof ({}).nonexistent"))
end)

it("missing property stored in object creates present key", function()
  assert.are.equal(
    true,
    exec_js([[
  var obj1 = {a: 1};
  var obj2 = {};
  obj2.x = obj1.nonexistent;
  return "x" in obj2;
    ]])
  )
end)

it("arr[999] === undefined for out-of-bounds", function()
  assert.are.equal(true, exec_js("var arr = [1, 2, 3]; return arr[10] === undefined;"))
end)

it("Object.create(null).nonexistent === undefined", function()
  assert.are.equal(
    true,
    exec_js("var obj = Object.create(null); return obj.nonexistent === undefined;")
  )
end)

it("Object.create(null) still stores/retrieves own properties", function()
  assert.are.equal(1, exec_js("var obj = Object.create(null); obj.x = 1; return obj.x;"))
end)

-- ============================================================================
-- Phase 3: Missing function args normalized to _ljs_undefined
-- ============================================================================

it("missing arg === undefined (param normalization)", function()
  assert.are.equal(true, exec_js("function f(a, b) { return b === undefined; } return f(1);"))
end)

it("missing arg stored in array doesn't create hole", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [];
  function pushIt(x) { arr.push(x); }
  pushIt();
  return 0 in arr;
    ]])
  )
end)

-- ============================================================================
-- Phase 3: Default params work with undefined
-- ============================================================================

it("default param triggers for missing arg", function()
  assert.are.equal(42, exec_js("function f(a = 42) { return a; } return f();"))
end)

it("default param triggers for explicit undefined", function()
  assert.are.equal(42, exec_js("function f(a = 42) { return a; } return f(undefined);"))
end)

it("default param does NOT trigger for null", function()
  assert.are.equal(true, exec_js("function f(a = 42) { return a === null; } return f(null);"))
end)

it("default param with prior regular params", function()
  assert.are.equal(15, exec_js("function f(a, b = 10) { return a + b; } return f(5);"))
end)

-- ============================================================================
-- Phase 3: Uninitialized variable declarations
-- ============================================================================

it("var x; x === undefined", function()
  assert.are.equal(true, exec_js("var x; return x === undefined;"))
end)

it("let y; y === undefined", function()
  assert.are.equal(true, exec_js("let y; return y === undefined;"))
end)

it("uninitialized var stored in array creates present element", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [];
  var x;
  arr.push(x);
  return 0 in arr;
    ]])
  )
end)

-- ============================================================================
-- Phase 3: Bare return returns undefined
-- ============================================================================

it("bare return; returns undefined", function()
  assert.are.equal(true, exec_js("function f() { return; } return f() === undefined;"))
end)

it("bare return stored in array creates present element", function()
  assert.are.equal(
    true,
    exec_js([[
  function f() { return; }
  var arr = [];
  arr.push(f());
  return 0 in arr;
    ]])
  )
end)

-- ============================================================================
-- Phase 4: Runtime Returns — undefined instead of nil
-- ============================================================================

it("[].pop() === undefined", function()
  assert.are.equal(true, exec_js("return [].pop() === undefined;"))
end)

it("[].pop() stored in array creates present element", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [];
  arr.push([].pop());
  return 0 in arr;
    ]])
  )
end)

it("[].shift() === undefined", function()
  assert.are.equal(true, exec_js("return [].shift() === undefined;"))
end)

it("[].shift() stored in array creates present element", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [];
  arr.push([].shift());
  return 0 in arr;
    ]])
  )
end)

it("forEach returns undefined (storable)", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [];
  arr.push([1].forEach(x => x));
  return 0 in arr;
    ]])
  )
end)

it("[1,2].at(5) === undefined (out of bounds)", function()
  assert.are.equal(true, exec_js("return [1,2].at(5) === undefined;"))
end)

it("[1,2,3].find(x => x > 10) === undefined (not found)", function()
  assert.are.equal(true, exec_js("return [1,2,3].find(x => x > 10) === undefined;"))
end)

it("find not found stored in array creates present element", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [];
  arr.push([1].find(x => x > 10));
  return 0 in arr;
    ]])
  )
end)

it('"hello"[10] === undefined (string index OOB)', function()
  assert.are.equal(true, exec_js('return "hello"[10] === undefined;'))
end)

it('"hello"["10"] === undefined (string string-key OOB)', function()
  assert.are.equal(true, exec_js('return "hello"["10"] === undefined;'))
end)

-- ============================================================================
-- Phase 4: Rawget normalization — holes → _ljs_undefined
-- ============================================================================

it("[1,,3].find(x => x === undefined) returns undefined (hole as undefined)", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [1, , 3];
  return arr.find(x => x === undefined) === undefined;
    ]])
  )
end)

it("[1,,3].findIndex(x => x === undefined) returns 1 (hole as undefined)", function()
  assert.are.equal(1, exec_js("return [1, , 3].findIndex(x => x === undefined);"))
end)

it("[1,,3].at(1) === undefined (hole at index)", function()
  assert.are.equal(true, exec_js("return [1, , 3].at(1) === undefined;"))
end)

it("[,2,3].shift() === undefined (hole at first position)", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [, 2, 3];
  var result = arr.shift();
  return result === undefined;
    ]])
  )
end)

-- ============================================================================
-- Phase 4: Iterator normalization
-- ============================================================================

it("iterator done value is undefined", function()
  assert.are.equal(
    true,
    exec_js([[
  var it = [1].values();
  it.next();
  var result = it.next();
  return result.value === undefined && result.done === true;
    ]])
  )
end)

it("iterator visits holes as undefined (values)", function()
  assert.are.equal(
    true,
    exec_js([[
  var it = [1, , 3].values();
  it.next();
  var result = it.next();
  return result.value === undefined && result.done === false;
    ]])
  )
end)

it("iterator visits holes as undefined (entries)", function()
  assert.are.equal(
    true,
    exec_js([[
  var it = [1, , 3].entries();
  it.next();
  var result = it.next();
  return result.value[1] === undefined && result.done === false;
    ]])
  )
end)

it("iterator done on exhausted array", function()
  assert.are.equal(
    true,
    exec_js([[
  var it = [].values();
  var result = it.next();
  return result.value === undefined && result.done === true;
    ]])
  )
end)

-- ============================================================================
-- Phase 4: Param normalization for runtime functions
-- ============================================================================

it("[undefined].indexOf() === 0 (missing searchElement = undefined)", function()
  assert.are.equal(0, exec_js("return [undefined].indexOf();"))
end)

it("[].indexOf() === -1 (missing searchElement, not in array)", function()
  assert.are.equal(-1, exec_js("return [].indexOf();"))
end)

it("[1, undefined].lastIndexOf() === 1 (missing searchElement = undefined)", function()
  assert.are.equal(1, exec_js("return [1, undefined].lastIndexOf();"))
end)

it("[].lastIndexOf() === -1 (missing searchElement, not in array)", function()
  assert.are.equal(-1, exec_js("return [].lastIndexOf();"))
end)

it("arr.fill() fills with undefined (present elements)", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [1, 2, 3];
  arr.fill();
  return arr[0] === undefined && 0 in arr;
    ]])
  )
end)

it("arr.fill() creates present elements (not holes)", function()
  assert.are.equal(
    true,
    exec_js([[
  var arr = [1, 2, 3];
  arr.fill();
  return 0 in arr && 1 in arr && 2 in arr;
    ]])
  )
end)

-- ============================================================================
-- Property access on null/undefined throws TypeError (§7.1.19 ToObject)
-- ============================================================================

it("null.prop throws TypeError", function()
  local ok, err = pcall(eval_js, "null.prop")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("undefined.prop throws TypeError", function()
  local ok, err = pcall(eval_js, "undefined.prop")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("null.prop = 42 throws TypeError", function()
  local ok, err = pcall(exec_js, "null.prop = 42;")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("undefined.prop = 42 throws TypeError", function()
  local ok, err = pcall(exec_js, "undefined.prop = 42;")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it("null[0] throws TypeError (computed access)", function()
  local ok, err = pcall(eval_js, "null[0]")
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

it('undefined["key"] throws TypeError (computed access)', function()
  local ok, err = pcall(eval_js, 'undefined["key"]')
  assert(not ok, "expected TypeError")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
end)

-- Regression: Object(null) and Object(undefined) return {} per §20.1.1 step 2
-- They should NOT throw TypeError

it("Object(null) returns {} (does not throw)", function()
  local ok, result = pcall(eval_js, "Object(null)")
  assert(ok, "expected no error, got: " .. tostring(result))
end)

it("Object(undefined) returns {} (does not throw)", function()
  local ok, result = pcall(eval_js, "Object(undefined)")
  assert(ok, "expected no error, got: " .. tostring(result))
end)
