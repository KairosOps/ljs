local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = R.test, R.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

test("mapped arguments: setting param updates arguments", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        var r1 = arguments[0];
        a = 42;
        return r1 === 1 && arguments[0] === 42;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: setting arguments updates param", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        arguments[0] = 99;
        return a === 99;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: defineProperty nonconfigurable nonwritable removes mapping", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        Object.defineProperty(arguments, "0", {configurable: false, writable: false});
        var r1 = a;
        a = 2;
        return r1 === 1 && arguments[0] === 1;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: defineProperty with value updates param", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        Object.defineProperty(arguments, "0", {value: 10, writable: true, configurable: true});
        return a === 10;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: defineProperty accessor removes mapping", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        var getterCalled = false;
        Object.defineProperty(arguments, "0", {
          get: function() { getterCalled = true; return 77; },
          configurable: true
        });
        var val = arguments[0];
        a = 2;
        return getterCalled && val === 77 && arguments[0] === 77;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: delete removes mapping", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        delete arguments[0];
        a = 2;
        return arguments[0] === undefined;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: multiple params", function()
  assert_eq(
    exec_js([[
      return (function(a, b) {
        arguments[0] = 10;
        arguments[1] = 20;
        return a === 10 && b === 20;
      })(1, 2)
    ]]),
    true
  )
end)

test("mapped arguments: fewer args than params — unmapped params not linked", function()
  assert_eq(
    exec_js([[
      return (function(a, b) {
        b = 99;
        return arguments[1] === undefined;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: defineProperty nonconfigurable keeps value", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        Object.defineProperty(arguments, "0", {configurable: false});
        a = 2;
        return arguments[0] === 2;
      })(1)
    ]]),
    true
  )
end)

test("arguments.callee equals the function (declaration)", function()
  assert_eq(
    exec_js([[
      function f() { return arguments.callee === f; }
      return f();
    ]]),
    true
  )
end)

test("arguments.callee equals the function (var expr)", function()
  assert_eq(
    exec_js([[
      var f = function() { return arguments.callee === f; };
      return f();
    ]]),
    true
  )
end)

test("arguments.hasOwnProperty('callee') for anonymous IIFE", function()
  assert_eq(
    exec_js([[
      return (function() { return arguments.hasOwnProperty("callee"); })()
    ]]),
    true
  )
end)

test("arguments.callee is writable", function()
  assert_eq(
    exec_js([[
      return (function() { arguments.callee = 42; return arguments.callee; })()
    ]]),
    42
  )
end)

test("arguments.callee for shorthand method", function()
  assert_eq(
    exec_js([[ var o = { m() { return typeof arguments.callee; } }; return o.m(); ]]),
    "function"
  )
end)

test("arguments.callee === shorthand method itself", function()
  assert_eq(
    exec_js([[ var fn; var o = { m() { fn = arguments.callee; } }; o.m(); return fn === o.m; ]]),
    true
  )
end)

test("mapped arguments: non-mapped property unaffected", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        arguments[1] = 10;
        return arguments[1] === 10;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: getOwnPropertyDescriptor returns data descriptor", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        var d = Object.getOwnPropertyDescriptor(arguments, "0");
        return d.value === 1 && d.writable === true && d.enumerable === true && d.configurable === true && d.get === undefined && d.set === undefined;
      })(1)
    ]]),
    true
  )
end)

test("mapped arguments: successive defineProperty generic then data preserves mapping", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        Object.defineProperty(arguments, "0", {enumerable: false});
        Object.defineProperty(arguments, "0", {value: 10, writable: true, configurable: true});
        return a;
      })(1)
    ]]),
    10
  )
end)

test("mapped arguments: generic descriptor preserves mapping", function()
  assert_eq(
    exec_js([[
      return (function(a) {
        Object.defineProperty(arguments, "0", {enumerable: false});
        a = 42;
        return arguments[0] === 42;
      })(1)
    ]]),
    true
  )
end)
