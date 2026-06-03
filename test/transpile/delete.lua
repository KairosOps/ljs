local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, expr_code, emit_ok, run_js = H.transpile_ok, H.expr_code, H.emit_ok, H.run_js

-- ============================================================================
-- Unit tests — delete expression
-- ============================================================================

test("delete obj.prop (statement)", function()
  local code = transpile_ok("delete obj.prop;")
  assert(
    code:find('_ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
    "expected _ljs_delete call"
  )
end)

test("delete obj[key] (statement)", function()
  local code = transpile_ok("delete obj[key];")
  assert(
    code:find("_ljs_delete(_ljs_to_object(obj), _ljs_index(key))", 1, true),
    "expected _ljs_delete call"
  )
end)

test("delete obj['str'] (statement, string computed)", function()
  local code = transpile_ok('delete obj["str"];')
  assert(code:find('_ljs_delete(_ljs_to_object(obj), "str")', 1, true), "expected _ljs_delete call")
end)

test("delete arr[0] (statement, numeric index)", function()
  local code = transpile_ok("delete arr[0];")
  assert(
    code:find("_ljs_delete(_ljs_to_object(arr), (0) + 1)", 1, true),
    "expected _ljs_delete call"
  )
end)

test("delete a.b.c (nested member)", function()
  local code = transpile_ok("delete a.b.c;")
  assert(
    code:find('_ljs_delete(_ljs_to_object(_ljs_to_object(a).b), "c")', 1, true),
    "expected _ljs_delete call"
  )
end)

test("delete getObj().prop (call result member)", function()
  local code = transpile_ok("delete getObj().prop;")
  assert(
    code:find('_ljs_delete(_ljs_to_object(_ljs_call(getObj)), "prop")', 1, true),
    "expected _ljs_delete with _ljs_call"
  )
  assert(code:find("local function _ljs_call"), "expected _ljs_call helper")
end)

test("delete x (identifier, statement — emits nothing)", function()
  local code = emit_ok("delete x;")
  assert(not code:find("_ljs_delete"), "expected no _ljs_delete for identifier delete")
end)

test("delete 42 (literal, statement — emits nothing)", function()
  local code = emit_ok("delete 42;")
  assert(not code:find("_ljs_delete"), "expected no _ljs_delete for literal delete")
end)

test("delete null (null, statement — emits nothing)", function()
  local code = emit_ok("delete null;")
  assert(not code:find("_ljs_delete"), "expected no _ljs_delete for null delete")
end)

test("delete f() (call, statement — emits nothing)", function()
  local code = transpile_ok("delete f();")
  assert(code:find("local function _ljs_call"), "expected _ljs_call helper")
  local ecode = emit_ok("delete f();")
  assert(not ecode:find("_ljs_delete"), "expected no _ljs_delete for call delete")
end)

test("let r = delete obj.prop (expression context)", function()
  local code = expr_code("let r = delete obj.prop")
  assert_eq(code, 'local r = _ljs_delete(_ljs_to_object(obj), "prop")')
end)

test("let r = delete obj[key] (expression, computed)", function()
  local code = expr_code("let r = delete obj[key]")
  assert_eq(code, "local r = _ljs_delete(_ljs_to_object(obj), _ljs_index(key))")
end)

test("let r = delete arr[0] (expression, numeric)", function()
  local code = expr_code("let r = delete arr[0]")
  assert_eq(code, "local r = _ljs_delete(_ljs_to_object(arr), (0) + 1)")
end)

test("let r = delete x (expression, identifier — true)", function()
  local code = expr_code("let r = delete x")
  assert_eq(code, "local r = true")
end)

test("let r = delete 42 (expression, literal — true)", function()
  local code = expr_code("let r = delete 42")
  assert_eq(code, "local r = true")
end)

test("let r = delete null (expression, null — true)", function()
  local code = expr_code("let r = delete null")
  assert_eq(code, "local r = true")
end)

test("result = delete obj.prop (assignment RHS)", function()
  local code = expr_code("result = delete obj.prop")
  assert_eq(code, 'result = _ljs_delete(_ljs_to_object(obj), "prop")')
end)

test("x += delete y (compound assignment RHS)", function()
  local code = expr_code("x += delete y")
  assert_eq(code, "x = _ljs_add(x, true)")
end)

test("delete in binary: delete obj.prop + 1", function()
  local code = expr_code("delete obj.prop + 1")
  assert_eq(code, '_ljs_add(_ljs_delete(_ljs_to_object(obj), "prop"), 1)')
end)

test("delete in binary: delete obj.prop === true", function()
  local code = expr_code("delete obj.prop === true")
  assert_eq(code, 'local _ = _ljs_strict_eq(_ljs_delete(_ljs_to_object(obj), "prop"), true)')
end)

test("delete in logical: delete x && delete y", function()
  local code = expr_code("delete x && delete y")
  assert_eq(
    code,
    "(function() local _ljs_v = true; if _ljs_to_boolean(_ljs_v) then return true else return _ljs_v end end)()"
  )
end)

test("delete in logical: delete obj.prop || delete y", function()
  local code = expr_code("delete obj.prop || delete y")
  assert_eq(
    code,
    '(function() local _ljs_v = _ljs_delete(_ljs_to_object(obj), "prop"); if _ljs_to_boolean(_ljs_v) then return _ljs_v else return true end end)()'
  )
end)

test("delete in ternary: delete obj.prop ? 1 : 0", function()
  assert_eq(
    expr_code("let r = delete obj.prop ? 1 : 0;"),
    'local r = (function() if _ljs_to_boolean(_ljs_delete(_ljs_to_object(obj), "prop")) then return 1 else return 0 end end)()'
  )
end)

test("delete in ternary: flag ? delete obj.prop : delete y", function()
  assert_eq(
    expr_code("let r = flag ? delete obj.prop : delete y;"),
    'local r = (function() if _ljs_to_boolean(flag) then return _ljs_delete(_ljs_to_object(obj), "prop") else return true end end)()'
  )
end)

test("delete in if condition", function()
  local code = transpile_ok("if (delete obj.prop) { x; }")
  assert(
    code:find('if _ljs_to_boolean(_ljs_delete(_ljs_to_object(obj), "prop")) then', 1, true),
    "expected if with _ljs_delete"
  )
end)

test("delete in while condition", function()
  local code = transpile_ok("while (delete obj.prop) { x; }")
  assert(
    code:find('while _ljs_to_boolean(_ljs_delete(_ljs_to_object(obj), "prop")) do', 1, true),
    "expected while with _ljs_delete"
  )
end)

test("delete in return statement", function()
  local code = transpile_ok("function f() { return delete obj.prop; }")
  assert(
    code:find('return _ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
    "expected return with _ljs_delete"
  )
end)

test("delete in throw statement", function()
  local code = transpile_ok("throw delete obj.prop;")
  assert(
    code:find('error(_ljs_delete(_ljs_to_object(obj), "prop"), 0)', 1, true),
    "expected error with _ljs_delete"
  )
end)

test("delete in array element", function()
  local code = expr_code("[delete obj.prop]")
  assert_eq(code, '_ljs_arr_lit(_ljs_delete(_ljs_to_object(obj), "prop"))')
end)

test("delete in object value", function()
  local code = expr_code("({a: delete obj.prop})")
  assert_eq(code, '_ljs_object({a = _ljs_delete(_ljs_to_object(obj), "prop")})')
end)

test("!delete x (unary NOT of delete)", function()
  local code = expr_code("!delete x")
  assert_eq(code, "local _ = not _ljs_to_boolean(true)")
end)

test("delete !x (delete of unary NOT)", function()
  local code = emit_ok("delete !x;")
  assert(not code:find("_ljs_delete"), "expected no _ljs_delete for unary NOT delete")
end)

test("delete --x (delete of prefix decrement — statement, emits nothing)", function()
  local code = emit_ok("delete --x;")
  assert(not code:find("_ljs_delete"), "expected no _ljs_delete for prefix decrement delete")
end)

test("delete delete x (double delete, statement — emits nothing)", function()
  local code = emit_ok("delete delete x;")
  assert(not code:find("_ljs_delete"), "expected no _ljs_delete for double delete")
end)

test("let r = delete delete obj.prop (double delete, expression)", function()
  local code = expr_code("let r = delete delete obj.prop")
  assert_eq(code, "local r = true")
end)

test("multiple delete member statements", function()
  local code = transpile_ok("delete obj.a; delete obj.b;")
  assert(code:find('_ljs_delete(_ljs_to_object(obj), "a")', 1, true), "expected _ljs_delete obj.a")
  assert(code:find('_ljs_delete(_ljs_to_object(obj), "b")', 1, true), "expected _ljs_delete obj.b")
end)

test("delete member in for loop init", function()
  local code = transpile_ok("for (delete obj.prop; x; y) {}")
  assert(
    code:find('_ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
    "expected _ljs_delete in init"
  )
  assert(code:find("while _ljs_to_boolean(x) do", 1, true), "expected while")
end)

test("delete member in do-while body", function()
  local code = transpile_ok("do { delete obj.prop; } while (x);")
  assert(
    code:find('_ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
    "expected _ljs_delete in body"
  )
  assert(code:find("until not _ljs_to_boolean(x)", 1, true), "expected until")
end)

test("delete member in switch case", function()
  local code = transpile_ok("switch (x) { case 1: delete obj.prop; }")
  assert(
    code:find('_ljs_delete(_ljs_to_object(obj), "prop")', 1, true),
    "expected _ljs_delete in case"
  )
  assert(code:find("_ljs_sw == 1", 1, true), "expected case comparison")
end)

test("let r = delete undefined (non-configurable global)", function()
  assert_eq(expr_code("let r = delete undefined"), "local r = false")
end)

test("let r = delete NaN (non-configurable global)", function()
  assert_eq(expr_code("let r = delete NaN"), "local r = false")
end)

test("let r = delete Infinity (non-configurable global)", function()
  assert_eq(expr_code("let r = delete Infinity"), "local r = false")
end)

test("let r = delete declared_var (declared identifier)", function()
  assert_eq(expr_code("let x; let r = delete x"), "local r = false")
end)

test("delete delete undefined (double delete — inner false, outer true)", function()
  assert_eq(expr_code("let r = delete delete undefined"), "local r = true")
end)

test("let r = delete undeclaredVar (undeclared identifier — true)", function()
  assert_eq(expr_code("let r = delete undeclaredVar"), "local r = true")
end)

test("delete string index wraps in _ljs_to_object", function()
  local code = transpile_ok('delete "test"[0];')
  assert(
    code:find('_ljs_delete(_ljs_to_object("test"),', 1, true),
    "expected _ljs_to_object wrapper"
  )
end)

test("delete number property wraps in _ljs_to_object", function()
  local code = expr_code("let r = delete (42).x")
  assert_eq(code, 'local r = _ljs_delete(_ljs_to_object(42), "x")')
end)

test("delete boolean property wraps in _ljs_to_object", function()
  local code = transpile_ok("delete true.toString;")
  assert(code:find("_ljs_delete(_ljs_to_object(true),", 1, true), "expected _ljs_to_object wrapper")
end)

test("delete arguments returns false (non-strict, no params)", function()
  assert_eq(run_js("(function(){ console.log(delete arguments); })()"), "false\n")
end)

test("delete arguments returns false (non-strict, with params)", function()
  assert_eq(run_js("(function(x){ console.log(delete arguments); })(1)"), "false\n")
end)

test("delete arguments[0] returns true (member expression)", function()
  assert_eq(run_js("(function(x){ console.log(delete arguments[0]); })(1)"), "true\n")
end)

test("delete arguments.callee returns true (member expression)", function()
  assert_eq(run_js("(function(){ console.log(delete arguments.callee); })()"), "true\n")
end)

test("delete arguments.length returns true (member expression)", function()
  assert_eq(run_js("(function(){ console.log(delete arguments.length); })()"), "true\n")
end)
