local H = require("test.helpers.transpile")
local transpile_ok, run_js = H.transpile_ok, H.run_js

local function count_temps(code)
  return select(
    2,
    code:gsub("_ljs_d(%d+)", function()
      return ""
    end)
  )
end

local function has_temps(code)
  return count_temps(code) > 0
end

describe("issue #755 — reduce locals to stay within 200-variable limit", function()
  describe("fewer temps for simple destructuring", function()
    it("single-property object destructuring with identifier RHS has no temps", function()
      local code = transpile_ok("let {x} = obj;")
      assert(not has_temps(code), "expected no temps for simple single-property destructuring")
    end)

    it("multi-property object destructuring with identifier RHS has fewer temps", function()
      local code = transpile_ok("let {a, b, c} = obj;")
      local n = count_temps(code)
      assert(n <= 4, "expected at most 4 _ljs_d refs, got " .. n)
    end)

    it("array destructuring with identifier RHS has no temps", function()
      local code = transpile_ok("let [a] = arr;")
      assert(not has_temps(code), "expected no temps for simple array destructuring")
    end)

    it("multi-element array destructuring with identifier RHS has no temps", function()
      local code = transpile_ok("let [a, b, c] = arr;")
      assert(not has_temps(code), "expected no temps")
    end)

    it("many simple destructuring patterns in function body load without error", function()
      local lines = { "function f() {" }
      lines[#lines + 1] = "  var obj = {};"
      for i = 1, 80 do
        lines[#lines + 1] = string.format("  var {x%d} = obj;", i)
      end
      lines[#lines + 1] = "}"
      local js = table.concat(lines, "\n")
      local code = transpile_ok(js)
      local fn, err = load(code)
      assert.is.not_nil(fn, "load failed: " .. tostring(err))
    end)

    it("single-property object destructuring — runtime correctness", function()
      local out = run_js("var obj = {x: 42}; let {x} = obj; console.log(x);")
      assert.are.equal("42\n", out)
    end)

    it("multi-property object destructuring — runtime correctness", function()
      local out = run_js("var obj = {a: 1, b: 2, c: 3}; let {a, b, c} = obj; console.log(a, b, c);")
      assert.are.equal("1 2 3\n", out)
    end)

    it("array destructuring — runtime correctness", function()
      local out = run_js("var arr = [10, 20]; let [a, b] = arr; console.log(a, b);")
      assert.are.equal("10 20\n", out)
    end)

    it("complex RHS still creates temp", function()
      local code = transpile_ok("let {x} = foo();")
      assert(has_temps(code), "expected temp for complex RHS")
    end)

    it("nested pattern still creates temps", function()
      local code = transpile_ok("let {a: {b}} = obj;")
      assert(has_temps(code), "expected temps for nested pattern")
    end)

    it("var destructuring with identifier RHS has no temps", function()
      local code = transpile_ok("var {x} = obj;")
      assert(not has_temps(code), "expected no temps for var destructuring with simple RHS")
    end)

    it("var destructuring — runtime correctness", function()
      local out = run_js("var obj = {x: 99}; var {x} = obj; console.log(x);")
      assert.are.equal("99\n", out)
    end)

    it("destructuring with rename — runtime correctness", function()
      local out = run_js("var obj = {x: 7}; let {x: y} = obj; console.log(y);")
      assert.are.equal("7\n", out)
    end)

    it("many var destructuring patterns in function body load without error", function()
      local lines = { "function f() {" }
      lines[#lines + 1] = "  var obj = {};"
      lines[#lines + 1] = "  var arr = [1];"
      for i = 1, 40 do
        lines[#lines + 1] = string.format("  var {x%d} = obj;", i)
        lines[#lines + 1] = string.format("  var [y%d] = arr;", i)
      end
      lines[#lines + 1] = "}"
      local js = table.concat(lines, "\n")
      local code = transpile_ok(js)
      local fn, err = load(code)
      assert.is.not_nil(fn, "load failed: " .. tostring(err))
    end)
  end)

  describe("statement chunking with do blocks", function()
    it("many non-trivial destructuring statements in function body", function()
      local lines = { "function f() {" }
      for i = 1, 100 do
        lines[#lines + 1] = string.format("  let {x%d} = {x%d: %d};", i, i, i)
      end
      lines[#lines + 1] = "  return x1 + x100;"
      lines[#lines + 1] = "}"
      lines[#lines + 1] = "console.log(f());"
      local js = table.concat(lines, "\n")
      local code = transpile_ok(js)
      local fn, err = load(code)
      assert.is.not_nil(fn, "load failed: " .. tostring(err))
    end)

    it("let variable referenced across chunk boundaries", function()
      local out = run_js([[
        var s = 0;
        for (var i = 0; i < 5; i++) {
          let x = i * 2;
          s = s + x;
        }
        console.log(s);
      ]])
      assert.are.equal("20\n", out)
    end)

    it("var hoisting works with many statements", function()
      local lines = {}
      lines[#lines + 1] = "function f() {"
      lines[#lines + 1] = "  x = 42;"
      for i = 1, 60 do
        lines[#lines + 1] = string.format("  var y%d = %d;", i, i)
      end
      lines[#lines + 1] = "  if (true) { var x; }"
      lines[#lines + 1] = "  return x;"
      lines[#lines + 1] = "}"
      lines[#lines + 1] = "console.log(f());"
      local js = table.concat(lines, "\n")
      local code = transpile_ok(js)
      local fn, err = load(code)
      assert.is.not_nil(fn, "load failed: " .. tostring(err))
      local run_ok, result = pcall(fn)
      assert(run_ok, "runtime error: " .. tostring(result))
    end)

    it("function declarations work with many other statements", function()
      local lines = { "function f() {" }
      lines[#lines + 1] = "  function g() { return 1; }"
      for i = 1, 80 do
        lines[#lines + 1] = string.format("  let x%d = %d;", i, i)
      end
      lines[#lines + 1] = "  return g() + x1;"
      lines[#lines + 1] = "}"
      lines[#lines + 1] = "console.log(f());"
      local js = table.concat(lines, "\n")
      local code = transpile_ok(js)
      local fn, err = load(code)
      assert.is.not_nil(fn, "load failed: " .. tostring(err))
    end)
  end)
end)
