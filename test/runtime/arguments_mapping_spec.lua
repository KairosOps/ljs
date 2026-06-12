local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

it("mapped arguments: setting param updates arguments", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      var r1 = arguments[0];
      a = 42;
      return r1 === 1 && arguments[0] === 42;
    })(1)
  ]])
  )
end)

it("mapped arguments: setting arguments updates param", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      arguments[0] = 99;
      return a === 99;
    })(1)
  ]])
  )
end)

it("mapped arguments: defineProperty nonconfigurable nonwritable removes mapping", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false, writable: false});
      var r1 = a;
      a = 2;
      return r1 === 1 && arguments[0] === 1;
    })(1)
  ]])
  )
end)

it("mapped arguments: defineProperty with value updates param", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {value: 10, writable: true, configurable: true});
      return a === 10;
    })(1)
  ]])
  )
end)

it("mapped arguments: defineProperty accessor removes mapping", function()
  assert.are.equal(
    true,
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
  ]])
  )
end)

it("mapped arguments: delete removes mapping", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      delete arguments[0];
      a = 2;
      return arguments[0] === undefined;
    })(1)
  ]])
  )
end)

it("mapped arguments: multiple params", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a, b) {
      arguments[0] = 10;
      arguments[1] = 20;
      return a === 10 && b === 20;
    })(1, 2)
  ]])
  )
end)

it("mapped arguments: fewer args than params — unmapped params not linked", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a, b) {
      b = 99;
      return arguments[1] === undefined;
    })(1)
  ]])
  )
end)

it("mapped arguments: defineProperty nonconfigurable keeps value", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false});
      a = 2;
      return arguments[0] === 2;
    })(1)
  ]])
  )
end)

it("arguments.callee equals the function (declaration)", function()
  assert.are.equal(
    true,
    exec_js([[
    function f() { return arguments.callee === f; }
    return f();
  ]])
  )
end)

it("arguments.callee equals the function (var expr)", function()
  assert.are.equal(
    true,
    exec_js([[
    var f = function() { return arguments.callee === f; };
    return f();
  ]])
  )
end)

it("arguments.hasOwnProperty('callee') for anonymous IIFE", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function() { return arguments.hasOwnProperty("callee"); })()
  ]])
  )
end)

it("arguments.callee is writable", function()
  assert.are.equal(
    42,
    exec_js([[
    return (function() { arguments.callee = 42; return arguments.callee; })()
  ]])
  )
end)

it("arguments.callee for shorthand method", function()
  assert.are.equal(
    "function",
    exec_js([[ var o = { m() { return typeof arguments.callee; } }; return o.m(); ]])
  )
end)

it("arguments.callee === shorthand method itself", function()
  assert.are.equal(
    true,
    exec_js([[ var fn; var o = { m() { fn = arguments.callee; } }; o.m(); return fn === o.m; ]])
  )
end)

it("mapped arguments: non-mapped property unaffected", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      arguments[1] = 10;
      return arguments[1] === 10;
    })(1)
  ]])
  )
end)

it("mapped arguments: getOwnPropertyDescriptor returns data descriptor", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      var d = Object.getOwnPropertyDescriptor(arguments, "0");
      return d.value === 1 && d.writable === true && d.enumerable === true && d.configurable === true && d.get === undefined && d.set === undefined;
    })(1)
  ]])
  )
end)

it("mapped arguments: successive defineProperty generic then data preserves mapping", function()
  assert.are.equal(
    10,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {enumerable: false});
      Object.defineProperty(arguments, "0", {value: 10, writable: true, configurable: true});
      return a;
    })(1)
  ]])
  )
end)

it("mapped arguments: generic descriptor preserves mapping", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {enumerable: false});
      a = 42;
      return arguments[0] === 42;
    })(1)
  ]])
  )
end)

it("non-configurable mapped: defineProperty {value} updates param", function()
  assert.are.equal(
    2,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false});
      Object.defineProperty(arguments, "0", {value: 2});
      return a;
    })(1)
  ]])
  )
