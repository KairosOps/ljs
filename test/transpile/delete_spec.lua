local H = require("test.helpers.transpile")
local transpile_ok, expr_code, emit_ok, run_js = H.transpile_ok, H.expr_code, H.emit_ok, H.run_js

describe("Unit tests — delete expression", function()
  it("delete obj.prop (statement)", function()
    local code = transpile_ok("delete obj.prop;")
    assert(
      code:find('_ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
      "expected _ljs_delete call"
    )
  end)

  it("delete obj[key] (statement)", function()
    local code = transpile_ok("delete obj[key];")
    assert(code:find("_ljs_delete(_ljs_d", 1, true), "expected deferred _ljs_delete call")
    assert(code:find("_ljs_to_object(_ljs_d", 1, true), "expected deferred _ljs_to_object")
  end)

  it("delete obj['str'] (statement, string computed)", function()
    local code = transpile_ok('delete obj["str"];')
    assert(
      code:find('_ljs_delete(_ljs_to_object(obj), "str")', 1, true),
      "expected _ljs_delete call"
    )
  end)

  it("delete arr[0] (statement, numeric index)", function()
    local code = transpile_ok("delete arr[0];")
    assert(
      code:find("_ljs_delete(_ljs_to_object(arr), (0) + 1)", 1, true),
      "expected _ljs_delete call"
    )
  end)

  it("delete a.b.c (nested member)", function()
    local code = transpile_ok("delete a.b.c;")
    assert(
      code:find('_ljs_delete(_ljs_to_object(_ljs_to_object(a).b), "c")', 1, true),
      "expected _ljs_delete call"
    )
  end)

  it("delete getObj().prop (call result member)", function()
    local code = transpile_ok("delete getObj().prop;")
    assert(
      code:find('_ljs_delete(_ljs_to_object(_ljs_call(getObj)), "prop")', 1, true),
      "expected _ljs_delete with _ljs_call"
    )
    assert(code:find("local function _ljs_call"), "expected _ljs_call helper")
  end)

  it("delete x (identifier, statement — emits nothing)", function()
    local code = emit_ok("delete x;")
    assert(not code:find("_ljs_delete"), "expected no _ljs_delete for identifier delete")
  end)

  it("delete 42 (literal, statement — emits nothing)", function()
    local code = emit_ok("delete 42;")
    assert(not code:find("_ljs_delete"), "expected no _ljs_delete for literal delete")
  end)

  it("delete null (null, statement — emits nothing)", function()
    local code = emit_ok("delete null;")
    assert(not code:find("_ljs_delete"), "expected no _ljs_delete for null delete")
  end)

  it("delete f() (call, statement — emits nothing)", function()
    local code = transpile_ok("delete f();")
    assert(code:find("local function _ljs_call"), "expected _ljs_call helper")
    local ecode = emit_ok("delete f();")
    assert(not ecode:find("_ljs_delete"), "expected no _ljs_delete for call delete")
  end)

  it("let r = delete obj.prop (expression context)", function()
    local code = expr_code("let r = delete obj.prop")
    assert.are.equal('local r = _ljs_delete(_ljs_to_object(obj), "prop")', code)
  end)

  it("let r = delete obj[key] (expression, computed)", function()
    local code = expr_code("let r = delete obj[key]")
    assert(code:find("(function", 1, true) ~= nil, "expected IIFE")
    assert(code:find("local _ljs_d", 1, true) ~= nil, "expected deferred local base temp")
    assert(code:find("_ljs_index(key)", 1, true) ~= nil, "expected key calc via _ljs_index")
    assert(code:find("_ljs_to_object(_ljs_d", 1, true) ~= nil, "expected deferred ToObject")
    assert(code:find("_ljs_delete(_ljs_d", 1, true) ~= nil, "expected deferred _ljs_delete")
  end)

  it("let r = delete arr[0] (expression, numeric)", function()
    local code = expr_code("let r = delete arr[0]")
    assert.are.equal("local r = _ljs_delete(_ljs_to_object(arr), (0) + 1)", code)
  end)

  it("let r = delete x (expression, identifier — true)", function()
    local code = expr_code("let r = delete x")
    assert.are.equal("local r = true", code)
  end)

  it("let r = delete 42 (expression, literal — true)", function()
    local code = expr_code("let r = delete 42")
    assert.are.equal("local r = true", code)
  end)

  it("let r = delete null (expression, null — true)", function()
    local code = expr_code("let r = delete null")
    assert.are.equal("local r = true", code)
  end)

  it("result = delete obj.prop (assignment RHS)", function()
    local code = expr_code("result = delete obj.prop")
    assert.are.equal('result = _ljs_delete(_ljs_to_object(obj), "prop")', code)
  end)

  it("x += delete y (compound assignment RHS)", function()
    local code = expr_code("x += delete y")
    assert.are.equal("x = _ljs_add(x, true)", code)
  end)

  it("delete in binary: delete obj.prop + 1", function()
    local code = expr_code("delete obj.prop + 1")
    assert.are.equal('_ljs_add(_ljs_delete(_ljs_to_object(obj), "prop"), 1)', code)
  end)

  it("delete in binary: delete obj.prop === true", function()
    local code = expr_code("delete obj.prop === true")
    assert.are.equal(
      'local _ = _ljs_strict_eq(_ljs_delete(_ljs_to_object(obj), "prop"), true)',
      code
    )
  end)

  it("delete in logical: delete x && delete y", function()
    local code = expr_code("delete x && delete y")
    assert.are.equal(
      "(function() local _ljs_v = true; if _ljs_to_boolean(_ljs_v) then return true else return _ljs_v end end)()",
      code
    )
  end)

  it("delete in logical: delete obj.prop || delete y", function()
    local code = expr_code("delete obj.prop || delete y")
    assert.are.equal(
      '(function() local _ljs_v = _ljs_delete(_ljs_to_object(obj), "prop"); if _ljs_to_boolean(_ljs_v) then return _ljs_v else return true end end)()',
      code
    )
  end)

  it("delete in ternary: delete obj.prop ? 1 : 0", function()
    assert.are.equal(
      'local r = (function() if _ljs_to_boolean(_ljs_delete(_ljs_to_object(obj), "prop")) then return 1 else return 0 end end)()',
      expr_code("let r = delete obj.prop ? 1 : 0;")
    )
  end)

  it("delete in ternary: flag ? delete obj.prop : delete y", function()
    assert.are.equal(
      'local r = (function() if _ljs_to_boolean(flag) then return _ljs_delete(_ljs_to_object(obj), "prop") else return true end end)()',
      expr_code("let r = flag ? delete obj.prop : delete y;")
    )
  end)

  it("delete in if condition", function()
    local code = transpile_ok("if (delete obj.prop) { x; }")
    assert(
      code:find('if _ljs_to_boolean(_ljs_delete(_ljs_to_object(obj), "prop")) then', 1, true),
      "expected if with _ljs_delete"
    )
  end)

  it("delete in while condition", function()
    local code = transpile_ok("while (delete obj.prop) { x; }")
    assert(
      code:find('while _ljs_to_boolean(_ljs_delete(_ljs_to_object(obj), "prop")) do', 1, true),
      "expected while with _ljs_delete"
    )
  end)

  it("delete in return statement", function()
    local code = transpile_ok("function f() { return delete obj.prop; }")
    assert(
      code:find('return _ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
      "expected return with _ljs_delete"
    )
  end)

  it("delete in throw statement", function()
    local code = transpile_ok("throw delete obj.prop;")
    assert(
      code:find('error(_ljs_delete(_ljs_to_object(obj), "prop"), 0)', 1, true),
      "expected error with _ljs_delete"
    )
  end)

  it("delete in array element", function()
    local code = expr_code("[delete obj.prop]")
    assert.are.equal('_ljs_arr_lit(_ljs_delete(_ljs_to_object(obj), "prop"))', code)
  end)

  it("delete in object value", function()
    local code = expr_code("({a: delete obj.prop})")
    assert.are.equal(
      '_ljs_object_ordered({"a"}, {a = _ljs_delete(_ljs_to_object(obj), "prop")})',
      code
    )
  end)

  it("!delete x (unary NOT of delete)", function()
    local code = expr_code("!delete x")
    assert.are.equal("local _ = not _ljs_to_boolean(true)", code)
  end)

  it("delete !x (delete of unary NOT)", function()
    local code = emit_ok("delete !x;")
    assert(not code:find("_ljs_delete"), "expected no _ljs_delete for unary NOT delete")
  end)

  it("delete --x (delete of prefix decrement — statement, emits nothing)", function()
    local code = emit_ok("delete --x;")
    assert(not code:find("_ljs_delete"), "expected no _ljs_delete for prefix decrement delete")
  end)

  it("delete delete x (double delete, statement — emits nothing)", function()
    local code = emit_ok("delete delete x;")
    assert(not code:find("_ljs_delete"), "expected no _ljs_delete for double delete")
  end)

  it("let r = delete delete obj.prop (double delete, expression)", function()
    local code = expr_code("let r = delete delete obj.prop")
    assert.are.equal("local r = true", code)
  end)

  it("multiple delete member statements", function()
    local code = transpile_ok("delete obj.a; delete obj.b;")
    assert(
      code:find('_ljs_delete(_ljs_to_object(obj), "a")', 1, true),
      "expected _ljs_delete obj.a"
    )
    assert(
      code:find('_ljs_delete(_ljs_to_object(obj), "b")', 1, true),
      "expected _ljs_delete obj.b"
    )
  end)

  it("delete member in for loop init", function()
    local code = transpile_ok("for (delete obj.prop; x; y) {}")
    assert(
      code:find('_ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
      "expected _ljs_delete in init"
    )
    assert(code:find("while _ljs_to_boolean(x) do", 1, true), "expected while")
  end)

  it("delete member in do-while body", function()
    local code = transpile_ok("do { delete obj.prop; } while (x);")
    assert(
      code:find('_ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
      "expected _ljs_delete in body"
    )
    assert(code:find("until not _ljs_to_boolean(x)", 1, true), "expected until")
  end)

  it("delete member in switch case", function()
    local code = transpile_ok("switch (x) { case 1: delete obj.prop; }")
    assert(
      code:find('_ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
      "expected _ljs_delete in case"
    )
    assert(code:find("_ljs_sw == 1", 1, true), "expected case comparison")
  end)

  it("let r = delete undefined (non-configurable global)", function()
    assert.are.equal("local r = false", expr_code("let r = delete undefined"))
  end)

  it("let r = delete NaN (non-configurable global)", function()
    assert.are.equal("local r = false", expr_code("let r = delete NaN"))
  end)

  it("let r = delete Infinity (non-configurable global)", function()
    assert.are.equal("local r = false", expr_code("let r = delete Infinity"))
  end)

  it("let r = delete declared_var (declared identifier)", function()
    assert.are.equal("local r = false", expr_code("let x; let r = delete x"))
  end)

  it("delete delete undefined (double delete — inner false, outer true)", function()
    assert.are.equal("local r = true", expr_code("let r = delete delete undefined"))
  end)

  it("let r = delete undeclaredVar (undeclared identifier — true)", function()
    assert.are.equal("local r = true", expr_code("let r = delete undeclaredVar"))
  end)

  it("delete string index wraps in _ljs_to_object", function()
    local code = transpile_ok('delete "test"[0];')
    assert(
      code:find('_ljs_delete(_ljs_to_object("test"),', 1, true),
      "expected _ljs_to_object wrapper"
    )
  end)

  it("delete number property wraps in _ljs_to_object", function()
    local code = expr_code("let r = delete (42).x")
    assert.are.equal('local r = _ljs_delete(_ljs_to_object(42), "x")', code)
  end)

  it("delete boolean property wraps in _ljs_to_object", function()
    local code = transpile_ok("delete true.toString;")
    assert(
      code:find("_ljs_delete(_ljs_to_object(true),", 1, true),
      "expected _ljs_to_object wrapper"
    )
  end)

  it("delete arguments returns false (non-strict, no params)", function()
    assert.are.equal("false\n", run_js("(function(){ console.log(delete arguments); })()"))
  end)

  it("delete arguments returns false (non-strict, with params)", function()
    assert.are.equal("false\n", run_js("(function(x){ console.log(delete arguments); })(1)"))
  end)

  it("delete arguments[0] returns true (member expression)", function()
    assert.are.equal("true\n", run_js("(function(x){ console.log(delete arguments[0]); })(1)"))
  end)

  it("delete arguments.callee returns true (member expression)", function()
    assert.are.equal("true\n", run_js("(function(){ console.log(delete arguments.callee); })()"))
  end)

  it("delete arguments.length returns true (member expression)", function()
    assert.are.equal("true\n", run_js("(function(){ console.log(delete arguments.length); })()"))
  end)

  -- delete super.prop / delete super[expr] — must throw ReferenceError (ECMA-262 §13.5.1.2 step 4.b)
  describe("delete super property", function()
    it("delete super.x (statement) generates _ljs_ref_error", function()
      local code = transpile_ok("class C extends Object { m() { delete super.x; } }")
      assert(code:find("_ljs_ref_error", 1, true), "expected _ljs_ref_error call")
    end)

    it("delete super.x (statement) throws ReferenceError at runtime", function()
      local output = run_js([[
        class C extends Object { m() { try { delete super.x; } catch(e) { console.log(e instanceof ReferenceError); } } }
        new C().m();
      ]])
      assert.are.equal("true\n", output)
    end)

    it(
      "delete super[key] (statement) evaluates key side effect then throws ReferenceError",
      function()
        local output = run_js([[
        let sideEffect = false;
        class C extends Object { m() { try { delete super[(sideEffect = true, 'x')]; } catch(e) { console.log(e instanceof ReferenceError && sideEffect); } } }
        new C().m();
      ]])
        assert.are.equal("true\n", output)
      end
    )

    it("delete super['x'] (computed string literal, statement) throws ReferenceError", function()
      local code = transpile_ok("class C extends Object { m() { delete super['x']; } }")
      assert(code:find("_ljs_ref_error", 1, true), "expected _ljs_ref_error call")
    end)

    it("delete super[key] (computed expression, statement) evaluates key then throws", function()
      local code =
        transpile_ok("class C extends Object { m() { var s = false; delete super[s = true]; } }")
      assert(code:find("_ljs_ref_error", 1, true), "expected _ljs_ref_error call")
      -- key expression must be evaluated before the throw
      assert(code:find("s = true", 1, true), "expected key side effect evaluation")
    end)

    it("let r = delete super.x (expression) generates _ljs_ref_error", function()
      local code = transpile_ok("class C extends Object { m() { let r = delete super.x; } }")
      assert(code:find("_ljs_ref_error", 1, true), "expected _ljs_ref_error call")
    end)

    it("let r = delete super.x (expression) throws ReferenceError at runtime", function()
      local output = run_js([[
        class C extends Object { m() { try { let r = delete super.x; } catch(e) { console.log(e instanceof ReferenceError); } } }
        new C().m();
      ]])
      assert.are.equal("true\n", output)
    end)

    it("let r = delete super[key] (expression, computed) evaluates key then throws", function()
      local code = transpile_ok(
        "class C extends Object { m() { var s = false; let r = delete super[s = true]; } }"
      )
      assert(code:find("_ljs_ref_error", 1, true), "expected _ljs_ref_error call")
      assert(code:find("s = true", 1, true), "expected key side effect evaluation")
    end)

    it(
      "let r = delete super[key] (expression) evaluates key side effect then throws ReferenceError",
      function()
        local output = run_js([[
        let sideEffect = false;
        class C extends Object { m() { try { let r = delete super[(sideEffect = true, 'x')]; } catch(e) { console.log(e instanceof ReferenceError && sideEffect); } } }
        new C().m();
      ]])
        assert.are.equal("true\n", output)
      end
    )
  end)

  describe("ToPropertyKey deferred until after ToObject for delete (#957)", function()
    it(
      "delete null[key] where key.toString throws → ToObject TypeError wins (statement)",
      function()
        local output = run_js([[
        var key = {toString(){ throw new Error("key-err"); }};
        try { delete null[key]; } catch(e) { console.log(e.message); }
      ]])
        assert.are.equal("Cannot convert undefined or null to object\n", output)
      end
    )

    it(
      "delete undefined[key] where key.toString throws → ToObject TypeError wins (statement)",
      function()
        local output = run_js([[
        var key = {toString(){ throw new Error("key-err"); }};
        try { delete undefined[key]; } catch(e) { console.log(e.message); }
      ]])
        assert.are.equal("Cannot convert undefined or null to object\n", output)
      end
    )

    it(
      "delete null[key] where key.toString throws → ToObject TypeError wins (expression)",
      function()
        local output = run_js([[
        var key = {toString(){ throw new Error("key-err"); }};
        var r;
        try { r = delete null[key]; } catch(e) { console.log(e.message); }
      ]])
        assert.are.equal("Cannot convert undefined or null to object\n", output)
      end
    )

    it(
      "delete undefined[key] where key.toString throws → ToObject TypeError wins (expression)",
      function()
        local output = run_js([[
        var key = {toString(){ throw new Error("key-err"); }};
        var r;
        try { r = delete undefined[key]; } catch(e) { console.log(e.message); }
      ]])
        assert.are.equal("Cannot convert undefined or null to object\n", output)
      end
    )

    it("codegen: _ljs_index applied after _ljs_to_object in IIFE path", function()
      local code = expr_code("let r = delete obj[key]")
      assert(code:find("local _ljs_d", 1, true), "expected deferred local base temp")
      local _, _, to_obj_pos = code:find("_ljs_to_object(_ljs_d", 1, true)
      local _, _, idx_pos = code:find("_ljs_index(", 1, true)
      assert(to_obj_pos ~= nil, "expected _ljs_to_object")
      assert(idx_pos ~= nil, "expected _ljs_index")
      assert(to_obj_pos < idx_pos, "expected _ljs_to_object before _ljs_index")
    end)

    it("codegen: _ljs_index applied after _ljs_to_object in statement path", function()
      local code = transpile_ok("delete obj[key];")
      local _, _, to_obj_pos = code:find("_ljs_to_object(", 1, true)
      local _, _, idx_pos = code:find("_ljs_index(", 1, true)
      assert(to_obj_pos ~= nil, "expected _ljs_to_object")
      assert(idx_pos ~= nil, "expected _ljs_index")
      assert(to_obj_pos < idx_pos, "expected _ljs_to_object before _ljs_index")
    end)
  end)
end)
