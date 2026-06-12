local H = require("test.helpers.transpile")
local transpile_ok, run_js = H.transpile_ok, H.run_js

it("array destructuring transpiles to temp + index extraction", function()
  local code = transpile_ok("let [a, b] = [1, 2];")
  assert(code:find("local _ljs_d", 1, true), "expected temp var")
  assert(code:find("local a = _ljs_d", 1, true), "expected a = _ljs_d")
  assert(code:find("local b = _ljs_d", 1, true), "expected b = _ljs_d")
end)

it("array destructuring — runtime values", function()
  local out = run_js("let [a, b] = [10, 20];\nconsole.log(a, b);")
  assert.are.equal("10 20\n", out)
end)

it("object destructuring transpiles to temp + key extraction", function()
  local code = transpile_ok("let {x, y} = obj;")
  assert(code:find("local _ljs_d", 1, true), "expected temp var")
  assert(code:find("local x = _ljs_d", 1, true), "expected x = _ljs_d")
  assert(code:find("local y = _ljs_d", 1, true), "expected y = _ljs_d")
end)

it("object destructuring — runtime values", function()
  local out = run_js("let {x, y} = {x: 1, y: 2};\nconsole.log(x, y);")
  assert.are.equal("1 2\n", out)
end)

it("object rename destructuring", function()
  local out = run_js("let {x: y} = {x: 42};\nconsole.log(y);")
  assert.are.equal("42\n", out)
end)

it("default value in object destructuring — default used", function()
  local out = run_js("let {x = 10} = {};\nconsole.log(x);")
  assert.are.equal("10\n", out)
end)

it("default value in object destructuring — value present", function()
  local out = run_js("let {x = 10} = {x: 5};\nconsole.log(x);")
  assert.are.equal("5\n", out)
end)

it("default value in array destructuring — default used", function()
  local out = run_js("let [a = 99] = [undefined];\nconsole.log(a);")
  assert.are.equal("99\n", out)
end)

it("default value in array destructuring — value present", function()
  local out = run_js("let [a = 99] = [7];\nconsole.log(a);")
  assert.are.equal("7\n", out)
end)

it("rest in array destructuring", function()
  local out = run_js("let [a, ...rest] = [1, 2, 3];\nconsole.log(a, rest[0], rest[1]);")
  assert.are.equal("1 2 3\n", out)
end)

it("hole in array destructuring", function()
  local out = run_js("let [, b] = [10, 20];\nconsole.log(b);")
  assert.are.equal("20\n", out)
end)

it("nested object destructuring", function()
  local out = run_js("let {a: {b}} = {a: {b: 42}};\nconsole.log(b);")
  assert.are.equal("42\n", out)
end)

it("nested array in object destructuring", function()
  local out = run_js("let {a: [b]} = {a: [99]};\nconsole.log(b);")
  assert.are.equal("99\n", out)
end)

it("default value not triggered by false (#173)", function()
  local out = run_js("let {x = 10} = {x: false};\nconsole.log(x);")
  assert.are.equal("false\n", out)
end)

it("default value not triggered by 0 (#173)", function()
  local out = run_js("let {x = 10} = {x: 0};\nconsole.log(x);")
  assert.are.equal("0\n", out)
end)

it("default value not triggered by empty string (#173)", function()
  local out = run_js('let {x = 10} = {x: ""};\nconsole.log(x);')
  assert.are.equal("\n", out)
end)

it("default value not triggered by null (#173)", function()
  local out = run_js("let {x = 10} = {x: null};\nconsole.log(x);")
  assert.are.equal("null\n", out)
end)

it("rest in object destructuring", function()
  local out = run_js("let {x, ...rest} = {x: 1, y: 2, z: 3};\nconsole.log(x, rest.y, rest.z);")
  assert.are.equal("1 2 3\n", out)
end)

it("destructure_counter resets between transpiles (#174)", function()
  local src = "let {x, y} = obj;"
  local code1 = transpile_ok(src)
  local code2 = transpile_ok(src)
  assert(code1:find("_ljs_d1", 1, true), "first transpile should use _ljs_d1")
  assert(code2:find("_ljs_d1", 1, true), "second transpile should also use _ljs_d1")
  assert(not code2:find("_ljs_d3", 1, true), "second transpile should not leak _ljs_d3")
end)

