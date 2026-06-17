local H = require("test.helpers.transpile")
local run_js = H.run_js

-- Behavioral tests for super-property resolution.
--
-- Spec basis (verified via ecma-query):
--   * §9.1.1.3.4 HasSuperBinding: true iff [[ThisBindingStatus]] ~= ~lexical~
--     AND [[HomeObject]] is not undefined — independent of `extends`.
--   * §9.1.1.3.5 GetSuperBase: home.[[GetPrototypeOf]]() — evaluated LAZILY at
--     each access, so it reflects runtime prototype mutation and throws TypeError
--     when the prototype is null (ToObject(undefined)).
--   * §15.7.14 ClassDefinitionEvaluation: static method HomeObject = the class
--     constructor; instance method / constructor HomeObject = class.prototype.
--   * §13.3.7.1 / MakeSuperPropertyReference / PutValue: RHS evaluates BEFORE
--     ToObject runs (count must be incremented before the TypeError).
describe("super property resolution (GetSuperBase) — #916 #996 #997", function()
  it("super.x in instance method of class WITHOUT extends reads Object.prototype", function()
    -- HasSuperBinding is true for every method regardless of `extends`.
    local out = run_js([[
      class C { m() { return typeof super.toString; } }
      console.log((new C()).m());
    ]])
    assert.are.equal("function\n", out)
  end)

  it("super.x in static method WITHOUT extends reads Function.prototype (super.bind)", function()
    local out = run_js([[
      class D { static m() { return typeof super.bind; } }
      console.log(D.m());
    ]])
    assert.are.equal("function\n", out)
  end)

  it("super.x = v in static method, null proto -> TypeError, RHS evaluated first (#916)", function()
    local out = run_js([[
      var count = 0;
      var errName = null;
      class E { static m() { super.x = (count += 1); } }
      Object.setPrototypeOf(E, null);
      try { E.m(); } catch(e) { errName = e.name; }
      console.log(count);
      console.log(errName);
    ]])
    assert.are.equal("1\nTypeError\n", out)
  end)

  it("super[k] = v in static method, null proto -> TypeError, count === 1 (#916)", function()
    local out = run_js([[
      var count = 0;
      var errName = null;
      class E { static m() { super[0] = (count += 1); } }
      Object.setPrototypeOf(E, null);
      try { E.m(); } catch(e) { errName = e.name; }
      console.log(count);
      console.log(errName);
    ]])
    assert.are.equal("1\nTypeError\n", out)
  end)

  it("super.x in object method reads runtime prototype (#996)", function()
    local out = run_js([[
      var o = { method() { return typeof super.toString; } };
      console.log(o.method());
    ]])
    assert.are.equal("function\n", out)
  end)

  it("super.x after setPrototypeOf reflects the new prototype (#996)", function()
    local out = run_js([[
      var o = { method() { return super.fromA; } };
      Object.setPrototypeOf(o, { fromA: 42 });
      console.log(o.method());
    ]])
    assert.are.equal("42\n", out)
  end)

  it("super.x with null proto throws TypeError (#997)", function()
    local out = run_js([[
      var caught = null;
      var obj = { method() { try { super.x; } catch(e) { caught = e.name; } } };
      Object.setPrototypeOf(obj, null);
      obj.method();
      console.log(caught);
    ]])
    assert.are.equal("TypeError\n", out)
  end)

  it("super.method() in object literal resolves lazily after proto set", function()
    local out = run_js([[
      var o = { m() { return super.fromA(); } };
      Object.setPrototypeOf(o, { fromA() { return "ok"; } });
      console.log(o.m());
    ]])
    assert.are.equal("ok\n", out)
  end)

  it("super.x in static method WITH extends resolves to parent ctor props", function()
    -- GetSuperBase on a static method's HomeObject (the class itself) must be
    -- Object.getPrototypeOf(Class), i.e. the parent constructor — NOT
    -- <Parent>.prototype (the previous latent bug). The proto chain is wired
    -- explicitly here because class lowering does not yet set the static
    -- (constructor) chain B -> A — see #1159.
    local out = run_js([[
      class A {}
      A.staticProp = "onA";
      class B extends A { static m() { return super.staticProp; } }
      Object.setPrototypeOf(B, A);
      console.log(B.m());
    ]])
    assert.are.equal("onA\n", out)
  end)
end)

describe("direct eval super binding inside method (#916)", function()
  it("direct eval super.x inside object method resolves at runtime", function()
    local out = run_js([[
      var superProp = "init";
      var o = { test262: null, method() { superProp = eval('super.test262;'); } };
      o.method();
      console.log(superProp);
      Object.setPrototypeOf(o, { test262: 262 });
      o.method();
      console.log(superProp);
    ]])
    assert.are.equal("undefined\n262\n", out)
  end)

  it("direct eval super.method() inside derived class method resolves", function()
    local out = run_js([[
      var got = null;
      class A { speak() { return "hi"; } }
      class B extends A { m() { got = eval('super.speak();'); } }
      (new B()).m();
      console.log(got);
    ]])
    assert.are.equal("hi\n", out)
  end)

  it("direct eval super.x inside class method resolves the HomeObject proto", function()
    local out = run_js([[
      var got = null;
      class C { m() { got = eval('super.toString;') && typeof eval('super.toString;'); } }
      (new C()).m();
      console.log(got);
    ]])
    assert.are.equal("function\n", out)
  end)
end)

describe("super in nested arrow functions", function()
  it("arrow inherits super from enclosing class method", function()
    -- Arrows have no HomeObject of their own; super resolves via the nearest
    -- enclosing non-arrow function (§9.1.1.3).
    local out = run_js([[
      class A { val() { return "v"; } }
      class B extends A { m() { return (() => super.val())(); } }
      console.log((new B()).m());
    ]])
    assert.are.equal("v\n", out)
  end)

  it("arrow inherits super from enclosing object method", function()
    local out = run_js([[
      var o = { m() { return (() => super.toString())(); } };
      console.log(typeof o.m());
    ]])
    assert.are.equal("string\n", out)
  end)
end)
