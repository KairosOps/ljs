local H = require("test.helpers.transpile")
local expr_code, run_js, emit_ok = H.expr_code, H.run_js, H.emit_ok

describe("Super Object tests", function()
  it("super.prop in object literal method resolves via runtime prototype", function()
    -- GetSuperBase is _ljs_get_proto(theObject), evaluated lazily, NOT a
    -- hardcoded Object.prototype reference.
    local code = H.transpile_ok([[var obj = { method() { return super.toString; } }]])
    assert(code:find("_ljs_get_proto"), "expected _ljs_get_proto for super base in object literal")
  end)

  it("super.prop in object method returns Object.prototype property", function()
    local out = run_js([[
    var obj = { method() { return super.toString; } };
    console.log(typeof obj.method());
  ]])
    assert.are.equal("function\n", out)
  end)

  it("super.method() call in object literal method", function()
    local out = run_js([[
    var obj = { toString() { return "custom"; }, method() { return super.toString(); } };
    console.log(obj.method());
  ]])
    assert.are.equal("[object Object]\n", out)
  end)

  it("super[expr] computed access in object literal method", function()
    -- Computed super also resolves through the lazy runtime prototype.
    local code = H.transpile_ok([[var obj = { method() { return super["toString"]; } }]])
    assert(
      code:find("_ljs_get_proto"),
      "expected _ljs_get_proto for computed super in object literal"
    )
  end)

  it("nested object methods with super", function()
    local out = run_js([[
    var obj = {
      a() { return super.toString(); },
      b() { return super.hasOwnProperty("a"); }
    };
    console.log(typeof obj.a());
    console.log(obj.b());
  ]])
    assert.are.equal("string\ntrue\n", out)
  end)
end)