it("bare array destructuring assignment — runtime values (#181)", function()
  local out = run_js("let a, b; [a, b] = [1, 2];\nconsole.log(a, b);")
  assert.are.equal("1 2\n", out)
end)

it("bare array destructuring with holes — runtime values (#181)", function()
  local out = run_js("let a, b; [a, , b] = [1, 2, 3];\nconsole.log(a, b);")
  assert.are.equal("1 3\n", out)
end)

it("bare object destructuring assignment — runtime values (#181)", function()
  local out = run_js("let x, y; ({x, y} = {x: 1, y: 2});\nconsole.log(x, y);")
  assert.are.equal("1 2\n", out)
end)

it("nested array destructuring assignment — runtime values (#181)", function()
  local out = run_js("let a, b; [a, [b]] = [1, [2]];\nconsole.log(a, b);")
  assert.are.equal("1 2\n", out)
end)

it("default value in bare array destructuring — default used (#181)", function()
  local out = run_js("let a; [a = 10] = [undefined];\nconsole.log(a);")
  assert.are.equal("10\n", out)
end)

it("default value in bare array destructuring — value present (#181)", function()
  local out = run_js("let a; [a = 10] = [5];\nconsole.log(a);")
  assert.are.equal("5\n", out)
end)

it("rest in bare array destructuring assignment (#181)", function()
  local out = run_js("let a, b; [a, ...b] = [1, 2, 3];\nconsole.log(a, b[0], b[1]);")
  assert.are.equal("1 2 3\n", out)
end)

it("rest in array destructuring assignment with $ identifier", function()
  local out = run_js("let $rest; [...$rest] = [1, 2, 3];\nconsole.log($rest[0], $rest[1]);")
  assert.are.equal("1 2\n", out)
end)

it("destructuring assignment expression context — IIFE (#181)", function()
  local code = transpile_ok("let a, b; while ([a, b] = [1, 2]) { break; }")
  assert(code:find("function()", 1, true), "expected IIFE for expression context")
end)

it("destructuring assignment returns RHS value (#181)", function()
  local out = run_js("let a, b; let c = [a, b] = [42, 99];\nconsole.log(c[0], c[1]);")
  assert.are.equal("42 99\n", out)
end)

it("object destructuring assignment with rename (#181)", function()
  local out = run_js("let y; ({x: y} = {x: 42});\nconsole.log(y);")
  assert.are.equal("42\n", out)
end)

it("function expression with array destructuring param (#182)", function()
  local out = run_js("(function([a, b]) { console.log(a, b); })([10, 20]);")
  assert.are.equal("10 20\n", out)
end)

it("function expression with array destructuring param and hole (#182)", function()
  local out = run_js("(function([, b]) { console.log(b); })([10, 20]);")
  assert.are.equal("20\n", out)
end)

it("arrow function with array destructuring param (#182)", function()
  local out = run_js("(([a, b]) => { console.log(a, b); })([10, 20]);")
  assert.are.equal("10 20\n", out)
end)

it("arrow function with array destructuring param and hole (#182)", function()
  local out = run_js("(([, b]) => { console.log(b); })([10, 20]);")
  assert.are.equal("20\n", out)
end)

it("function expression with object destructuring param (#182)", function()
  local out = run_js("(function({x, y}) { console.log(x, y); })({x: 1, y: 2});")
  assert.are.equal("1 2\n", out)
end)

it("arrow function with object destructuring param (#182)", function()
  local out = run_js("(({x, y}) => { console.log(x, y); })({x: 1, y: 2});")
  assert.are.equal("1 2\n", out)
end)

it("destructure with compound += RHS produces valid Lua (#390)", function()
  local lua = transpile_ok("let a, b; a = 1; b = 5; ({a} = b += 5)")
  local fn, err = load(lua)
  assert.is_not_nil(fn)
end)

it("destructure {a} = b += 5 produces valid Lua (#390)", function()
  local lua = transpile_ok("let a, b; a = 1; b = 5; ({a} = b += 5)")
  local fn, err = load(lua)
  assert.is_not_nil(fn)
end)

it("destructure {a} = b -= 3 produces valid Lua (#390)", function()
  local lua = transpile_ok("let a, b; a = 1; b = 10; ({a} = b -= 3)")
  local fn, err = load(lua)
  assert.is_not_nil(fn)
end)

