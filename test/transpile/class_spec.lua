local H = require("test.helpers.transpile")
local expr_code, run_js, emit_ok = H.expr_code, H.run_js, H.emit_ok

describe("Class tests", function()
  it("_ljs_ctor wrapping for class", function()
    local code = H.transpile_ok("class Foo {}")
    assert(
      code:find("local Foo = _ljs_ctor(function(_ljs_this)", nil, true),
      "expected _ljs_ctor wrapping"
    )
  end)

  it("constructor body emitted", function()
    local code = H.transpile_ok("class Foo { constructor(x) { this.x = x; } }")
    assert(
      code:find("local Foo = _ljs_ctor(function(_ljs_this, x)", nil, true),
      "expected ctor with params"
    )
    assert(code:find("_ljs_put_strict"), "expected _ljs_put_strict for this.x assignment")
  end)

  it("method assigned to prototype", function()
    local code = H.transpile_ok("class Foo { method() { return 1; } }")
    assert(code:find('Foo%.prototype%["method"%]'), "expected prototype assignment")
  end)

  it("static method assigned to constructor", function()
    local code = H.transpile_ok("class Foo { static create() { return 1; } }")
    assert(code:find('Foo%["create"%]'), "expected static on constructor")
    local ecode = emit_ok("class Foo { static create() { return 1; } }")
    assert(not ecode:find('Foo%.prototype%["create"%]'), "static should NOT be on prototype")
  end)

  it("extends sets up prototype chain", function()
    local code = H.transpile_ok("class Dog extends Animal {}")
    assert(
      code:find("Dog%.prototype = _ljs_object_create%(nil, Animal%.prototype%)"),
      "expected prototype chain setup"
    )
  end)

  it("extends restores constructor", function()
    local code = H.transpile_ok("class Dog extends Animal {}")
    assert(code:find("Dog%.prototype%.constructor = Dog"), "expected constructor restore")
  end)

  it("default ctor with extends forwards args", function()
    local code = H.transpile_ok("class Dog extends Animal {}")
    assert(code:find("function%(_ljs_this, %.%.%.%)"), "expected vararg params")
    assert(
      code:find("_ljs_call_this%(Animal, _ljs_arrow_this, %.%.%.%)"),
      "expected super forwarding"
    )
  end)

  it("super() in constructor", function()
    local code = H.transpile_ok('class Dog extends Animal { constructor() { super("Rex"); } }')
    assert(
      code:find('_ljs_call_this%(Animal, _ljs_arrow_this, "Rex"%)'),
      "expected super call via _ljs_call_this"
    )
  end)

  it("super.method() uses _ljs_super_call", function()
    local code = H.transpile_ok("class Dog extends Animal { speak() { return super.speak(); } }")
    assert(code:find("_ljs_super_call"), "expected _ljs_super_call")
    -- GetSuperBase resolves to _ljs_get_proto(Dog.prototype) (the HomeObject's
    -- proto), not a hardcoded parent reference.
    assert(code:find("_ljs_get_proto"), "expected _ljs_get_proto for super base")
  end)

  it("super.prop property access", function()
    -- Behavioral: super.x reads through GetSuperBase = the prototype of the
    -- method's HomeObject (Dog.prototype), so it resolves to Animal.prototype.x.
    local out = run_js([[
      class Animal { speak() { return "woof"; } }
      Animal.prototype.x = 42;
      class Dog extends Animal { get() { return super.x; } }
      console.log((new Dog()).get());
    ]])
    assert.are.equal("42\n", out)
  end)

  it("basic class construct + method call", function()
    local out = run_js([[
    class Foo {
      constructor(x) { this.x = x; }
      get() { return this.x; }
    }
    let f = new Foo(42);
    console.log(f.get());
  ]])
    assert.are.equal("42\n", out)
  end)

  it("typeof class is function", function()
    local out = run_js([[
    class Foo {}
    console.log(typeof Foo);
  ]])
    assert.are.equal("function\n", out)
  end)

  it("Foo.prototype.constructor === Foo", function()
    local out = run_js([[
    class Foo {}
    console.log(Foo.prototype.constructor === Foo);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("instanceof own class", function()
    local out = run_js([[
    class Foo {}
    let f = new Foo();
    console.log(f instanceof Foo);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("class expression works", function()
    local out = run_js([[
    let Foo = class { constructor(x) { this.x = x; } };
    let f = new Foo(5);
    console.log(f.x);
  ]])
    assert.are.equal("5\n", out)
  end)

  it("named class expression", function()
    local out = run_js([[
    let F = class Foo { constructor() { this.name = "test"; } };
    let f = new F();
    console.log(f.name);
  ]])
    assert.are.equal("test\n", out)
  end)

  it("extends inherits methods", function()
    local out = run_js([[
    class Animal {
      constructor(name) { this.name = name; }
      speak() { return this.name + " speaks"; }
    }
    class Dog extends Animal {}
    let d = new Dog("Rex");
    console.log(d.speak());
  ]])
    assert.are.equal("Rex speaks\n", out)
  end)

  it("instanceof parent class", function()
    local out = run_js([[
    class Animal {}
    class Dog extends Animal {}
    let d = new Dog();
    console.log(d instanceof Animal);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("instanceof own class with extends", function()
    local out = run_js([[
    class Animal {}
    class Dog extends Animal {}
    let d = new Dog();
    console.log(d instanceof Dog);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("override method", function()
    local out = run_js([[
    class Animal {
      constructor(name) { this.name = name; }
      speak() { return this.name + " speaks"; }
    }
    class Dog extends Animal {
      speak() { return this.name + " barks"; }
    }
    let d = new Dog("Rex");
    console.log(d.speak());
  ]])
    assert.are.equal("Rex barks\n", out)
  end)

  it("super.method() in override", function()
    local out = run_js([[
    class Animal {
      constructor(name) { this.name = name; }
      speak() { return this.name + " speaks"; }
    }
    class Dog extends Animal {
      speak() { return super.speak() + " loudly"; }
    }
    let d = new Dog("Rex");
    console.log(d.speak());
  ]])
    assert.are.equal("Rex speaks loudly\n", out)
  end)

  it("static method call", function()
    local out = run_js([[
    class Foo {
      static hello() { return "world"; }
    }
    console.log(Foo.hello());
  ]])
    assert.are.equal("world\n", out)
  end)

  it("static method this is class", function()
    local out = run_js([[
    class Foo {
      static identity() { return this; }
    }
    console.log(Foo.identity() === Foo);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("three levels of inheritance", function()
    local out = run_js([[
    class Animal {
      constructor(name) { this.name = name; }
      speak() { return this.name + " speaks"; }
    }
    class Dog extends Animal {
      speak() { return super.speak() + " (dog)"; }
    }
    class Puppy extends Dog {
      speak() { return super.speak() + " (puppy)"; }
    }
    let p = new Puppy("Tiny");
    console.log(p.speak());
  ]])
    assert.are.equal("Tiny speaks (dog) (puppy)\n", out)
  end)

  it("class with no methods — instance is object", function()
    local out = run_js([[
    class Foo {}
    let f = new Foo();
    console.log(typeof f);
  ]])
    assert.are.equal("object\n", out)
  end)

  it("explicit super() in constructor sets properties", function()
    local out = run_js([[
    class A {
      constructor() { this.x = 1; }
    }
    class B extends A {
      constructor() { super(); }
    }
    let b = new B();
    console.log(b.x);
  ]])
    assert.are.equal("1\n", out)
  end)

  it("explicit super() with args forwards them", function()
    local out = run_js([[
    class A {
      constructor(x) { this.x = x; }
    }
    class B extends A {
      constructor() { super(42); }
    }
    let b = new B();
    console.log(b.x);
  ]])
    assert.are.equal("42\n", out)
  end)

  it("super() as expression returns this", function()
    local out = run_js([[
    class A { constructor() { this.x = 1; } }
    class B extends A {
      constructor() {
        const result = super();
        console.log(result === this);
      }
    }
    new B();
  ]])
    assert.are.equal("true\n", out)
  end)

  it("super() with spread args in constructor", function()
    local code = H.transpile_ok("class B extends A { constructor() { super(...args); } }")
    assert(code:find("_ljs_call_this"), "expected _ljs_call_this for super call")
    assert(code:find("_ljs_spread_build"), "expected _ljs_spread_build for spread args")
  end)

  it("super() with spread args forwards correctly", function()
    local out = run_js([[
    class A { constructor(x, y) { this.sum = x + y; } }
    class B extends A { constructor() { super(...[3, 7]); } }
    let b = new B();
    console.log(b.sum);
  ]])
    assert.are.equal("10\n", out)
  end)

  it("super() with mixed literal and spread args", function()
    local out = run_js([[
    class A { constructor(x, y, z) { this.total = x + y + z; } }
    class B extends A { constructor(a) { super(1, ...a); } }
    let b = new B([2, 3]);
    console.log(b.total);
  ]])
    assert.are.equal("6\n", out)
  end)

  it("super() with spread and instanceof check", function()
    local out = run_js([[
    class A { constructor(x, y) { this.x = x; this.y = y; } }
    class B extends A { constructor(...args) { super(...args); } }
    let b = new B(10, 20);
    console.log(b.x, b.y, b instanceof A, b instanceof B);
  ]])
    assert.are.equal("10 20 true true\n", out)
  end)

  it("class with $ name has correct .name property", function()
    local out = run_js([[
    class $Foo {}
    console.log($Foo.name);
  ]])
    assert.are.equal("$Foo\n", out)
  end)

  it("class expression with $ name works at runtime", function()
    local out = run_js([[
    let C = class $Bar { constructor(x) { this.x = x; } };
    let c = new C(7);
    console.log(c.x);
  ]])
    assert.are.equal("7\n", out)
  end)

  it("class method with boolean key 'true' (#593)", function()
    local out = run_js([[
    class C { true() { return 42; } }
    let c = new C();
    console.log(c.true());
  ]])
    assert.are.equal("42\n", out)
  end)

  it("super[key] checks uninitialized this before key evaluation — GetValue (#929)", function()
    local out = run_js([[
      var keyEvaluated = false;
      class Base {
        constructor() { throw new Error("base ctor"); }
      }
      class Derived extends Base {
        constructor() { return super[(keyEvaluated = true, super())]; }
      }
      try { new Derived(); } catch(e) {
        var isRefError = e instanceof ReferenceError;
        console.log(isRefError, keyEvaluated);
      }
    ]])
    assert.are.equal("true false\n", out)
  end)

  it("super[key] checks uninitialized this before key evaluation — PutValue (#929)", function()
    local out = run_js([[
      var keyEvaluated = false;
      class Base {
        constructor() { throw new Error("base ctor"); }
      }
      class Derived extends Base {
        constructor() { super[(keyEvaluated = true, super())] = 0; }
      }
      try { new Derived(); } catch(e) {
        console.log(e instanceof ReferenceError, keyEvaluated);
      }
    ]])
    assert.are.equal("true false\n", out)
  end)

  it(
    "super[key] checks uninitialized this before key evaluation — compound assign (#929)",
    function()
      local out = run_js([[
      var keyEvaluated = false;
      class Base {
        constructor() { throw new Error("base ctor"); }
      }
      class Derived extends Base {
        constructor() { super[(keyEvaluated = true, super())] += 0; }
      }
      try { new Derived(); } catch(e) {
        console.log(e instanceof ReferenceError, keyEvaluated);
      }
    ]])
      assert.are.equal("true false\n", out)
    end
  )

  it("super[key] checks uninitialized this before key evaluation — increment (#929)", function()
    local out = run_js([[
      var keyEvaluated = false;
      class Base {
        constructor() { throw new Error("base ctor"); }
      }
      class Derived extends Base {
        constructor() { super[(keyEvaluated = true, super())]++; }
      }
      try { new Derived(); } catch(e) {
        console.log(e instanceof ReferenceError, keyEvaluated);
      }
    ]])
    assert.are.equal("true false\n", out)
  end)

  it("super[key] works after super() is called (#929)", function()
    local out = run_js([[
      class Base {
        constructor() {}
      }
      Base.prototype.x = 1;
      class Derived extends Base {
        constructor() {
          super();
          let key = "x";
          console.log(super[key]);
        }
      }
      new Derived();
    ]])
    assert.are.equal("1\n", out)
  end)
end)