end)

it("non-configurable mapped: defineProperty {value} updates arguments[0]", function()
  assert.are.equal(
    2,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false});
      Object.defineProperty(arguments, "0", {value: 2});
      return arguments[0];
    })(1)
  ]])
  )
end)

it("non-configurable mapped: delete returns false", function()
  assert.are.equal(
    false,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false});
      return delete arguments[0];
    })(1)
  ]])
  )
end)

it("non-configurable mapped: writable=false freezes param", function()
  assert.are.equal(
    1,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false, writable: false});
      a = 2;
      return arguments[0];
    })(1)
  ]])
  )
end)

it("non-configurable non-writable mapped: defineProperty {value} throws", function()
  assert.has_error(function()
    exec_js([[
      (function(a) {
        Object.defineProperty(arguments, "0", {configurable: false, writable: false});
        Object.defineProperty(arguments, "0", {value: 2});
      })(1)
    ]])
  end)
end)

it("non-configurable mapped: writable then non-writable then value throws", function()
  assert.has_error(function()
    exec_js([[
      (function(a) {
        Object.defineProperty(arguments, "0", {configurable: false});
        Object.defineProperty(arguments, "0", {writable: false});
        Object.defineProperty(arguments, "0", {value: 2});
      })(1)
    ]])
  end)
end)

it("non-configurable mapped: write through arguments updates param", function()
  assert.are.equal(
    5,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false});
      arguments[0] = 5;
      return a;
    })(1)
  ]])
  )
end)

it("non-configurable mapped: getOwnPropertyDescriptor returns live value", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false});
      a = 42;
      var d = Object.getOwnPropertyDescriptor(arguments, "0");
      return d.value === 42 && d.writable === true && d.configurable === false;
    })(1)
  ]])
  )
end)

it("strict mode: delete non-configurable mapped property throws TypeError", function()
  assert.has_error(function()
    exec_js([[
      (function() {
        "use strict";
        Object.defineProperty(arguments, "0", {configurable: false});
        delete arguments[0];
      })(1)
    ]])
  end)
end)

it("strict mode: delete non-configurable mapped keeps mapping", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function() {
      "use strict";
      Object.defineProperty(arguments, "0", {configurable: false});
      try { delete arguments[0]; } catch(e) {}
      return arguments[0] === 1;
    })(1)
  ]])
  )
end)

it("non-configurable mapped: intervening param change reflected", function()
  assert.are.equal(
    true,
    exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false, writable: false});
      a = 2;
      return arguments[0] === 1;
    })(1)
  ]])
  )
end)

it(
  "non-configurable mapped: intervening arguments write not reflected when non-writable",
  function()
    assert.are.equal(
      1,
      exec_js([[
    return (function(a) {
      Object.defineProperty(arguments, "0", {configurable: false, writable: false});
      arguments[0] = 99;
      return arguments[0];
    })(1)
  ]])
    )
  end
)

it("strict mode: arguments.callee read throws TypeError", function()
  assert.has_error(function()
    exec_js([[
      (function() {
        "use strict";
        arguments.callee;
      })()
    ]])
  end)
end)

it("strict mode: arguments.callee write throws TypeError", function()
  assert.has_error(function()
    exec_js([[
      (function() {
        "use strict";
        arguments.callee = 42;
      })()
    ]])
  end)
end)

it("strict mode: arguments.callee descriptor is accessor, non-configurable", function()
  assert.are.equal(
    true,
    exec_js([[
      return (function() {
        "use strict";
        var d = Object.getOwnPropertyDescriptor(arguments, "callee");
        return d.get !== undefined && d.set !== undefined
          && d.value === undefined && d.enumerable === false && d.configurable === false;
      })()
    ]])
  )
end)

it("strict mode: arguments[0] and arguments.length work", function()
  assert.are.equal(
    true,
    exec_js([[
      return (function(a, b) {
        "use strict";
        return arguments[0] === 10 && arguments[1] === 20 && arguments.length === 2;
      })(10, 20)
    ]])
  )
end)

