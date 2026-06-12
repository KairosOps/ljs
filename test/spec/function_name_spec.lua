local H = require("test.helpers.transpile")
local run_js = H.run_js

describe("Function Name tests", function()
  it("function declaration has .name", function()
    local out = run_js([[
    function foo() {}
    console.log(foo.name);
  ]])
    assert.are.equal("foo\n", out)
  end)

  it("named function expression has .name", function()
    local out = run_js([[
    var fn = function bar() {};
    console.log(fn.name);
  ]])
    assert.are.equal("bar\n", out)
  end)

  it("anonymous function expression gets inferred name from var", function()
    local out = run_js([[
    var baz = function() {};
    console.log(baz.name);
  ]])
    assert.are.equal("baz\n", out)
  end)

  it("arrow function gets inferred name from var", function()
    local out = run_js([[
    var arrow = () => {};
    console.log(arrow.name);
  ]])
    assert.are.equal("arrow\n", out)
  end)

  it("anonymous function expression without assignment has empty name", function()
    local out = run_js([[
    console.log((function() {}).name === "");
  ]])
    assert.are.equal("true\n", out)
  end)

  it("anonymous arrow without assignment has empty name", function()
    local out = run_js([[
    console.log((() => {}).name === "");
  ]])
    assert.are.equal("true\n", out)
  end)

  it("function.name is non-writable: assignment silently fails", function()
    local out = run_js([[
    function foo() {}
    foo.name = "bar"
    console.log(foo.name);
  ]])
    assert.are.equal("foo\n", out)
  end)

  it("named function expression .name is non-writable", function()
    local out = run_js([[
    var fn = function bar() {};
    fn.name = "baz";
    console.log(fn.name);
  ]])
    assert.are.equal("bar\n", out)
  end)

  it("arrow function .name is non-writable", function()
    local out = run_js([[
    var arrow = () => {};
    arrow.name = "other";
    console.log(arrow.name);
  ]])
    assert.are.equal("arrow\n", out)
  end)

  it("Function.prototype.name is non-writable", function()
    local out = run_js([[
    var orig = Function.prototype.name;
    Function.prototype.name = "hacked";
    console.log(Function.prototype.name === orig);
  ]])
    assert.are.equal("true\n", out)
  end)

  -- Regression tests: function-based __index must not break instanceof/prototype chain

  it("function Foo() {}; Foo instanceof Function", function()
    local out = run_js([[
    function Foo() {}
    console.log(Foo instanceof Function);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("Object.getPrototypeOf(Function.prototype) === Object.prototype", function()
    local out = run_js([[
    console.log(Object.getPrototypeOf(Function.prototype) === Object.prototype);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("Object.getPrototypeOf(fn) on user functions", function()
    local out = run_js([[
    function foo() {}
    console.log(Object.getPrototypeOf(foo) === Function.prototype);
    var arrow = () => {};
    console.log(Object.getPrototypeOf(arrow) === Function.prototype);
  ]])
    assert.are.equal("true\ntrue\n", out)
  end)

  it("fn.__proto__ access", function()
    local out = run_js([[
    function foo() {}
    console.log(foo.__proto__ === Function.prototype);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("custom properties still work on functions", function()
    local out = run_js([[
    function fn() {}
    fn.x = 1;
    console.log(fn.x);
  ]])
    assert.are.equal("1\n", out)
  end)

  it('"name" in fn (in operator on function properties)', function()
    local out = run_js([[
    function foo() {}
    console.log("name" in foo);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("named function expression self-reference returns the function", function()
    local out = run_js([[
    console.log(typeof (function myFunc() { return myFunc; })());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("named function expression self-reference equals the function object", function()
    local out = run_js([[
    var fn = function bar() { return bar; };
    console.log(fn() === fn);
  ]])
    assert.are.equal("true\n", out)
  end)

  it("named function expression name does not leak to outer scope", function()
    local out = run_js([[
    var f = "outer";
    var g = (function f() { return f; })();
    console.log(f);
    console.log(typeof g);
  ]])
    assert.are.equal("outer\nfunction\n", out)
  end)

  it("named function expression self-reference with arguments", function()
    local out = run_js([[
    console.log((function f() { return arguments.callee === f; })());
  ]])
    assert.are.equal("true\n", out)
  end)

  it("param shadows function name binding", function()
    local out = run_js([[
    console.log((function f(f) { return typeof f; })(42));
  ]])
    assert.are.equal("number\n", out)
  end)

  it("named function expression recursion via name", function()
    local out = run_js([[
    console.log((function f(n) { return n > 0 ? f(n-1) + 1 : 0; })(5));
  ]])
    assert.are.equal("5\n", out)
  end)

  it("nested named function expressions", function()
    local out = run_js([[
    var result = (function outer(a) {
      return (function inner(b) {
        return a + b + (inner === inner ? 1 : 0);
      })(2);
    })(3);
    console.log(result);
  ]])
    assert.are.equal("6\n", out)
  end)

  it("named fn expr: assignment to name silently fails (sloppy)", function()
    local out = run_js([[
    console.log((function f() { f = 123; return typeof f; })());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("named fn expr: assignment returns RHS even though binding unchanged", function()
    local out = run_js([[
    console.log((function f() { return f = 123; })());
  ]])
    assert.are.equal("123\n", out)
  end)

  it("named fn expr: multiple assignments all fail", function()
    local out = run_js([[
    console.log((function f() { f = 1; f = 2; return typeof f; })());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("named fn expr: compound assignment silently fails", function()
    local out = run_js([[
    console.log((function f() { f += 1; return typeof f; })());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("named fn expr: postfix update silently fails", function()
    local out = run_js([[
    console.log((function f() { f++; return typeof f; })());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("named fn expr: prefix update silently fails", function()
    local out = run_js([[
    console.log((function f() { ++f; return typeof f; })());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("arrow in logical OR assignment gets inferred name", function()
    local out = run_js([[
    var value = 0;
    value ||= () => {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  it("function expression in logical OR assignment gets inferred name", function()
    local out = run_js([[
    var value = 0;
    value ||= function() {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  it("arrow in logical AND assignment gets inferred name", function()
    local out = run_js([[
    var value = 1;
    value &&= () => {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  it("function expression in logical AND assignment gets inferred name", function()
    local out = run_js([[
    var value = 1;
    value &&= function() {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  it("arrow in nullish assignment gets inferred name", function()
    local out = run_js([[
    var value = null;
    value ??= () => {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  it("function expression in nullish assignment gets inferred name", function()
    local out = run_js([[
    var value = null;
    value ??= function() {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  it("simple assignment function gets inferred name", function()
    local out = run_js([[
    var fn;
    fn = function() {};
    console.log(fn.name);
  ]])
    assert.are.equal("fn\n", out)
  end)

  it("simple assignment arrow gets inferred name", function()
    local out = run_js([[
    var arrow;
    arrow = () => {};
    console.log(arrow.name);
  ]])
    assert.are.equal("arrow\n", out)
  end)

  it("simple assignment class gets inferred name", function()
    local out = run_js([[
    var cls;
    cls = class {};
    console.log(cls.name);
  ]])
    assert.are.equal("cls\n", out)
  end)

  it("object property function gets inferred name", function()
    local out = run_js([[
    var o = { id: function() {} };
    console.log(o.id.name);
  ]])
    assert.are.equal("id\n", out)
  end)

  it("object property arrow gets inferred name", function()
    local out = run_js([[
    var o = { id: () => {} };
    console.log(o.id.name);
  ]])
    assert.are.equal("id\n", out)
  end)

  it("object property class gets inferred name", function()
    local out = run_js([[
    var o = { C: class {} };
    console.log(o.C.name);
  ]])
    assert.are.equal("C\n", out)
  end)

  it("string literal key with function value gets inferred name", function()
    local out = run_js([[
    var o = { "my-method": function() {} };
    console.log(o["my-method"].name);
  ]])
    assert.are.equal("my-method\n", out)
  end)

  it("class expression in variable gets inferred name", function()
    local out = run_js([[
    var cls = class {};
    console.log(cls.name);
  ]])
    assert.are.equal("cls\n", out)
  end)

  it("named function NOT overridden in logical assignment", function()
    local out = run_js([[
    var value = 0;
    value ||= function foo() {};
    console.log(value.name);
  ]])
    assert.are.equal("foo\n", out)
  end)

  it("member expr LHS does not trigger NamedEvaluation", function()
    local out = run_js([[
    var obj = {};
    obj.prop ||= () => {};
    console.log(obj.prop.name === "");
  ]])
    assert.are.equal("true\n", out)
  end)

  it("class in logical OR assignment gets inferred name", function()
    local out = run_js([[
    var value = 0;
    value ||= class {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  it("class in logical AND assignment gets inferred name", function()
    local out = run_js([[
    var value = 1;
    value &&= class {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  it("class in nullish assignment gets inferred name", function()
    local out = run_js([[
    var value = null;
    value ??= class {};
    console.log(value.name);
  ]])
    assert.are.equal("value\n", out)
  end)

  -- #899: function name inference for destructuring parameter defaults

  it("arrow param: object destructuring default with anonymous function (#899)", function()
    local out = run_js([[
    var f = ({ fn = function() {} }) => fn;
    console.log(f({}).name);
  ]])
    assert.are.equal("fn\n", out)
  end)

  it("arrow param: array destructuring default with anonymous function (#899)", function()
    local out = run_js([[
    var f = ([fn = function() {}]) => fn;
    console.log(f([]).name);
  ]])
    assert.are.equal("fn\n", out)
  end)

  it("arrow param: object destructuring default with arrow (#899)", function()
    local out = run_js([[
    var f = ({ arrow = () => {} }) => arrow;
    console.log(f({}).name);
  ]])
    assert.are.equal("arrow\n", out)
  end)

  it("arrow param: object destructuring default with class (#899)", function()
    local out = run_js([[
    var f = ({ cls = class {} }) => cls;
    console.log(f({}).name);
  ]])
    assert.are.equal("cls\n", out)
  end)

  it("simple param default gets inferred name (#899)", function()
    local out = run_js([[
    var f = (x = function() {}) => x;
    console.log(f().name);
  ]])
    assert.are.equal("x\n", out)
  end)

  it("simple param default with arrow gets inferred name (#899)", function()
    local out = run_js([[
    var f = (arrow = () => {}) => arrow;
    console.log(f().name);
  ]])
    assert.are.equal("arrow\n", out)
  end)

  it("simple param default with class gets inferred name (#899)", function()
    local out = run_js([[
    var f = (cls = class {}) => cls;
    console.log(f().name);
  ]])
    assert.are.equal("cls\n", out)
  end)

  it("var declaration: object destructuring default gets inferred name (#899)", function()
    local out = run_js([[
    var { fn = function() {} } = {};
    console.log(fn.name);
  ]])
    assert.are.equal("fn\n", out)
  end)

  it("let declaration: array destructuring default gets inferred name (#899)", function()
    local out = run_js([[
    let [arrow = () => {}] = [];
    console.log(arrow.name);
  ]])
    assert.are.equal("arrow\n", out)
  end)

  it("const declaration: object destructuring default with class (#899)", function()
    local out = run_js([[
    const { cls = class {} } = {};
    console.log(cls.name);
  ]])
    assert.are.equal("cls\n", out)
  end)

  pending("assignment destructuring: object default gets inferred name (#899) — parser limitation, see #977", function()
    local out = run_js([[
    var fn;
    ({fn = function() {}} = {});
    console.log(fn.name);
  ]])
    assert.are.equal("fn\n", out)
  end)

  it("assignment destructuring: array default with arrow (#899)", function()
    local out = run_js([[
    var arrow;
    [arrow = () => {}] = [];
    console.log(arrow.name);
  ]])
    assert.are.equal("arrow\n", out)
  end)

  it("named function in destructuring default is NOT renamed (#899)", function()
    local out = run_js([[
    let { x = function myFn() {} } = {};
    console.log(x.name);
  ]])
    assert.are.equal("myFn\n", out)
  end)

  it("comma expression in destructuring default has empty name (#899)", function()
    local out = run_js([[
    let { x = (0, function() {}) } = {};
    console.log(x.name === "");
  ]])
    assert.are.equal("true\n", out)
  end)
end)
