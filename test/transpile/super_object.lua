local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local expr_code, run_js, emit_ok = H.expr_code, H.run_js, H.emit_ok

test("super.prop in object literal method emits Object.prototype", function()
  local code = H.transpile_ok([[var obj = { method() { return super.toString; } }]])
  assert(
    code:find("Object%.prototype"),
    "expected Object.prototype reference for super in object literal"
  )
end)

test("super.prop in object method returns Object.prototype property", function()
  local out = run_js([[
    var obj = { method() { return super.toString; } };
    console.log(typeof obj.method());
  ]])
  assert_eq(out, "function\n")
end)

test("super.method() call in object literal method", function()
  local out = run_js([[
    var obj = { toString() { return "custom"; }, method() { return super.toString(); } };
    console.log(obj.method());
  ]])
  assert_eq(out, "[object Object]\n")
end)

test("super[expr] computed access in object literal method", function()
  local code = H.transpile_ok([[var obj = { method() { return super["toString"]; } }]])
  assert(
    code:find("Object%.prototype"),
    "expected Object.prototype reference for computed super in object literal"
  )
end)

test("nested object methods with super", function()
  local out = run_js([[
    var obj = {
      a() { return super.toString(); },
      b() { return super.hasOwnProperty("a"); }
    };
    console.log(typeof obj.a());
    console.log(obj.b());
  ]])
  assert_eq(out, "string\ntrue\n")
end)
