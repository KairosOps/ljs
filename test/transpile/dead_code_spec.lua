local H = require("test.helpers.transpile")
local transpile_ok, run_js = H.transpile_ok, H.run_js

local function loads_ok(src)
  local code = transpile_ok(src)
  local fn, err = load(code)
  assert.is_not_nil(fn, "transpiled code should load: " .. tostring(err))
  return fn
end

describe("Dead code elimination — terminal statements", function()
  it("return with linebreak before expression returns undefined", function()
    local output = run_js("function f() { return\n1; }\nconsole.log(f())")
    assert.are.equal("undefined", output:match("^[^\n]*"))
  end)

  it("return with linebreak before binary expression returns undefined", function()
    local output = run_js("function f() { return\n1 + 2; }\nconsole.log(f())")
    assert.are.equal("undefined", output:match("^[^\n]*"))
  end)

  it("return with explicit value still works", function()
    local output = run_js("function f() { return 42; }\nconsole.log(f())")
    assert.are.equal("42", output:match("^[^\n]*"))
  end)

  it("dead code after return does not prevent Lua load", function()
    loads_ok("function f() { return\n1; }")
  end)

  it("dead code after throw does not prevent Lua load", function()
    loads_ok([[
      function f() {
        try { throw new Error("x"); 1 + 2; } catch(e) {}
      }
    ]])
  end)

  it("dead code after break does not prevent Lua load", function()
    loads_ok([[
      function f() {
        while (true) { break; 1 + 2; }
      }
    ]])
  end)

  it("dead code after continue does not prevent Lua load", function()
    loads_ok([[
      function f() {
        for (var i = 0; i < 3; i++) { continue; 1 + 2; }
      }
    ]])
  end)

  it("transpiled code does not contain dead code after return", function()
    local code = transpile_ok("function f() { return\n1 + 2; }")
    local return_count = select(2, code:gsub("return ", ""))
    assert(return_count <= 2, "expected at most 2 returns (explicit + trailing), got:\n" .. code)
  end)
end)
