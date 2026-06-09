local H = require("test.helpers.transpile")
local transpile_ok, run_js = H.transpile_ok, H.run_js

describe("Spread tests", function()
  it("array with spread [...a] transpiles using _ljs_spread", function()
    local code = transpile_ok("[...a]")
    assert(code:find("_ljs_spread_build", 1, true), "expected _ljs_spread_build helper")
  end)

  it("array with spread [...a] produces flattened array", function()
    local out = run_js("let a = [1, 2, 3]; let b = [...a]; console.log(b.length);")
    assert.are.equal("3\n", out)
  end)

  it("array with spread elements [...a] has correct values", function()
    local out = run_js("let a = [10, 20]; let b = [...a]; console.log(b[0], b[1]);")
    assert.are.equal("10 20\n", out)
  end)

  it("array with spread and literal [1, ...a]", function()
    local out = run_js("let a = [2, 3]; let b = [1, ...a]; console.log(b.length);")
    assert.are.equal("3\n", out)
  end)

  it("array with spread in middle [1, ...a, 4]", function()
    local out = run_js("let a = [2, 3]; let b = [1, ...a, 4]; console.log(b.length);")
    assert.are.equal("4\n", out)
  end)

  it("array with multiple spreads [...a, ...b]", function()
    local out =
      run_js("let a = [1, 2]; let b = [3, 4]; let c = [...a, ...b]; console.log(c.length);")
    assert.are.equal("4\n", out)
  end)

  it("call with spread fn(...a)", function()
    local out =
      run_js("function sum(a, b) { return a + b; }\nlet args = [3, 4]; console.log(sum(...args));")
    assert.are.equal("7\n", out)
  end)

  it("call with mixed args fn(1, ...a, 2)", function()
    local out = run_js(
      "function f(a, b, c) { return a + b + c; }\nlet args = [10]; console.log(f(1, ...args, 2));"
    )
    assert.are.equal("13\n", out)
  end)

  it("new with spread new Fn(...a)", function()
    local out = run_js(
      "function Pair(x, y) { this.x = x; this.y = y; }\nlet args = [10, 20]; let p = new Pair(...args); console.log(p.x, p.y);"
    )
    assert.are.equal("10 20\n", out)
  end)

  it("method call with spread obj.fn(...a)", function()
    local out = run_js(
      "let obj = { add: function(a, b) { return a + b; } };\nlet args = [5, 3]; console.log(obj.add(...args));"
    )
    assert.are.equal("8\n", out)
  end)

  it('spread string in array [..."abc"] produces chars', function()
    local out = run_js([[let r = [..."abc"]; console.log(r.length, r[0], r[1], r[2]);]])
    assert.are.equal("3 a b c\n", out)
  end)

  it('mixed literal and string spread [1, ..."xy"]', function()
    local out = run_js([[let r = [1, ..."xy"]; console.log(r.length, r[0], r[1], r[2]);]])
    assert.are.equal("3 1 x y\n", out)
  end)

  it('spread string in function call fn(..."ab")', function()
    local out = run_js([[function f(a, b) { console.log(a, b); } let r = f(..."ab");]])
    assert.are.equal("a b\n", out)
  end)

  it('mixed array and string spread [...a, ..."de"]', function()
    local out = run_js(
      [[let a = [1, 2]; let r = [...a, ..."de"]; console.log(r.length, r[0], r[1], r[2], r[3]);]]
    )
    assert.are.equal("4 1 2 d e\n", out)
  end)

  it("spread with undeclared variable throws ReferenceError (#709)", function()
    local out = run_js([[
    try { var r = [...undeclaredVar]; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
    assert.are.equal("caught\n", out)
  end)

  it("spread with null throws TypeError (#709)", function()
    local out = run_js([[
    try { var r = [...null]; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
    assert.are.equal("caught\n", out)
  end)

  it("spread with undefined throws TypeError (#709)", function()
    local out = run_js([[
    try { var r = [...undefined]; console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
    assert.are.equal("caught\n", out)
  end)
end)

describe("Object spread tests", function()
  it("object spread {...a} transpiles using _ljs_object_spread", function()
    local code = transpile_ok("({...a})")
    assert(code:find("_ljs_object_spread", 1, true), "expected _ljs_object_spread helper")
  end)

  it("object spread {...a} copies properties", function()
    local out = run_js("let a = {x: 1}; let b = {...a}; console.log(b.x);")
    assert.are.equal("1\n", out)
  end)

  it("object spread override before: {x:2, ...{x:1}} produces x=1", function()
    local out = run_js("let b = {x: 2, ...{x: 1}}; console.log(b.x);")
    assert.are.equal("1\n", out)
  end)

  it("object spread override after: {...{x:1}, x:2} produces x=2", function()
    local out = run_js("let b = {...{x: 1}, x: 2}; console.log(b.x);")
    assert.are.equal("2\n", out)
  end)

  it("object spread multiple {...a, ...b}", function()
    local out =
      run_js("let a = {x: 1}; let b = {y: 2}; let c = {...a, ...b}; console.log(c.x, c.y);")
    assert.are.equal("1 2\n", out)
  end)

  it("object spread with null silently ignored", function()
    local out = run_js("let b = {x: 1, ...null}; console.log(b.x);")
    assert.are.equal("1\n", out)
  end)

  it("object spread with undefined silently ignored", function()
    local out = run_js("let b = {x: 1, ...undefined}; console.log(b.x);")
    assert.are.equal("1\n", out)
  end)

  it('object spread string {..."ab"} produces indexed chars', function()
    local out = run_js([[let b = {..."ab"}; console.log(b["0"], b["1"]);]])
    assert.are.equal("a b\n", out)
  end)

  it("object spread mixed props and spread {a:1, ...obj, b:2}", function()
    local out =
      run_js("let obj = {m: 10}; let r = {a: 1, ...obj, b: 2}; console.log(r.a, r.m, r.b);")
    assert.are.equal("1 10 2\n", out)
  end)

  it("object spread with computed key", function()
    local out = run_js(
      "let k = 'dynamic'; let a = {x: 1}; let b = {[k]: 5, ...a}; console.log(b.dynamic, b.x);"
    )
    assert.are.equal("5 1\n", out)
  end)

  it("object spread with number literal {...5} produces empty object", function()
    local out = run_js("let b = {...5}; console.log(Object.keys(b).length);")
    assert.are.equal("0\n", out)
  end)

  it("object spread with boolean literal {...true} produces empty object", function()
    local out = run_js("let b = {...true}; console.log(Object.keys(b).length);")
    assert.are.equal("0\n", out)
  end)
end)
