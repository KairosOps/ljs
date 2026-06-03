local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local expr_code, run_js = H.expr_code, H.run_js

-- ============================================================================
-- Unit tests — 'in' operator transpilation
-- ============================================================================

test('"x" in obj transpiles to _ljs_has_property', function()
  assert_eq(expr_code('"x" in obj'), 'local _ = _ljs_has_property(obj, "x")')
end)

test("0 in arr transpiles to _ljs_has_property with +1 offset", function()
  assert_eq(expr_code("0 in arr"), "local _ = _ljs_has_property(arr, (0) + 1)")
end)

test("n in arr transpiles to _ljs_has_property with _ljs_index", function()
  assert_eq(expr_code("n in arr"), "local _ = _ljs_has_property(arr, _ljs_index(n))")
end)

test('"x" in obj.prop transpiles to _ljs_has_property', function()
  assert_eq(
    expr_code('"x" in obj.prop'),
    'local _ = _ljs_has_property(_ljs_to_object(obj).prop, "x")'
  )
end)

test("key in obj transpiles to _ljs_has_property with _ljs_index", function()
  assert_eq(expr_code("key in obj"), "local _ = _ljs_has_property(obj, _ljs_index(key))")
end)

-- ============================================================================
-- Runtime fix: string variable keys must not get +1 (#292, #340)
-- ============================================================================

test("string variable key in obj works (#340)", function()
  local out = run_js([[
    let k = "x";
    let o = {x: 1};
    console.log(k in o);
  ]])
  assert_eq(out, "true\n")
end)

test("number variable key in arr works (#340)", function()
  local out = run_js([[
    let n = 0;
    console.log(n in [10, 20]);
  ]])
  assert_eq(out, "true\n")
end)

-- ============================================================================
-- Integration tests — runtime behavior
-- ============================================================================

test('"x" in {x: 1} is true', function()
  local out = run_js('console.log("x" in {x: 1});')
  assert_eq(out, "true\n")
end)

test('"y" in {x: 1} is false', function()
  local out = run_js('console.log("y" in {x: 1});')
  assert_eq(out, "false\n")
end)

test("0 in [1, 2, 3] is true", function()
  local out = run_js("console.log(0 in [1, 2, 3]);")
  assert_eq(out, "true\n")
end)

test("3 in [1, 2, 3] is false", function()
  local out = run_js("console.log(3 in [1, 2, 3]);")
  assert_eq(out, "false\n")
end)

test('"x" in obj && "y" in obj works', function()
  local out = run_js('console.log("x" in {x: 1} && "y" in {x: 1, y: 2});')
  assert_eq(out, "true\n")
end)

test('"x" in obj || "y" in obj works', function()
  local out = run_js('console.log("x" in {x: 1} || "z" in {x: 1});')
  assert_eq(out, "true\n")
end)

test("in operator in if condition", function()
  local out = run_js([[
    let r = "no";
    if ("x" in {x: 1}) { r = "yes"; }
    console.log(r);
  ]])
  assert_eq(out, "yes\n")
end)

test("in operator in ternary", function()
  local out = run_js('console.log("x" in {x: 1} ? "yes" : "no");')
  assert_eq(out, "yes\n")
end)

test("in operator in variable init", function()
  local out = run_js([[
    let has = "x" in {x: 1};
    console.log(has);
  ]])
  assert_eq(out, "true\n")
end)

test("negated in operator", function()
  local out = run_js('console.log(!("x" in {x: 1}));')
  assert_eq(out, "false\n")
end)

test("for...in loop still works alongside in operator", function()
  local out = run_js([[
    let count = 0;
    for (let k in {a: 1, b: 2}) { count = count + 1; }
    console.log(count);
  ]])
  assert_eq(out, "2\n")
end)

-- ============================================================================
-- TypeError for non-object RHS (#598)
-- ============================================================================

test('"x" in 5 throws TypeError (#598)', function()
  local out = run_js([[
    try { console.log("x" in 5); console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert_eq(out, "caught\n")
end)

test('"x" in true throws TypeError (#598)', function()
  local out = run_js([[
    try { console.log("x" in true); console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert_eq(out, "caught\n")
end)

test('"x" in "hello" throws TypeError (#598)', function()
  local out = run_js([[
    try { console.log("x" in "hello"); console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert_eq(out, "caught\n")
end)

test('"x" in undefined throws TypeError (#598)', function()
  local out = run_js([[
    try { console.log("x" in undefined); console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert_eq(out, "caught\n")
end)

test('"x" in null throws TypeError (#598)', function()
  local out = run_js([[
    try { console.log("x" in null); console.log("no error"); }
    catch(e) { console.log("caught"); }
  ]])
  assert_eq(out, "caught\n")
end)
