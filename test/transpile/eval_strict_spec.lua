local H = require("test.helpers.transpile")
local emit_ok = H.emit_ok
local run_js = H.run_js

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

describe("transpile — eval this propagation (#906)", function()
  it("scope_snap includes _ljs_arrow_this with scope vars", function()
    local code = emit_ok([[
      "use strict";
      function f() {
        var x = 10;
        eval("x + 1");
      }
    ]])
    -- The scope_snap should contain _ljs_arrow_this to propagate this binding
    assert(
      code:find('_ljs_arrow_this ~= nil'),
      "expected _ljs_arrow_this in scope_snap, got:\n" .. code
    )
  end)

  it("strict eval with no scope vars passes _ljs_arrow_this in scope table", function()
    local code = emit_ok([[
      "use strict";
      eval("1 + 2");
    ]])
    -- Should NOT pass nil as scope_snap; should pass table with _ljs_arrow_this
    assert(
      code:find('_ljs_arrow_this ~= nil'),
      "expected _ljs_arrow_this in eval scope table (no scope vars case), got:\n" .. code
    )
  end)

  it("eval() with no args and scope vars inserts nil placeholder for x", function()
    local code = emit_ok([[
      "use strict";
      function f() {
        var x = 10;
        eval();
      }
    ]])
    -- When eval() has no JS args, nil placeholder must come before scope_snap
    -- Pattern: _ljs_call(eval, nil, _ljs_scope_snap, true)
    assert(
      code:find('eval, nil, _ljs_scope_snap'),
      "expected nil placeholder before scope_snap when eval() has no args (mutable case), got:\n" .. code
    )
  end)

  it("eval() with no args and immutable scope vars inserts nil placeholder for x", function()
    local code = emit_ok([[
      "use strict";
      function f() {
        const x = 10;
        eval();
      }
    ]])
    -- Pattern: _ljs_call(eval, nil, {const_table}, true)
    assert(
      code:find('eval, nil,'),
      "expected nil placeholder before scope_snap when eval() has no args (immutable case), got:\n" .. code
    )
  end)

  it("eval('this') in strict IIFE returns undefined", function()
    local output = run_js([[
      "use strict";
      var result = (function() {
        return eval("this");
      })();
      console.log(result === undefined);
    ]])
    assert.are.equal("true", output:gsub("%s+", ""))
  end)

  it("eval() with no args returns undefined", function()
    local output = run_js([[
      "use strict";
      var result = eval();
      console.log(result === undefined);
    ]])
    assert.are.equal("true", output:gsub("%s+", ""))
  end)

  it("eval() with no args and no scope vars returns undefined in strict mode", function()
    local output = run_js([[
      "use strict";
      console.log(eval() === undefined);
    ]])
    assert.are.equal("true", output:gsub("%s+", ""))
  end)

  it("eval('this') in sloppy mode returns global object", function()
    local output = run_js([[
      console.log(eval("this") === (typeof globalThis !== 'undefined' ? globalThis : this));
    ]])
    assert.are.equal("true", output:gsub("%s+", ""))
  end)

  it("eval('this') in strict method preserves bound this", function()
    local output = run_js([[
      var obj = {};
      function getThis() { "use strict"; return eval("this"); }
      console.log(getThis.call(obj) === obj);
    ]])
    assert.are.equal("true", output:gsub("%s+", ""))
  end)
end)
