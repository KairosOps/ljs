local H = require("test.helpers.transpile")
local run_js, expr_code = H.run_js, H.expr_code

describe("Unit tests — _ljs_object_prototype", function()
  it("_ljs_object_prototype declared before helpers", function()
    local code = H.transpile_ok("let x = 1;")
    local obj_proto_pos = code:find("local _ljs_object_prototype", 1, true)
    local ctor_pos = code:find("local function _ljs_ctor", 1, true)
    assert(obj_proto_pos, "expected _ljs_object_prototype declaration")
    assert(ctor_pos, "expected _ljs_ctor definition")
    assert(obj_proto_pos < ctor_pos, "_ljs_object_prototype must come before _ljs_ctor")
  end)

  it("Object.prototype is _ljs_object_prototype", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("Object.prototype = _ljs_object_prototype", 1, true),
      "expected Object.prototype assignment"
    )
  end)

  it("_ljs_object_prototype has toString", function()
    local code = H.transpile_ok("let x = 1;")
    assert(code:find("_ljs_object_prototype.toString", 1, true), "expected toString method")
  end)

  it("_ljs_object_prototype has hasOwnProperty", function()
    local code = H.transpile_ok("let x = 1;")
    assert(
      code:find("_ljs_object_prototype.hasOwnProperty", 1, true),
      "expected hasOwnProperty method"
    )
  end)
end)

