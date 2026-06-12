local H = require("test.helpers.transpile")
local run_js = H.run_js

describe("TRANSPILER: logical assignment operators (&&=, ||=, ??=)", function()
  describe("||= operator", function()
    it("x ||= 42 when x is falsy (0)", function()
      local output = run_js("let x = 0; x ||= 42; console.log(x);")
      assert.are.equal("42\n", output)
    end)

    it("x ||= 42 when x is truthy (1)", function()
      local output = run_js("let x = 1; x ||= 42; console.log(x);")
      assert.are.equal("1\n", output)
    end)

    it("x ||= 42 when x is undefined", function()
      local output = run_js("let x; x ||= 42; console.log(x);")
      assert.are.equal("42\n", output)
    end)

    it("x ||= 42 when x is empty string", function()
      local output = run_js('let x = ""; x ||= 42; console.log(x);')
      assert.are.equal("42\n", output)
    end)

    it("x ||= 42 when x is null", function()
      local output = run_js("let x = null; x ||= 42; console.log(x);")
      assert.are.equal("42\n", output)
    end)

    it("||= returns value in expression context", function()
      local output = run_js("let x = 0; let y = x ||= 42; console.log(y);")
      assert.are.equal("42\n", output)
    end)
  end)

  describe("&&= operator", function()
    it("x &&= 99 when x is truthy (1)", function()
      local output = run_js("let x = 1; x &&= 99; console.log(x);")
      assert.are.equal("99\n", output)
    end)

    it("x &&= 99 when x is falsy (0)", function()
      local output = run_js("let x = 0; x &&= 99; console.log(x);")
      assert.are.equal("0\n", output)
    end)

    it("x &&= 99 when x is undefined", function()
      local output = run_js("let x; x &&= 99; console.log(x);")
      assert.are.equal("undefined\n", output)
    end)

    it("&&= returns value in expression context", function()
      local output = run_js("let x = 1; let y = x &&= 99; console.log(y);")
      assert.are.equal("99\n", output)
    end)
  end)

  describe("??= operator", function()
    it("x ??= 77 when x is null", function()
      local output = run_js("let x = null; x ??= 77; console.log(x);")
      assert.are.equal("77\n", output)
    end)

    it("x ??= 77 when x is undefined", function()
      local output = run_js("let x; x ??= 77; console.log(x);")
      assert.are.equal("77\n", output)
    end)

    it("x ??= 77 when x is 5", function()
      local output = run_js("let x = 5; x ??= 77; console.log(x);")
      assert.are.equal("5\n", output)
    end)

    it("x ??= 77 when x is 0 (0 is not nullish)", function()
      local output = run_js("let x = 0; x ??= 77; console.log(x);")
      assert.are.equal("0\n", output)
    end)

    it("??= returns value in expression context", function()
      local output = run_js("let x = null; let y = x ??= 77; console.log(y);")
      assert.are.equal("77\n", output)
    end)
  end)

  describe("member expression LHS", function()
    it("obj.a ||= 10 when falsy", function()
      local output = run_js("let obj = {a: 0}; obj.a ||= 10; console.log(obj.a);")
      assert.are.equal("10\n", output)
    end)

    it("obj.a ||= 10 when truthy", function()
      local output = run_js("let obj = {a: 5}; obj.a ||= 10; console.log(obj.a);")
      assert.are.equal("5\n", output)
    end)

    it("obj.a &&= 99 when truthy", function()
      local output = run_js("let obj = {a: 5}; obj.a &&= 99; console.log(obj.a);")
      assert.are.equal("99\n", output)
    end)

    it("obj.a &&= 99 when falsy", function()
      local output = run_js("let obj = {a: 0}; obj.a &&= 99; console.log(obj.a);")
      assert.are.equal("0\n", output)
    end)

    it("obj.a ??= 77 when null", function()
      local output = run_js("let obj = {a: null}; obj.a ??= 77; console.log(obj.a);")
      assert.are.equal("77\n", output)
    end)

    it("obj.a ??= 77 when defined", function()
      local output = run_js("let obj = {a: 5}; obj.a ??= 77; console.log(obj.a);")
      assert.are.equal("5\n", output)
    end)

    it("computed member: obj[key] ||= 10", function()
      local output = run_js('let obj = {x: 0}; let key = "x"; obj[key] ||= 10; console.log(obj.x);')
      assert.are.equal("10\n", output)
    end)
  end)

  describe("short-circuit: RHS side effects skipped", function()
    it("||= skips RHS when truthy", function()
      local output = run_js([[
        let x = 1;
        let called = false;
        function sideEffect() { called = true; return 42; }
        x ||= sideEffect();
        console.log(x, called);
      ]])
      assert.are.equal("1 false\n", output)
    end)

    it("&&= skips RHS when falsy", function()
      local output = run_js([[
        let x = 0;
        let called = false;
        function sideEffect() { called = true; return 42; }
        x &&= sideEffect();
        console.log(x, called);
      ]])
      assert.are.equal("0 false\n", output)
    end)

    it("??= skips RHS when defined", function()
      local output = run_js([[
        let x = 5;
        let called = false;
        function sideEffect() { called = true; return 42; }
        x ??= sideEffect();
        console.log(x, called);
      ]])
      assert.are.equal("5 false\n", output)
    end)
  end)

  describe("member expression in expression context", function()
    it("obj.a ||= 10 returns assigned value", function()
      local output = run_js("let obj = {a: 0}; let y = obj.a ||= 10; console.log(y, obj.a);")
      assert.are.equal("10 10\n", output)
    end)

    it("obj.a ||= 10 returns old value when truthy", function()
      local output = run_js("let obj = {a: 5}; let y = obj.a ||= 10; console.log(y, obj.a);")
      assert.are.equal("5 5\n", output)
    end)
  end)
end)
