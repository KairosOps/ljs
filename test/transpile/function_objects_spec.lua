local H = require("test.helpers.transpile")
local run_js = H.run_js

describe("Unit tests — runtime methods are wrapped in _ljs_fn", function()
  it("_ljs_function_prototype.call is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("_ljs_function_prototype.call = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped call"
    )
  end)

  it("_ljs_function_prototype.apply is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("_ljs_function_prototype.apply = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped apply"
    )
  end)

  it("_ljs_object_prototype.toString is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("_ljs_object_prototype.toString = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped toString"
    )
  end)

  it("_ljs_object_prototype.hasOwnProperty is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("_ljs_object_prototype.hasOwnProperty = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped hasOwnProperty"
    )
  end)

  it("_ljs_object_prototype.valueOf is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("_ljs_object_prototype.valueOf = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped valueOf"
    )
  end)

  it("Object.create is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(code:find("Object.create = _ljs_fn(", 1, true), "expected _ljs_fn-wrapped Object.create")
  end)

  it("Array.prototype.push is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("Array.prototype.push = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped push"
    )
  end)

  it("Array.prototype.pop is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("Array.prototype.pop = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped pop"
    )
  end)

  it("Array.prototype.join is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("Array.prototype.join = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped join"
    )
  end)

  it("Array.prototype.toString is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("Array.prototype.toString = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped Array.prototype.toString"
    )
  end)

  it("Array.prototype.map is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("Array.prototype.map = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped map"
    )
  end)

  it("Error.prototype.toString is wrapped in _ljs_fn", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("Error.prototype.toString = _ljs_fn(function", 1, true),
      "expected _ljs_fn-wrapped Error.prototype.toString"
    )
  end)
end)