it("destructure {a} = b %= 3 produces valid Lua (#390)", function()
  local lua = transpile_ok("let a, b; b = 10; ({a} = b %= 3)")
  local fn, err = load(lua)
  assert.is_not_nil(fn)
end)

it("destructure chain: n += o -= 1 produces valid Lua (#390)", function()
  local lua = transpile_ok("let m, n, o; n = 2; o = 3; ({m} = n += o -= 1)")
  local fn, err = load(lua)
  assert.is_not_nil(fn)
end)

it("destructure {a} = obj.b += 5 produces valid Lua (#390)", function()
  local lua = transpile_ok("let a; const obj = {b: 5}; ({a} = obj.b += 5)")
  local fn, err = load(lua)
  assert.is_not_nil(fn)
end)

it("destructure statement with compound RHS (#390)", function()
  local lua = transpile_ok("let a, b; b = 5; ({a} = b += 5);")
  local fn, err = load(lua)
  assert.is_not_nil(fn)
end)

it("object destructure declaration with number RHS (#397)", function()
  local out = run_js("let {a} = 10;\nconsole.log(a);")
  assert.are.equal("undefined\n", out)
end)

it("object destructure declaration with string RHS (#397)", function()
  local out = run_js('let {length} = "hello";\nconsole.log(length);')
  assert.are.equal("5\n", out)
end)

it("object destructure declaration with boolean RHS (#397)", function()
  local out = run_js("let {constructor: c} = 42;\nconsole.log(typeof c);")
  assert.are.equal("function\n", out)
end)

it("object destructure assignment with number RHS (#397)", function()
  local out = run_js("let a; ({a} = 10);\nconsole.log(a);")
  assert.are.equal("undefined\n", out)
end)

it("object destructure assignment with string RHS (#397)", function()
  local out = run_js('let a; ({length: a} = "hello");\nconsole.log(a);')
  assert.are.equal("5\n", out)
end)

