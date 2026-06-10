local H = require("test.helpers.transpile")
local transpile_ok, run_js, emit_ok, expr_code = H.transpile_ok, H.run_js, H.emit_ok, H.expr_code

describe(
  "Issue #886 — evaluation order: key before ToObject for computed member access",
  function()
    -- === Phase 1: Simple reads ===

    it("null[prop()] read throws from prop before TypeError (key eval before ToObject)", function()
      local output = run_js([[
      var base = null;
      var prop = function() { throw new Error("key"); };
      try { base[prop()]; console.log("no error"); }
      catch(e) { console.log(e.message); }
    ]])
      assert.are.equal("key\n", output)
    end)
  end
)