describe("Integration tests — extracting methods and calling .call()/.apply()", function()
  -- Object.prototype methods extracted and called with .call()

  it("extracted hasOwnProperty.call works", function()
    local out = run_js([[
    let o = { x: 1 };
    let fn = o.hasOwnProperty;
    console.log(fn.call(o, "x"));
    console.log(fn.call(o, "y"));
  ]])
    assert.are.equal("true\nfalse\n", out)
  end)

  it("extracted toString.call works", function()
    local out = run_js([[
    let o = { a: 1 };
    let fn = o.toString;
    console.log(fn.call(o));
  ]])
    assert.are.equal("[object Object]\n", out)
  end)

  it("extracted valueOf.call works", function()
    local out = run_js([[
    let o = { a: 1 };
    let fn = o.valueOf;
    console.log(fn.call(o) === o);
  ]])
    assert.are.equal("true\n", out)
  end)

  -- Function.prototype methods extracted and called with .call()

  it("extracted Function.prototype.call.call works", function()
    local out = run_js([[
    function greet() { return "Hello, " + this.name; }
    let callFn = greet.call;
    console.log(callFn.call(greet, { name: "World" }));
  ]])
    assert.are.equal("Hello, World\n", out)
  end)

  it("extracted Function.prototype.apply.call works", function()
    local out = run_js([[
    function add(a, b) { return a + b; }
    let applyFn = add.apply;
    console.log(applyFn.call(add, null, [3, 4]));
  ]])
    assert.are.equal("7\n", out)
  end)

  it("extracted Function.prototype.call.apply works", function()
    local out = run_js([[
    function greet() { return "Hello, " + this.name; }
    let callFn = greet.call;
    console.log(callFn.apply(greet, [{ name: "Applied" }]));
  ]])
    assert.are.equal("Hello, Applied\n", out)
  end)

  -- Array.prototype methods extracted and called with .call()

  it("extracted Array.prototype.push.call works", function()
    local out = run_js([[
    let arr = [1, 2];
    let push = arr.push;
    let len = push.call(arr, 3, 4);
    console.log(arr.length);
    console.log(len);
    console.log(arr[2]);
    console.log(arr[3]);
  ]])
    assert.are.equal("4\n4\n3\n4\n", out)
  end)

  it("extracted Array.prototype.pop.call works", function()
    local out = run_js([[
    let arr = [1, 2, 3];
    let pop = arr.pop;
    let val = pop.call(arr);
    console.log(val);
    console.log(arr.length);
  ]])
    assert.are.equal("3\n2\n", out)
  end)

  it("extracted Array.prototype.join.call works", function()
    local out = run_js([[
    let arr = [1, 2, 3];
    let join = arr.join;
    console.log(join.call(arr, "-"));
  ]])
    assert.are.equal("1-2-3\n", out)
  end)

  it("extracted Array.prototype.toString.call works", function()
    local out = run_js([[
    let arr = [1, 2, 3];
    let toString = arr.toString;
    console.log(toString.call(arr));
  ]])
    assert.are.equal("1,2,3\n", out)
  end)

  it("extracted Array.prototype.map.call works", function()
    local out = run_js([[
    let arr = [1, 2, 3];
    let map = arr.map;
    let result = map.call(arr, function(x) { return x * 2; });
    console.log(result[0]);
    console.log(result[1]);
    console.log(result[2]);
  ]])
    assert.are.equal("2\n4\n6\n", out)
  end)

  -- Error.prototype methods extracted and called

  it("extracted Error.prototype.toString.call works", function()
    local out = run_js([[
    let e = new Error("test error");
    let fn = e.toString;
    console.log(fn.call(e));
  ]])
    assert.are.equal("Error: test error\n", out)
  end)

  it("extracted TypeError.prototype.toString.call works", function()
    local out = run_js([[
    let e = new TypeError("bad type");
    let fn = e.toString;
    console.log(fn.call(e));
  ]])
    assert.are.equal("TypeError: bad type\n", out)
  end)

  -- Object.create extracted and called

  it("extracted Object.create.call works", function()
    local out = run_js([[
    let create = Object.create;
    let proto = { greet: "hello" };
    let o = create.call(Object, proto);
    console.log(o.greet);
  ]])
    assert.are.equal("hello\n", out)
  end)

  -- Direct prototype method calls (without extraction)

  it("Object.prototype.hasOwnProperty.call(obj, key) works", function()
    local out = run_js([[
    let o = { x: 1 };
    console.log(Object.prototype.hasOwnProperty.call(o, "x"));
    console.log(Object.prototype.hasOwnProperty.call(o, "y"));
  ]])
    assert.are.equal("true\nfalse\n", out)
  end)

  it("Array.prototype.push.call(arr, val) works", function()
    local out = run_js([[
    let arr = [1];
    Array.prototype.push.call(arr, 2, 3);
    console.log(arr.length);
    console.log(arr[1]);
    console.log(arr[2]);
  ]])
    assert.are.equal("3\n2\n3\n", out)
  end)

  it("Array.prototype.pop.call(arr) works", function()
    local out = run_js([[
    let arr = [10, 20];
    let val = Array.prototype.pop.call(arr);
    console.log(val);
    console.log(arr.length);
  ]])
    assert.are.equal("20\n1\n", out)
  end)

  -- Class methods extracted and called with .call()

  it("extracted class method .call works", function()
    local out = run_js([[
    class Greeter {
      greet() { return "Hello, " + this.name; }
    }
    let g = new Greeter();
    g.name = "World";
    let fn = g.greet;
    console.log(fn.call(g));
    console.log(fn.call({ name: "Other" }));
  ]])
    assert.are.equal("Hello, World\nHello, Other\n", out)
  end)

  it("extracted class static method .call works", function()
    local out = run_js([[
    class Foo {
      static identity(x) { return x; }
    }
    let fn = Foo.identity;
    console.log(fn.call(Foo, 42));
  ]])
    assert.are.equal("42\n", out)
  end)

  it("class expression method .call works", function()
    local out = run_js([[
    let Foo = class {
      double(x) { return x * 2; }
    };
    let f = new Foo();
    let fn = f.double;
    console.log(fn.call(f, 5));
  ]])
    assert.are.equal("10\n", out)
  end)

  it("class with extends: extracted method .call works", function()
    local out = run_js([[
    class Animal {
      speak() { return this.name + " speaks"; }
    }
    class Dog extends Animal {
      bark() { return this.name + " barks"; }
    }
    let d = new Dog();
    d.name = "Rex";
    let fn = d.speak;
    console.log(fn.call(d));
    let fn2 = d.bark;
    console.log(fn2.call(d));
  ]])
    assert.are.equal("Rex speaks\nRex barks\n", out)
  end)

  -- Method on extracted function still works (no regression)

  it("extracted method still works with .apply", function()
    local out = run_js([[
    let arr = [1, 2];
    let push = arr.push;
    push.apply(arr, [3, 4]);
    console.log(arr.length);
    console.log(arr[2]);
    console.log(arr[3]);
  ]])
    assert.are.equal("4\n3\n4\n", out)
  end)

  -- Chained .call (call.call) — the ultimate edge case

  it("Function.prototype.call.call(fn, thisArg) works", function()
    local out = run_js([[
    function greet() { return "hi " + this.name; }
    console.log(Function.prototype.call.call(greet, { name: "test" }));
  ]])
    assert.are.equal("hi test\n", out)
  end)

  it("Function.prototype.apply.call(fn, thisArg, args) works", function()
    local out = run_js([[
    function add(a, b) { return a + b; }
    console.log(Function.prototype.apply.call(add, null, [10, 20]));
  ]])
    assert.are.equal("30\n", out)
  end)

  -- hasOwnProperty on extracted method itself

  it("extracted method hasOwnProperty via Function.prototype chain", function()
    local out = run_js([[
    let arr = [1, 2];
    let push = arr.push;
    console.log(typeof push.call);
    console.log(push.hasOwnProperty("call") === false);
  ]])
    assert.are.equal("function\ntrue\n", out)
  end)

  -- console methods (already wrapped, verify they still work)

  it("console.log extraction and .call still works", function()
    local out = run_js([[
    let log = console.log;
    log.call(null, "extracted");
  ]])
    assert.are.equal("extracted\n", out)
  end)

  it("console.error extraction and .call still works", function()
    local out = run_js([[
    let err = console.error;
    err.call(null, "err msg");
  ]])
    assert.are.equal("err msg\n", out)
  end)

  -- Math methods (already wrapped, verify they still work via .call)

  it("Math.max.call works", function()
    local out = run_js([[
    let m = Math.max;
    console.log(m.call(Math, 1, 5, 3));
  ]])
    assert.are.equal("5\n", out)
  end)

  it("Math.floor.apply works", function()
    local out = run_js([[
    let f = Math.floor;
    console.log(f.apply(Math, [3.7]));
  ]])
    assert.are.equal("3\n", out)
  end)

  -- Array.isArray, Array.from, Array.of (already wrapped)

  it("Array.isArray.call works", function()
    local out = run_js([[
    let isArr = Array.isArray;
    console.log(isArr.call(Array, [1, 2]));
    console.log(isArr.call(Array, "hello"));
  ]])
    assert.are.equal("true\nfalse\n", out)
  end)

  it("Array.of.call works", function()
    local out = run_js([[
    let makeArr = Array.of;
    let arr = makeArr.call(Array, 1, 2, 3);
    console.log(arr.length);
    console.log(arr[0]);
  ]])
    assert.are.equal("3\n1\n", out)
  end)

  -- JSON.parse and JSON.stringify (already wrapped)

  it("JSON.parse.call works", function()
    local out = run_js([[
    let parse = JSON.parse;
    let obj = parse.call(JSON, '{"a":1}');
    console.log(obj.a);
  ]])
    assert.are.equal("1\n", out)
  end)

  it("JSON.stringify.call works", function()
    local out = run_js([[
    let stringify = JSON.stringify;
    let s = stringify.call(JSON, { x: 42 });
    console.log(s);
  ]])
    assert.are.equal('{"x":42}\n', out)
  end)

  -- typeof on extracted methods

  it("typeof extracted method is function", function()
    local out = run_js([[
    let arr = [1];
    console.log(typeof arr.push);
    let push = arr.push;
    console.log(typeof push);
    let obj = {};
    console.log(typeof obj.hasOwnProperty);
    let hop = obj.hasOwnProperty;
    console.log(typeof hop);
  ]])
    assert.are.equal("function\nfunction\nfunction\nfunction\n", out)
  end)
end)
