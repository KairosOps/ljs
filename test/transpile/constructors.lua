local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local expr_code, run_js, emit_ok = H.expr_code, H.run_js, H.emit_ok

-- ============================================================================
-- Unit tests — helpers emitted
-- ============================================================================

it("_ljs_ctor helper emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("local function _ljs_ctor", nil, true), "expected _ljs_ctor helper")
end)

it("_ljs_new helper emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("local function _ljs_new", nil, true), "expected _ljs_new helper")
end)

it("_ljs_instanceof helper emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("local function _ljs_instanceof", nil, true), "expected _ljs_instanceof helper")
end)

-- ============================================================================
-- Unit tests — new expression
-- ============================================================================

it("new Foo() emits _ljs_new", function()
  local code = expr_code("new Foo()")
  assert.are.equal("_ljs_new(Foo)", code)
end)

it("new Foo(a, b) emits _ljs_new with args", function()
  local code = expr_code("new Foo(a, b)")
  assert.are.equal("_ljs_new(Foo, a, b)", code)
end)

it("new Foo.bar() emits _ljs_new with member callee", function()
  local code = expr_code("new Foo.bar()")
  assert.are.equal("_ljs_new(_ljs_to_object(Foo).bar)", code)
end)

-- ============================================================================
-- Unit tests — instanceof
-- ============================================================================

it("x instanceof Foo emits _ljs_instanceof", function()
  local code = expr_code("x instanceof Foo")
  assert.are.equal("_ljs_instanceof(x, Foo)", code)
end)

-- ============================================================================
-- Unit tests — FunctionDeclaration wrapping
-- ============================================================================

it("function declaration wrapped in _ljs_ctor", function()
  local code = H.transpile_ok("function foo(a) { return a; }")
  assert(
    code:find("local foo\nfoo = _ljs_ctor(function", nil, true),
    "expected two-step _ljs_ctor wrapping"
  )
end)

it("function expression wrapped in _ljs_ctor", function()
  local code = H.transpile_ok("let f = function(x) { return x; };")
  assert(code:find("_ljs_ctor(function", nil, true), "expected _ljs_ctor wrapping")
end)

it("method shorthand wrapped in _ljs_fn not _ljs_ctor", function()
  local code = H.transpile_ok("let o = { m() { return 1; } };")
  assert(
    code:find("m = _ljs_fn(function(_ljs_this)", nil, true),
    "expected _ljs_fn wrapping for method"
  )
  local ecode = emit_ok("let o = { m() { return 1; } };")
  assert(not ecode:find("m = _ljs_ctor("), "should NOT be _ljs_ctor wrapped")
end)

it("arrow function wrapped in _ljs_arrow_fn not _ljs_ctor", function()
  local code = H.transpile_ok("let f = (x) => x + 1;")
  assert(
    code:find("local f\nf = _ljs_arrow_fn(", nil, true),
    "expected arrow wrapped in _ljs_arrow_fn"
  )
end)

-- ============================================================================
-- Unit tests — typeof for constructors
-- ============================================================================

it("typeof on constructor in expression", function()
  local code = expr_code('typeof Foo === "function"')
  assert(code:find("_ljs_typeof", nil, true), "expected _ljs_typeof call")
end)

-- ============================================================================
-- Integration tests — constructors
-- ============================================================================

it("basic constructor — this assignment", function()
  local out = run_js([[
    function Foo(x) { this.x = x; }
    let f = new Foo(42);
    console.log(f.x);
  ]])
  assert.are.equal("42\n", out)
end)

it("constructor prototype method", function()
  local out = run_js([[
    function Animal(name) { this.name = name; }
    Animal.prototype.getName = function() { return this.name; };
    let d = new Animal("Rex");
    console.log(d.getName());
  ]])
  assert.are.equal("Rex\n", out)
end)

it("Foo.prototype.constructor === Foo", function()
  local out = run_js([[
    function Foo() {}
    console.log(Foo.prototype.constructor === Foo);
  ]])
  assert.are.equal("true\n", out)
end)

it("own property shadows prototype", function()
  local out = run_js([[
    function Foo() { this.x = 1; }
    Foo.prototype.x = 10;
    let f = new Foo();
    console.log(f.x);
  ]])
  assert.are.equal("1\n", out)
end)

it("delete own property reveals prototype", function()
  local out = run_js([[
    function Foo() { this.x = 1; }
    Foo.prototype.x = 10;
    let f = new Foo();
    delete f.x;
    console.log(f.x);
  ]])
  assert.are.equal("10\n", out)
end)

it("constructor returns object — overrides instance", function()
  local out = run_js([[
    function Foo() { return { x: 99 }; }
    let f = new Foo();
    console.log(f.x);
  ]])
  assert.are.equal("99\n", out)
end)

it("constructor returns primitive — instance returned", function()
  local out = run_js([[
    function Foo() { return 42; }
    let f = new Foo();
    console.log(typeof f);
  ]])
  assert.are.equal("object\n", out)
end)

