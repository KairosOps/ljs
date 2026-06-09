local H = require("test.helpers.transpile")
local emit_ok = H.emit_ok

describe("transpile — eval strict mode propagation (#876)", function()
  -- Helper: transpile a function body and return the Lua code
  local function transpile_fn(js)
    return emit_ok(js)
  end

  it("direct eval in strict function includes strict flag (no vars)", function()
    local code = transpile_fn([[
      "use strict";
      eval("1 + 2");
    ]])
    -- Should have strict flag passed to eval
    assert(
      code:find(", true)"),
      "expected strict flag ', true)' in eval call, got:\n" .. code
    )
  end)

  it("direct eval in strict function includes strict flag (with scope vars)", function()
    local code = transpile_fn([[
      "use strict";
      function f() {
        var x = 10;
        eval("x + 1");
      }
    ]])
    -- Should have strict flag passed alongside scope snap
    assert(
      code:find(", true)"),
      "expected strict flag ', true)' in eval call, got:\n" .. code
    )
  end)

  it("direct eval in sloppy function does NOT include strict flag", function()
    local code = transpile_fn([[
      eval("1 + 2");
    ]])
    -- Should NOT have strict flag
    assert.is_falsy(
      code:find("_ljs_call%(eval.-, true%)"),
      "expected no strict flag in eval call, got:\n" .. code
    )
  end)

  it("indirect eval does NOT include strict flag", function()
    local code = transpile_fn([[
      "use strict";
      var e = eval;
      e("1 + 2");
    ]])
    -- Indirect eval should not have scope snap or strict flag
    assert.is_falsy(
      code:find(", true)"),
      "expected no strict flag for indirect eval, got:\n" .. code
    )
  end)
end)
