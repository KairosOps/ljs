local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local expr_code, run_js, emit_expr_code = H.expr_code, H.run_js, H.emit_expr_code

-- ============================================================================
-- Unit tests
-- ============================================================================

it("Object.create emits _ljs_call_member", function()
  local code = expr_code("Object.create(null)")
  assert(code:find("_ljs_call_member"))
end)

it("console.log emits _ljs_console_log, not _ljs_log", function()
  local code = expr_code('console.log("x")')
  assert(code:find("_ljs_console_log"))
  local ecode = emit_expr_code('console.log("x")')
  assert(not ecode:find("_ljs_log"), "should not emit _ljs_log")
end)

it("Object and console helpers always emitted", function()
  local code = H.transpile_ok("let x = 1;")
  assert(code:find("local Object = _ljs_ctor"), "expected Object init")
  assert(code:find("local console = _ljs_object"), "expected console init")
end)

-- ============================================================================
-- Integration tests: basic prototype
-- ============================================================================

it("inherited data property", function()
  local out = run_js([[
    let proto = { x: 1 };
    let o = Object.create(proto);
    console.log(o.x);
  ]])
  assert.are.equal("1\n", out)
end)

it("inherited method with correct this", function()
  local out = run_js([[
    let proto = { getX() { return this.x; } };
    let o = Object.create(proto);
    o.x = 2;
    console.log(o.getX());
  ]])
  assert.are.equal("2\n", out)
end)

it("own property shadows prototype", function()
  local out = run_js([[
    let proto = { x: 1 };
    let o = Object.create(proto);
    o.x = 2;
    console.log(o.x);
    console.log(proto.x);
  ]])
  assert.are.equal("2\n1\n", out)
end)

it("Object.create(null) creates null-prototype object", function()
  local out = run_js([[
    let o = Object.create(null);
    o.x = 5;
    console.log(o.x);
  ]])
  assert.are.equal("5\n", out)
end)

it("delete own shadow reveals prototype", function()
  local out = run_js([[
    let proto = { x: 1 };
    let o = Object.create(proto);
    o.x = 2;
    delete o.x;
    console.log(o.x);
  ]])
  assert.are.equal("1\n", out)
end)

it("'in' walks prototype chain", function()
  local out = run_js([[
    let proto = { x: 1 };
    let o = Object.create(proto);
    console.log("x" in o);
  ]])
  assert.are.equal("true\n", out)
end)

it("multi-level prototype chain", function()
  local out = run_js([[
    let a = { x: 1 };
    let b = Object.create(a);
    let c = Object.create(b);
    console.log(c.x);
  ]])
  assert.are.equal("1\n", out)
end)

it("dynamic method addition to proto visible to children", function()
  local out = run_js([[
    let proto = { x: 1 };
    let o = Object.create(proto);
    proto.getX = function() { return this.x; };
    console.log(o.getX());
  ]])
  assert.are.equal("1\n", out)
end)

it("console.log works as runtime object", function()
  local out = run_js('console.log("works");')
  assert.are.equal("works\n", out)
end)

it("console.log extraction works", function()
  local out = run_js([[
    let log = console.log;
    log("extracted");
  ]])
  assert.are.equal("extracted\n", out)
end)

it("console.log with multiple args", function()
  local out = run_js('console.log("a", "b");')
  assert(out:find("a") and out:find("b"))
end)