it("new without parens", function()
  local out = run_js([[
    function Foo() { this.x = 1; }
    let f = new Foo;
    console.log(f.x);
  ]])
  assert.are.equal("1\n", out)
end)

-- ============================================================================
-- Integration tests — instanceof
-- ============================================================================

it("instanceof true", function()
  local out = run_js([[
    function Foo() {}
    let f = new Foo();
    console.log(f instanceof Foo);
  ]])
  assert.are.equal("true\n", out)
end)

it("instanceof false — different constructor", function()
  local out = run_js([[
    function Foo() {}
    function Bar() {}
    let f = new Foo();
    console.log(f instanceof Bar);
  ]])
  assert.are.equal("false\n", out)
end)

it("instanceof with prototype chain", function()
  local out = run_js([[
    function Animal() {}
    function Dog() {}
    Dog.prototype = Object.create(Animal.prototype);
    Dog.prototype.constructor = Dog;
    let d = new Dog();
    console.log(d instanceof Dog);
    console.log(d instanceof Animal);
  ]])
  assert.are.equal("true\ntrue\n", out)
end)

it("null instanceof Foo — false", function()
  local out = run_js([[
    function Foo() {}
    console.log(null instanceof Foo);
  ]])
  assert.are.equal("false\n", out)
end)

it("42 instanceof Foo — false", function()
  local out = run_js([[
    function Foo() {}
    console.log(42 instanceof Foo);
  ]])
  assert.are.equal("false\n", out)
end)

it("instanceof throws TypeError when RHS is non-callable object", function()
  local out = run_js([[
    let obj = {};
    let rhs = {};
    try { obj instanceof rhs; } catch(e) { console.log(e.message); }
  ]])
  assert(out:find("not callable", nil, true), "expected 'not callable' error, got: " .. out)
end)

it("instanceof throws TypeError when RHS is number", function()
  local out = run_js([[
    let obj = {};
    try { obj instanceof 42; } catch(e) { console.log(e.message); }
  ]])
  assert(out:find("not an object", nil, true), "expected 'not an object' error, got: " .. out)
end)

it("instanceof throws TypeError when RHS is string", function()
  local out = run_js([[
    let obj = {};
    try { obj instanceof "str"; } catch(e) { console.log(e.message); }
  ]])
  assert(out:find("not an object", nil, true), "expected 'not an object' error, got: " .. out)
end)

it("instanceof throws TypeError when RHS is null", function()
  local out = run_js([[
    let obj = {};
    try { obj instanceof null; } catch(e) { console.log(e.message); }
  ]])
  assert(out:find("not an object", nil, true), "expected 'not an object' error, got: " .. out)
end)

it("instanceof throws TypeError when RHS is undefined", function()
  local out = run_js([[
    let obj = {};
    try { obj instanceof undefined; } catch(e) { console.log(e.message); }
  ]])
  assert(out:find("not an object", nil, true), "expected 'not an object' error, got: " .. out)
end)

it("instanceof false with primitive LHS and valid RHS (#603)", function()
  local out = run_js([[
    console.log(1 instanceof Number);
  ]])
  assert.are.equal("false\n", out)
end)

-- ============================================================================
-- Integration tests — typeof
-- ============================================================================

it("typeof constructor is function", function()
  local out = run_js([[
    function Foo() {}
    console.log(typeof Foo);
  ]])
  assert.are.equal("function\n", out)
end)

it("typeof Object is function", function()
  local out = run_js([[console.log(typeof Object);]])
  assert.are.equal("function\n", out)
end)

it("typeof instance is object", function()
  local out = run_js([[
    function Foo() {}
    let f = new Foo();
    console.log(typeof f);
  ]])
  assert.are.equal("object\n", out)
end)

it("typeof plain object is object", function()
  local out = run_js([[console.log(typeof {a: 1});]])
  assert.are.equal("object\n", out)
end)

-- ============================================================================
-- Integration tests — runtime Object constructor
-- ============================================================================

it("new Object() creates empty object", function()
  local out = run_js([[
    let o = new Object();
    console.log(typeof o);
  ]])
  assert.are.equal("object\n", out)
end)

it("Object.create still works after ctor wrapping", function()
  local out = run_js([[
    let proto = { x: 1 };
    let o = Object.create(proto);
    console.log(o.x);
  ]])
  assert.are.equal("1\n", out)
end)

-- ============================================================================
-- Integration tests — 'in' operator with prototypes
-- ============================================================================

it("'in' operator walks prototype chain from constructor", function()
  local out = run_js([[
    function Foo() {}
    Foo.prototype.method = function() {};
    let f = new Foo();
    console.log("method" in f);
  ]])
  assert.are.equal("true\n", out)
end)

it("new-expression dot access with boolean key (#593)", function()
  local out = run_js([[
    function Foo() {}
    Foo.true = function() { this.x = 42; };
    let o = new Foo.true();
    console.log(o.x);
  ]])
  assert.are.equal("42\n", out)
end)
