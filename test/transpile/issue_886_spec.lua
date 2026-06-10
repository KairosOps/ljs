local H = require("test.helpers.transpile")
local transpile_ok, run_js, emit_ok, expr_code = H.transpile_ok, H.run_js, H.emit_ok, H.expr_code

describe(
  "Issue #886 — evaluation order: key before ToObject for computed member access",
  function()
    local function throws_key_error(js_snippet)
      local output = run_js([[
      var base = null;
      var prop = function() { throw new Error("key"); };
      try { ]] .. js_snippet .. [[ ; console.log("no error"); }
      catch(e) { console.log(e.message); }
    ]])
      return output
    end

    -- === Simple reads ===

    it("read: null[prop()] throws key error before TypeError", function()
      assert.are.equal("key\n", throws_key_error("base[prop()]"))
    end)

    -- === Simple assignment ===

    it("simple assign: null[prop()] = 5 throws key error before TypeError", function()
      assert.are.equal("key\n", throws_key_error("base[prop()] = 5"))
    end)

    -- === Update expressions (expression context) ===

    it("postfix ++: null[prop()]++ throws key error before TypeError", function()
      assert.are.equal("key\n", throws_key_error("base[prop()]++"))
    end)

    it("postfix --: null[prop()]-- throws key error before TypeError", function()
      assert.are.equal("key\n", throws_key_error("base[prop()]--"))
    end)

    it("prefix ++: ++null[prop()] throws key error before TypeError", function()
      assert.are.equal("key\n", throws_key_error("++base[prop()]"))
    end)

    it("prefix --: --null[prop()] throws key error before TypeError", function()
      assert.are.equal("key\n", throws_key_error("--base[prop()]"))
    end)

    -- === Update expressions (statement context) ===

    it("stmt postfix ++: null[prop()]++ throws key error", function()
      assert.are.equal("key\n", throws_key_error("base[prop()]++"))
    end)

    it("stmt postfix --: null[prop()]-- throws key error", function()
      assert.are.equal("key\n", throws_key_error("base[prop()]--"))
    end)

    -- === Delete ===

    it("delete: delete null[prop()] throws key error before TypeError", function()
      assert.are.equal("key\n", throws_key_error("delete base[prop()]"))
    end)

    -- === Compound assignment (already worked, regression test) ===

    it("compound +=: null[prop()] += 5 throws key error before TypeError (regression)", function()
      assert.are.equal("key\n", throws_key_error("base[prop()] += 5"))
    end)

    -- === Literal key optimization (should NOT produce IIFE) ===

    it("literal key: arr['key'] uses direct access (no IIFE)", function()
      local code = emit_ok("arr['key'];")
      assert(code:find('_ljs_to_object(arr)["key"]', 1, true) ~= nil, "expected direct ToObject + access")
      assert(not code:find("(function", 1, true), "expected no IIFE for literal key")
    end)

    it("numeric key: arr[0] uses direct access (no IIFE)", function()
      local code = emit_ok("arr[0];")
      assert(code:find("_ljs_to_object(arr)[(0)", 1, true) ~= nil, "expected direct index")
      assert(not code:find("(function", 1, true), "expected no IIFE for literal key")
    end)

    -- === Dot access (should NOT produce IIFE) ===

    it("dot access: obj.prop uses direct ToObject (no IIFE)", function()
      local code = emit_ok("obj.prop;")
      assert(code:find("_ljs_to_object(obj)", 1, true) ~= nil, "expected ToObject")
      assert(not code:find("(function", 1, true), "expected no IIFE for dot access")
    end)

    -- === Correct behavior with valid base ===

    it("valid base: postfix ++ on valid obj works correctly", function()
      local output = run_js([[
      var obj = {x: 5};
      var key = "x";
      var result = obj[key]++;
      console.log(result, obj.x);
    ]])
      assert.are.equal("5 6\n", output)
    end)
  end
)