it("strict mode: arguments.callee throws for named function expression", function()
  assert.has_error(function()
    exec_js([[
      (function myFunc() {
        "use strict";
        arguments.callee;
      })()
    ]])
  end)
end)

it("strict mode: arguments with 0 params", function()
  assert.are.equal(
    true,
    exec_js([[
      return (function() {
        "use strict";
        return arguments.length === 0 && arguments[0] === undefined;
      })()
    ]])
  )
end)

it("strict mode: non-simple params throws SyntaxError", function()
  assert.has_error(function()
    exec_js([[
      (function(a = 1) {
        "use strict";
        return arguments[0];
      })(10)
    ]])
  end)
end)

it("strict mode: arguments not mapped to params", function()
  assert.are.equal(
    true,
    exec_js([[
      return (function(a) {
        "use strict";
        var r1 = arguments[0];
        a = 99;
        return r1 === 1 && arguments[0] === 1;
      })(1)
    ]])
  )
end)

it("strict mode: setting arguments does not update param", function()
  assert.are.equal(
    true,
    exec_js([[
      return (function(a) {
        "use strict";
        arguments[0] = 99;
        return a === 1;
      })(1)
    ]])
  )
end)

it("strict mode: multiple params unmapped", function()
  assert.are.equal(
    true,
    exec_js([[
      return (function(a, b) {
        "use strict";
        a = 10;
        b = 20;
        return arguments[0] === 1 && arguments[1] === 2;
      })(1, 2)
    ]])
  )
end)

it("strict mode: extra arguments preserved", function()
  assert.are.equal(
    2,
    exec_js([[
      return (function(a) {
        "use strict";
        a = 99;
        return arguments[1];
      })(1, 2)
    ]])
  )
end)

it("for..in on non-mapped arguments yields indexed keys", function()
  assert.are.equal(
    true,
    exec_js([[
      var keys = [];
      (function() { for (var k in arguments) { keys.push(k); } })(10, 20, 30);
      return keys.length === 3 && keys[0] === "0" && keys[1] === "1" && keys[2] === "2";
    ]])
  )
end)

it("for..in on mapped arguments yields indexed keys", function()
  assert.are.equal(
    true,
    exec_js([[
      var keys = [];
      (function(a, b, c) { for (var k in arguments) { keys.push(k); } })(10, 20, 30);
      return keys.length === 3 && keys[0] === "0" && keys[1] === "1" && keys[2] === "2";
    ]])
  )
end)

it("for..in on strict-mode arguments yields indexed keys", function()
  assert.are.equal(
    true,
    exec_js([[
      var keys = [];
      (function() { "use strict"; for (var k in arguments) { keys.push(k); } })(10, 20, 30);
      return keys.length === 3 && keys[0] === "0" && keys[1] === "1" && keys[2] === "2";
    ]])
  )
end)

it("getOwnPropertyDescriptor on arguments indexed property returns full descriptor", function()
  assert.are.equal(
    true,
    exec_js([[
      return (function(a) {
        var d = Object.getOwnPropertyDescriptor(arguments, "0");
        return d.value === 10 && d.writable === true && d.enumerable === true && d.configurable === true;
      })(10)
    ]])
  )
end)

it("for..in skips non-enumerable indexed property after defineProperty enumerable=false", function()
  assert.are.equal(
    true,
    exec_js([[
      var keys = [];
      (function(a, b) {
        Object.defineProperty(arguments, "0", {enumerable: false});
        for (var k in arguments) { keys.push(k); }
      })(10, 20);
      return keys.length === 1 && keys[0] === "1";
    ]])
  )
end)

it("for..in on plain object with numeric key yields the key", function()
  assert.are.equal(
    true,
    exec_js([[
      var obj = {};
      obj[0] = 5;
      var keys = [];
      for (var k in obj) { keys.push(k); }
      return keys.length === 1 && keys[0] === "0";
    ]])
  )
end)