describe("Integration tests — Object.prototype methods", function()
  it("toString returns [object Object]", function()
    local out = run_js([[
    let o = {};
    console.log(o.toString());
  ]])
    assert.are.equal("[object Object]\n", out)
  end)

  it("hasOwnProperty returns true for own property", function()
    local out = run_js([[
    let o = { x: 1 };
    console.log(o.hasOwnProperty("x"));
    console.log(o.hasOwnProperty("y"));
  ]])
    assert.are.equal("true\nfalse\n", out)
  end)

  it("valueOf returns the object itself", function()
    local out = run_js([[
    let o = { x: 1 };
    let v = o.valueOf();
    console.log(v === o);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("constructor instances inherit Object.prototype methods", function()
    local out = run_js([[
    function Foo(x) { this.x = x; }
    let f = new Foo(5);
    console.log(f.hasOwnProperty("x"));
    console.log(f.toString());
  ]])
    assert.are.equal("true\n[object Object]\n", out)
  end)

  it("class instances inherit Object.prototype methods", function()
    local out = run_js([[
    class Foo {
      constructor(x) { this.x = x; }
    }
    let f = new Foo(5);
    console.log(f.hasOwnProperty("x"));
    console.log(f.toString());
  ]])
    assert.are.equal("true\n[object Object]\n", out)
  end)

  it("Object.create(null) has no toString", function()
    local out = run_js([[
    let o = Object.create(null);
    console.log(o.toString === undefined);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("prototype chain: instance -> class proto -> Object.prototype", function()
    local out = run_js([[
    class Animal {
      constructor(name) { this.name = name; }
    }
    let a = new Animal("cat");
    console.log(a.hasOwnProperty("name"));
    console.log(a.toString());
    console.log(a.valueOf() === a);
  ]])
    assert.are.equal("true\n[object Object]\ntrue\n", out)
  end)

  it("Object.prototype.constructor === Object", function()
    local out = run_js([[
    console.log(Object.prototype.constructor === Object);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("__proto__ getter: ({}).__proto__ === Object.prototype", function()
    local out = run_js([[
    console.log(({}).__proto__ === Object.prototype);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("__proto__ getter: Object.prototype.__proto__ is null", function()
    local out = run_js([[
    console.log(Object.prototype.__proto__);
  ]])
    assert.are.equal("null\n", out)
  end)

  it("__proto__ setter: reassign prototype and inherit", function()
    local out = run_js([[
    let parent = { x: 42 };
    let obj = {};
    obj.__proto__ = parent;
    console.log(obj.x);
  ]])
    assert.are.equal("42\n", out)
  end)

  it("__proto__ setter: set to null breaks prototype chain", function()
    local out = run_js([[
    let obj = {};
    obj.__proto__ = null;
    console.log(obj.toString === undefined);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("__proto__ setter: non-object value is no-op", function()
    local out = run_js([[
    let obj = {};
    obj.__proto__ = 42;
    console.log(obj.toString === undefined);
  ]])
    assert.are.equal("false\n", out)
  end)

  it("__proto__ computed access returns prototype", function()
    local out = run_js([[
    let obj = {};
    console.log(obj["__proto__"] === Object.prototype);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("__proto__ on constructor instance", function()
    local out = run_js([[
    function Foo() {}
    let f = new Foo();
    console.log(f.__proto__ === Foo.prototype);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("__proto__ getter on function returns Function.prototype", function()
    local out = run_js([[
    function foo() {}
    console.log(foo.__proto__ === Function.prototype);
  ]])
    assert.are.equal("true\n", out)
  end)

  it('__proto__ computed setter: obj["__proto__"] = parent', function()
    local out = run_js([[
    let parent = { x: 99 };
    let obj = {};
    obj["__proto__"] = parent;
    console.log(obj.x);
  ]])
    assert.are.equal("99\n", out)
  end)

  it("__proto__ assignment expression returns value", function()
    local out = run_js([[
    let parent = { x: 7 };
    let obj = {};
    let r = (obj.__proto__ = parent);
    console.log(r === parent);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("__proto__ destructuring target", function()
    local out = run_js([[
    let parent = { x: 55 };
    let obj = {};
    [obj.__proto__] = [parent];
    console.log(obj.__proto__ === parent);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("string primitive __proto__ returns String.prototype", function()
    local out = run_js([[
    console.log("hello".__proto__ === String.prototype);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("hasOwnProperty.call(null, key) throws TypeError (#1171)", function()
    local out = run_js([[
    try {
      Object.prototype.hasOwnProperty.call(null, "x");
      console.log("no error");
    } catch(e) {
      console.log("error");
    }
  ]])
    assert.are.equal("error\n", out)
  end)

  it("hasOwnProperty.call(undefined, key) throws TypeError (#1171)", function()
    local out = run_js([[
    try {
      Object.prototype.hasOwnProperty.call(undefined, "x");
      console.log("no error");
    } catch(e) {
      console.log("error");
    }
  ]])
    assert.are.equal("error\n", out)
  end)

  it("isPrototypeOf.call(null, {}) throws TypeError (#1171)", function()
    local out = run_js([[
    try {
      Object.prototype.isPrototypeOf.call(null, {});
      console.log("no error");
    } catch(e) {
      console.log("error");
    }
  ]])
    assert.are.equal("error\n", out)
  end)

  it("isPrototypeOf.call(undefined, {}) throws TypeError (#1171)", function()
    local out = run_js([[
    try {
      Object.prototype.isPrototypeOf.call(undefined, {});
      console.log("no error");
    } catch(e) {
      console.log("error");
    }
  ]])
    assert.are.equal("error\n", out)
  end)

  it("valueOf.call(null) throws TypeError (#1171)", function()
    local out = run_js([[
    try {
      Object.prototype.valueOf.call(null);
      console.log("no error");
    } catch(e) {
      console.log("error");
    }
  ]])
    assert.are.equal("error\n", out)
  end)

  it("valueOf.call(undefined) throws TypeError (#1171)", function()
    local out = run_js([[
    try {
      Object.prototype.valueOf.call(undefined);
      console.log("no error");
    } catch(e) {
      console.log("error");
    }
  ]])
    assert.are.equal("error\n", out)
  end)

  it("hasOwnProperty.call(42, 'toString') returns false (no error) (#1171)", function()
    local out = run_js([[
    console.log(Object.prototype.hasOwnProperty.call(42, "toString"));
  ]])
    assert.are.equal("false\n", out)
  end)

  it("isPrototypeOf.call('hello', String.prototype) returns false (no error) (#1171)", function()
    local out = run_js([[
    console.log(Object.prototype.isPrototypeOf.call("hello", String.prototype));
  ]])
    assert.are.equal("false\n", out)
  end)

  it("valueOf.call(42) returns a Number object (no error) (#1171)", function()
    local out = run_js([[
    let v = Object.prototype.valueOf.call(42);
    console.log(typeof v);
    console.log(v instanceof Number);
  ]])
    assert.are.equal("object\ntrue\n", out)
  end)
end)