it("object destructure declaration with null RHS throws TypeError (#397)", function()
  local out = run_js([[
    try { let {a} = null; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert.are.equal("caught\n", out)
end)

it("object destructure declaration with undefined RHS throws TypeError (#397)", function()
  local out = run_js([[
    try { let {a} = undefined; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert.are.equal("caught\n", out)
end)

it("object destructure assignment with null RHS throws TypeError (#397)", function()
  local out = run_js([[
    let a;
    try { ({a} = null); console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert.are.equal("caught\n", out)
end)

it("object destructure assignment with undefined RHS throws TypeError (#397)", function()
  local out = run_js([[
    let a;
    try { ({a} = undefined); console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert.are.equal("caught\n", out)
end)

describe("$ identifier in destructuring", function()
  it("object destructuring with $ binding", function()
    local code = transpile_ok("let { $x } = obj;")
    assert(code:find("_0024_x", 1, true), "expected mangled $x in output")
  end)

  it("object destructuring with $ default — default used", function()
    local out = run_js("let { $x = 10 } = {};\nconsole.log($x);")
    assert.are.equal("10\n", out)
  end)

  it("object destructuring with $ default — value present", function()
    local out = run_js("let { $x = 10 } = { $x: 5 };\nconsole.log($x);")
    assert.are.equal("5\n", out)
  end)

  it("destructuring with boolean key 'true' (#593)", function()
    local out = run_js("var {true: a} = {true: 1};\nconsole.log(a);")
    assert.are.equal("1\n", out)
  end)

  it("nested array destructuring with null throws TypeError (#711)", function()
    local out = run_js([=[
    try { let [[x]] = [null]; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]=])
    assert.are.equal("caught\n", out)
  end)

  it("nested array destructuring with undefined throws TypeError (#711)", function()
    local out = run_js([=[
    try { let [[x]] = [undefined]; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]=])
    assert.are.equal("caught\n", out)
  end)

  it("arrow param nested array destructuring null throws TypeError (#711)", function()
    local out = run_js([=[
    var f = ([[x]]) => {};
    try { f([null]); console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]=])
    assert.are.equal("caught\n", out)
  end)

  it("array destructuring declaration with null throws TypeError (#711)", function()
    local out = run_js([=[
    try { let [a] = null; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]=])
    assert.are.equal("caught\n", out)
  end)

  it("array destructuring declaration with undefined throws TypeError (#711)", function()
    local out = run_js([=[
    try { let [a] = undefined; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]=])
    assert.are.equal("caught\n", out)
  end)
end)

describe("Chained assignment with destructuring patterns (#812)", function()
  it("chained object destructuring: result = { y: x } = { y: 42 }", function()
    local out = run_js([[
    let x, result;
    result = ({ y: x } = { y: 42 });
    console.log(x, JSON.stringify(result));
  ]])
    assert.are.equal('42 {"y":42}', out:match("^.+\n"):sub(1, -2))
  end)

  it("chained object destructuring with default: result = { y: x = 1 } = {}", function()
    local out = run_js([[
    let x, result;
    result = ({ y: x = 1 } = {});
    console.log(x, JSON.stringify(result));
  ]])
    assert.are.equal("1 {}", out:match("^.+\n"):sub(1, -2))
  end)

  it("chained array destructuring: result = [x] = [10]", function()
    local out = run_js([[
    let x, result;
    result = ([x] = [10]);
    console.log(x, JSON.stringify(result));
  ]])
    assert.are.equal("10 [10]", out:match("^.+\n"):sub(1, -2))
  end)

  it("triple chain with pattern: a = b = { z: x } = { z: 1 }", function()
    local out = run_js([[
    let a, b, x;
    a = b = ({ z: x } = { z: 1 });
    console.log(x, JSON.stringify(a), JSON.stringify(b));
  ]])
    assert.are.equal('1 {"z":1} {"z":1}', out:match("^.+\n"):sub(1, -2))
  end)

  it("member expression target in chain with pattern: obj.a = { y: x } = { y: 99 }", function()
    local out = run_js([[
    let x, obj = { a: 0 };
    obj.a = ({ y: x } = { y: 99 });
    console.log(x, JSON.stringify(obj.a));
  ]])
    assert.are.equal('99 {"y":99}', out:match("^.+\n"):sub(1, -2))
  end)

  it("member expression after pattern in chain: a = { z: x } = obj.b = { z: 1 }", function()
    local out = run_js([[
    let x, a, obj = { b: 0 };
    a = { z: x } = obj.b = { z: 1 };
    console.log(x, JSON.stringify(a), JSON.stringify(obj.b));
  ]])
    assert.are.equal('1 {"z":1} {"z":1}', out:match("^.+\n"):sub(1, -2))
  end)

  it(
    "nested destructuring in chained assignment: result = { a: { b } } = { a: { b: 1 } }",
    function()
      local out = run_js([[
    let b, result;
    result = ({ a: { b } } = { a: { b: 1 } });
    console.log(b, JSON.stringify(result));
  ]])
      assert.are.equal('1 {"a":{"b":1}}', out:match("^.+\n"):sub(1, -2))
    end
  )
end)

describe("Computed property names in destructuring (#760)", function()
  it("computed property in object pattern — string key", function()
    local out = run_js([[
      var key = "x";
      var {[key]: y} = {x: 42};
      console.log(y);
    ]])
    assert.are.equal("42\n", out)
  end)

  it("computed property with string literal key", function()
    local out = run_js([[
      var {["x"]: y} = {x: 42};
      console.log(y);
    ]])
    assert.are.equal("42\n", out)
  end)

  it("computed property with expression key", function()
    local out = run_js([[
      var {["x" + "y"]: z} = {xy: 99};
      console.log(z);
    ]])
    assert.are.equal("99\n", out)
  end)

  it("computed property with default value", function()
    local out = run_js([[
      var key = "z";
      var {[key]: y = 10} = {};
      console.log(y);
    ]])
    assert.are.equal("10\n", out)
  end)

  it("computed property with number key", function()
    local out = run_js([[
      var {[0]: y} = {"0": "hello"};
      console.log(y);
    ]])
    assert.are.equal("hello\n", out)
  end)

  it("computed property excluded from rest", function()
    local out = run_js([[
      var key = "x";
      var {[key]: y, ...rest} = {x: 1, a: 2, b: 3};
      console.log(y, rest.a, rest.b);
    ]])
    assert.are.equal("1 2 3\n", out)
  end)
end)

describe("Computed property names in assignment destructuring (#866)", function()
  it("computed property in assignment context — string literal key", function()
    local out = run_js([[
      var a;
      ({["a"]: a} = {a: 3});
      console.log(a);
    ]])
    assert.are.equal("3\n", out)
  end)

  it("computed property in assignment context — variable key", function()
    local out = run_js([[
      var k = "x";
      var y;
      ({[k]: y} = {x: 42});
      console.log(y);
    ]])
    assert.are.equal("42\n", out)
  end)

  it("computed property with default in assignment context", function()
    local out = run_js([[
      var x;
      ({["x"]: x = 5} = {});
      console.log(x);
    ]])
    assert.are.equal("5\n", out)
  end)
end)

describe("Rest element with binding pattern (#760)", function()
  it("rest with array pattern: var [...[a, b]] = [1, 2]", function()
    local out = run_js([=[
      var a, b;
      var [...[a, b]] = [1, 2];
      console.log(a, b);
    ]=])
    assert.are.equal("1 2\n", out)
  end)

  it("rest with array pattern and extra elements", function()
    local out = run_js([=[
      var first, rest_a, rest_b;
      var [first, ...[rest_a, rest_b]] = [10, 20, 30];
      console.log(first, rest_a, rest_b);
    ]=])
    assert.are.equal("10 20 30\n", out)
  end)

  it("rest with array pattern captures all remaining", function()
    local out = run_js([=[
      var a;
      var [...[a]] = [42];
      console.log(a);
    ]=])
    assert.are.equal("42\n", out)
  end)
end)

describe("Rest parameters with binding patterns (#867)", function()
  it("function with rest array pattern collects and destructures", function()
    local out = run_js([=[
      function f(...[a, b]) { return a + b; }
      console.log(f(1, 2));
    ]=])
    assert.are.equal("3\n", out)
  end)

  it("function with rest object pattern destructures rest array properties", function()
    local out = run_js([=[
      function f(...{length: n}) { return n; }
      console.log(f(1, 2, 3));
    ]=])
    assert.are.equal("3\n", out)
  end)

  it("arrow function with rest array pattern", function()
    local out = run_js([=[
      let f = (...[a, b]) => a + b;
      console.log(f(10, 20));
    ]=])
    assert.are.equal("30\n", out)
  end)
end)

describe("Rest with member expression targets in assignment destructuring (#890)", function()
  it("object rest with dot member expression", function()
    local out = run_js([=[
      var t = {};
      ({...t.rest} = {a: 1});
      console.log(t.rest.a);
    ]=])
    assert.are.equal("1\n", out)
  end)

  it("array rest with dot member expression", function()
    local out = run_js([=[
      var t = {};
      [...t.rest] = [4, 5];
      console.log(t.rest[0], t.rest[1]);
    ]=])
    assert.are.equal("4 5\n", out)
  end)

  it("object rest with computed member expression", function()
    local out = run_js([=[
      var o = {};
      ({...o["rest"]} = {b: 2});
      console.log(o["rest"].b);
    ]=])
    assert.are.equal("2\n", out)
  end)

  it("array rest with computed member expression", function()
    local out = run_js([=[
      var a = {};
      [...a["rest"]] = [4, 5];
      console.log(a["rest"][0], a["rest"][1]);
    ]=])
    assert.are.equal("4 5\n", out)
  end)

  it("object rest with mixed properties and member target", function()
    local out = run_js([=[
      var t = {};
      var x;
      ({x, ...t.rest} = {x: 1, y: 2});
      console.log(x, t.rest.y);
    ]=])
    assert.are.equal("1 2\n", out)
  end)

  it("object rest with chained member expression", function()
    local out = run_js([=[
      var o = {a: {}};
      ({...o.a.b} = {z: 9});
      console.log(o.a.b.z);
    ]=])
    assert.are.equal("9\n", out)
  end)
end)

describe("Rest element with nested pattern in assignment context (#908)", function()
  it("assignment rest with nested array pattern: [...[x]] = [] where x starts null", function()
    local out = run_js([=[
      var x = null;
      var vals = [];
      var result = [...[x]] = vals;
      console.log(typeof x, x === undefined, x === null);
    ]=])
    assert.are.equal("undefined true false\n", out)
  end)

  it("assignment rest with nested array pattern: [...[x, y]] = [1, 2]", function()
    local out = run_js([=[
      var x, y;
      [...[x, y]] = [1, 2];
      console.log(x, y);
    ]=])
    assert.are.equal("1 2\n", out)
  end)

  it(
    "assignment rest with nested object pattern: [...{length: len}] = [1, 2, 3] — extracts rest length",
    function()
      local out = run_js([=[
      var len;
      [...{length: len}] = [1, 2, 3];
      console.log(len);
    ]=])
      assert.are.equal("3\n", out)
    end
  )

  it("assignment object rest with nested object pattern: ({...{a}} = {a: 42})", function()
    local out = run_js([=[
      var a;
      ({...{a}} = {a: 42});
      console.log(a);
    ]=])
    assert.are.equal("42\n", out)
  end)

  -- #891: emit_assign_target 1-based index adjustment for computed numeric members
  describe("computed numeric member targets (#891)", function()
    it("destructuring into computed numeric member: [obj[0]] = [42]", function()
      local out = run_js([=[
        var obj = {};
        [obj[0]] = [42];
        console.log(obj[0]);
      ]=])
      assert.are.equal("42\n", out)
    end)

    it("destructuring into computed numeric member with multiple elements", function()
      local out = run_js([=[
        var obj = {};
        [obj[0], obj[1]] = [10, 20];
        console.log(obj[0], obj[1]);
      ]=])
      assert.are.equal("10 20\n", out)
    end)

    it("destructuring into computed numeric member with default", function()
      -- Note: default propagation to member expression targets is a
      -- separate pre-existing issue (not specific to numeric indices).
      -- Here we verify the non-undefined case works correctly.
      local out = run_js([=[
        var obj = {};
        [obj[0] = 99] = [7];
        console.log(obj[0]);
      ]=])
      assert.are.equal("7\n", out)
    end)

    it("object destructuring into computed numeric member", function()
      local out = run_js([=[
        var obj = {};
        ({x: obj[0]} = {x: 7});
        console.log(obj[0]);
      ]=])
      assert.are.equal("7\n", out)
    end)

    it("compound assignment on computed numeric member: arr[0] += 10", function()
      local out = run_js([=[
        var arr = [1, 2, 3];
        arr[0] += 10;
        console.log(arr[0], arr[1], arr[2]);
      ]=])
      assert.are.equal("11 2 3\n", out)
    end)

    it("simple assignment to computed numeric member", function()
      local out = run_js([=[
        var obj = {};
        obj[0] = 42;
        console.log(obj[0]);
      ]=])
      assert.are.equal("42\n", out)
    end)
  end)

  describe("Default values with member expression targets (#947)", function()
    it("dot member with default, undefined value", function()
      local out = run_js([=[
      var obj = {};
      [obj.x = 99] = [undefined];
      console.log(obj.x);
    ]=])
      assert.are.equal("99\n", out)
    end)

    it("dot member with default, defined value", function()
      local out = run_js([=[
      var obj = {};
      [obj.x = 99] = [7];
      console.log(obj.x);
    ]=])
      assert.are.equal("7\n", out)
    end)

    it("computed member with default, undefined value", function()
      local out = run_js([=[
      var obj = {};
      [obj[0] = 99] = [undefined];
      console.log(obj[0]);
    ]=])
      assert.are.equal("99\n", out)
    end)

    it("computed member with default, defined value", function()
      local out = run_js([=[
      var obj = {};
      [obj[0] = 99] = [7];
      console.log(obj[0]);
    ]=])
      assert.are.equal("7\n", out)
    end)

    it("object destructuring with member target and default", function()
      local out = run_js([=[
      var obj = {};
      ({x: obj.y = 42} = {x: undefined});
      console.log(obj.y);
    ]=])
      assert.are.equal("42\n", out)
    end)

    it("existing property overwritten by default", function()
      local out = run_js([=[
      var obj = {x: 42};
      [obj.x = 99] = [undefined];
      console.log(obj.x);
    ]=])
      assert.are.equal("99\n", out)
    end)

    it("__proto__ dot member target with default, undefined value", function()
      local out = run_js([=[
      var obj = {};
      [obj.__proto__ = Array.prototype] = [undefined];
      console.log(obj instanceof Array);
    ]=])
      assert.are.equal("true\n", out)
    end)

    it('__proto__ computed member target with default, undefined value', function()
      local out = run_js([=[
      var obj = {};
      [obj["__proto__"] = Array.prototype] = [undefined];
      console.log(obj instanceof Array);
    ]=])
      assert.are.equal("true\n", out)
    end)
  end)
end)
