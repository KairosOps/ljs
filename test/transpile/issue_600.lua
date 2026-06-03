local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local run_js = H.run_js

test("for-in arguments should not enumerate length (#600)", function()
  local out = run_js([[
    function f() {
      for (var x in arguments) {
        if (x === "length") {
          console.log("FAIL");
          return;
        }
      }
      console.log("OK");
    }
    f(1, 2, 3);
  ]])
  assert_eq(out, "OK\n")
end)

test("for-in arguments should not enumerate callee (#600)", function()
  local out = run_js([[
    function f() {
      for (var x in arguments) {
        if (x === "callee") {
          console.log("FAIL");
          return;
        }
      }
      console.log("OK");
    }
    f(1, 2, 3);
  ]])
  assert_eq(out, "OK\n")
end)

test("Object.keys(arguments) should not include length or callee (#600)", function()
  local out = run_js([[
    function f() {
      console.log(Object.keys(arguments).join(","));
    }
    f(10, 20, 30);
  ]])
  assert_eq(out, "0,1,2\n")
end)

test("arguments.length should still be readable (#600)", function()
  local out = run_js([[
    function f() {
      console.log(arguments.length);
    }
    f(1, 2, 3);
  ]])
  assert_eq(out, "3\n")
end)

test("arguments.callee should still be readable (#600)", function()
  local out = run_js([[
    function f() {
      console.log(arguments.callee === f);
    }
    f(1, 2);
  ]])
  assert_eq(out, "true\n")
end)
