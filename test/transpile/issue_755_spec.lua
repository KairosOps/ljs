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

    it("many simple destructuring patterns load without error", function()
      local lines = { "var obj = {};" }
      for i = 1, 80 do
        lines[#lines + 1] = string.format("var {x%d} = obj;", i)
      end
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

    it("many var destructuring patterns load without error", function()
      local lines = { "var obj = {};", "var arr = [1];" }
      for i = 1, 40 do
        lines[#lines + 1] = string.format("var {x%d} = obj;", i)
        lines[#lines + 1] = string.format("var [y%d] = arr;", i)
      end
      local js = table.concat(lines, "\n")
      local code = transpile_ok(js)
      local fn, err = load(code)
      assert.is.not_nil(fn, "load failed: " .. tostring(err))
    end)
  end)
end)
