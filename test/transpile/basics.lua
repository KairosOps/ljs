local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, expr_code, run_js, emit_ok = H.transpile_ok, H.expr_code, H.run_js, H.emit_ok

-- ============================================================================
-- Unit tests — literals
-- ============================================================================

it("NumberLiteral", function()
  assert.are.equal("local _ = 42", expr_code("42;"))
end)

it("NumberLiteral float", function()
  assert.are.equal("local _ = 3.14", expr_code("3.14;"))
end)

it("NumberLiteral hex 0xFF", function()
  assert.are.equal("local _ = 255", expr_code("0xFF;"))
end)

it("NumberLiteral hex 0x1a", function()
  assert.are.equal("local _ = 26", expr_code("0x1a;"))
end)

it("NumberLiteral hex 0X0F", function()
  assert.are.equal("local _ = 15", expr_code("0X0F;"))
end)

it("NumberLiteral hex in variable", function()
  assert.are.equal("local x = 255", expr_code("let x = 0xFF;"))
end)

it("StringLiteral", function()
  assert.are.equal('local _ = "hello"', expr_code('"hello";'))
end)

it("BooleanLiteral true", function()
  assert.are.equal("local _ = true", expr_code("true;"))
end)

it("BooleanLiteral false", function()
  assert.are.equal("local _ = false", expr_code("false;"))
end)

it("NullLiteral", function()
  assert.are.equal("local _ = _ljs_null", expr_code("null;"))
end)

it("UndefinedLiteral", function()
  assert.are.equal("local _ = _ljs_undefined", expr_code("undefined;"))
end)

-- ============================================================================
-- Unit tests — identifiers and declarations
-- ============================================================================

it("Identifier", function()
  assert.are.equal("local _ = x", expr_code("x;"))
end)

it("let with init", function()
  assert.are.equal("local x = 42", expr_code("let x = 42;"))
end)

it("let without init", function()
  assert.are.equal("local x = _ljs_undefined", expr_code("let x;"))
end)

it("const maps to local", function()
  assert.are.equal("local x = 1", expr_code("const x = 1;"))
end)

it("multiple declarators", function()
  local code = transpile_ok("let a = 1, b = 2;")
  assert(code:find("local a = 1\nlocal b = 2\n", 1, true), "expected local a = 1; local b = 2")
end)

-- ============================================================================
-- Unit tests — operators
-- ============================================================================

it("addition uses helper", function()
  local code = expr_code("1 + 2")
  assert.are.equal("_ljs_add(1, 2)", code)
end)

it("true + 1 coerces boolean to number", function()
  local output = run_js("console.log(true + 1);")
  assert.are.equal(2, tonumber(output:match("[%d.]+")))
end)

it("false + 1 coerces boolean to number", function()
  local output = run_js("console.log(false + 1);")
  assert.are.equal(1, tonumber(output:match("[%d.]+")))
end)

it("true + true is 2", function()
  local output = run_js("console.log(true + true);")
  assert.are.equal(2, tonumber(output:match("[%d.]+")))
end)

it("false + false is 0", function()
  local output = run_js("console.log(false + false);")
  assert.are.equal(0, tonumber(output:match("[%d.]+")))
end)

it("true - 1 coerces boolean to number", function()
  local output = run_js("console.log(true - 1);")
  assert.are.equal(0, tonumber(output:match("[%d.]+")))
end)

it("false * 5 coerces boolean to number", function()
  local output = run_js("console.log(false * 5);")
  assert.are.equal(0, tonumber(output:match("[%d.]+")))
end)

it("true * 3 coerces boolean to number", function()
  local output = run_js("console.log(true * 3);")
  assert.are.equal(3, tonumber(output:match("[%d.]+")))
end)

it("null - 1 coerces null to 0", function()
  local output = run_js("console.log(null - 1);")
  assert.are.equal(-1, tonumber(output:match("-?[%d.]+")))
end)

it("null * 3 coerces null to 0", function()
  local output = run_js("console.log(null * 3);")
  assert.are.equal(0, tonumber(output:match("[%d.]+")))
end)

it("null / 2 coerces null to 0", function()
  local output = run_js("console.log(null / 2);")
  assert.are.equal(0, tonumber(output:match("[%d.]+")))
end)

it("division uses helper", function()
  local code = expr_code("6 / 2")
  assert.are.equal("_ljs_div(6, 2)", code)
end)

it("modulo uses _ljs_to_number wrapped _ljs_mod", function()
  local code = expr_code("a % b")
  assert.are.equal("_ljs_mod(_ljs_to_number(a), _ljs_to_number(b))", code)
end)

it("subtraction uses helper", function()
  local code = expr_code("3 - 1")
  assert.are.equal("_ljs_sub(3, 1)", code)
end)

it("multiplication uses helper", function()
  local code = expr_code("3 * 2")
  assert.are.equal("_ljs_mul(3, 2)", code)
end)

it("strict equality", function()
  local code = expr_code("x === 1")
  assert.are.equal("local _ = _ljs_strict_eq(x, 1)", code)
end)

it("strict inequality", function()
  local code = expr_code("x !== 1")
  assert.are.equal("local _ = not _ljs_strict_eq(x, 1)", code)
end)

it("logical AND", function()
  local code = expr_code("a && b")
  assert.are.equal("(function() local _ljs_v = a; if _ljs_to_boolean(_ljs_v) then return b else return _ljs_v end end)()", code)
end)

it("logical OR", function()
  local code = expr_code("a || b")
  assert.are.equal("(function() local _ljs_v = a; if _ljs_to_boolean(_ljs_v) then return _ljs_v else return b end end)()", code)
end)

it("logical NOT", function()
  local code = expr_code("!x")
  assert.are.equal("local _ = not _ljs_to_boolean(x)", code)
end)

it("unary minus", function()
  local code = expr_code("-x")
  assert.are.equal("local _ = _ljs_neg(x)", code)
end)

it("unary minus -0 emits negative zero", function()
  assert.are.equal("local _ = (-1 / math.huge)", expr_code("-0;"))
end)

it("unary plus uses _ljs_to_number", function()
  local code = expr_code("+x")
  assert.are.equal("_ljs_to_number(x)", code)
end)

it("unary plus on string uses _ljs_to_number", function()
  local code = expr_code('+"5"')
  assert.are.equal('_ljs_to_number("5")', code)
end)

it("nested unary +!x uses _ljs_to_number", function()
  local code = expr_code("+!x")
  assert.are.equal("_ljs_to_number(not _ljs_to_boolean(x))", code)
end)

it("unary + in binary context uses _ljs_to_number", function()
  local code = expr_code("1 + +x")
  assert.are.equal("_ljs_add(1, _ljs_to_number(x))", code)
end)

-- ============================================================================
-- Unit tests — exponentiation (**)
-- ============================================================================

it("exponentiation ** uses helper", function()
  assert.are.equal("_ljs_pow(2, 3)", expr_code("2 ** 3"))
end)

it("exponentiation **= desugars with helper", function()
  assert.are.equal("x = _ljs_pow(x, 2)", expr_code("x **= 2"))
end)

it("exponentiation **= on member expression", function()
  local code = expr_code("obj.x **= 2")
  assert(code:find("_ljs_pow"), "expected _ljs_pow helper")
  assert(code:find("_ljs_to_object"), "expected _ljs_to_object")
  local output = run_js("var obj = {x: 3}; obj.x **= 2; console.log(obj.x);")
  assert.are.equal("9\n", output)
end)

it("exponentiation **= on computed member", function()
  local code = expr_code("arr[0] **= 2")
  assert(code:find("_ljs_pow"), "expected _ljs_pow helper")
  assert(code:find("_ljs_to_object"), "expected _ljs_to_object")
  local output = run_js("var arr = [3]; arr[0] **= 2; console.log(arr[0]);")
  assert.are.equal("9\n", output)
end)

it("exponentiation chained right-assoc uses helper", function()
  assert.are.equal("_ljs_pow(2, _ljs_pow(3, 4))", expr_code("2 ** 3 ** 4"))
end)

it("exponentiation ** helper emitted", function()
  local code = emit_ok("let x = 2 ** 3;")
  assert(code:find("_ljs_pow"), "expected _ljs_pow helper")
end)

-- ============================================================================
-- Integration tests — exponentiation (**)
-- ============================================================================

it("2 ** 3 = 8", function()
  local output = run_js("console.log(2 ** 3);")
  assert.are.equal(8, tonumber(output:match("[%d.]+")))
end)

it("2 ** 0.5 ≈ sqrt(2)", function()
  local output = run_js("console.log(2 ** 0.5);")
  local val = tonumber(output:match("[%d.]+"))
  assert(val and math.abs(val - 1.4142135623731) < 1e-6, "expected sqrt(2), got " .. tostring(val))
end)

it("2 ** 3 ** 2 = 512 (right-assoc)", function()
  local output = run_js("console.log(2 ** 3 ** 2);")
  assert.are.equal(512, tonumber(output:match("[%d.]+")))
end)

it("**= compound assignment", function()
  local output = run_js([[
    let x = 2;
    x **= 3;
    console.log(x);
  ]])
  assert.are.equal(8, tonumber(output:match("[%d.]+")))
end)

it("2 ** -1 = 0.5", function()
  local output = run_js("console.log(2 ** -1);")
  local val = tonumber(output:match("[%d.]+"))
  assert(val and math.abs(val - 0.5) < 1e-6, "expected 0.5, got " .. tostring(val))
end)

it("exponentiation with multiplication", function()
  local output = run_js("console.log(2 * 3 ** 2);")
  assert.are.equal(18, tonumber(output:match("[%d.]+")))
end)

it("exponentiation in function body", function()
  local output = run_js([[
    function power(base, exp) {
      return base ** exp;
    }
    console.log(power(2, 10));
  ]])
  assert.are.equal(1024, tonumber(output:match("[%d.]+")))
end)

-- ============================================================================
-- Integration tests — exponentiation ±1^±Infinity and NaN edge cases (#102)
-- Per ECMA-262 §6.1.6.1.3 Number::exponentiate steps 9.2, 10.2
-- ============================================================================

it("1 ** Infinity = NaN", function()
  local output = run_js("console.log(1 ** Infinity);")
  assert.are.equal("NaN", output:match("%S+"))
end)

it("1 ** -Infinity = NaN", function()
  local output = run_js("console.log(1 ** -Infinity);")
  assert.are.equal("NaN", output:match("%S+"))
end)

it("(-1) ** Infinity = NaN", function()
  local output = run_js("console.log((-1) ** Infinity);")
  assert.are.equal("NaN", output:match("%S+"))
end)

it("(-1) ** -Infinity = NaN", function()
  local output = run_js("console.log((-1) ** -Infinity);")
  assert.are.equal("NaN", output:match("%S+"))
end)

it("1 ** NaN = NaN", function()
  local output = run_js("console.log(1 ** NaN);")
  assert.are.equal("NaN", output:match("%S+"))
end)

it("regression: 2 ** 3 still = 8 after NaN edge-case fix", function()
  local output = run_js("console.log(2 ** 3);")
  assert.are.equal(8, tonumber(output:match("[%d.]+")))
end)

-- ============================================================================
-- Unit tests — compound operators (+= etc.)
-- ============================================================================

it("comparison operators use helpers", function()
  assert.are.equal("_ljs_lt(a, b)", expr_code("a < b"))
  assert.are.equal("_ljs_gt(a, b)", expr_code("a > b"))
  assert.are.equal("_ljs_le(a, b)", expr_code("a <= b"))
  assert.are.equal("_ljs_ge(a, b)", expr_code("a >= b"))
end)

it("addition emits helper definition", function()
  local code = transpile_ok("let x = 1 + 2;")
  assert(code:find("_ljs_add"), "expected _ljs_add helper in output")
end)

it("compound += desugars with _ljs_add", function()
  assert.are.equal("x = _ljs_add(x, 1)", expr_code("x += 1"))
end)

it("compound -= desugars with helper", function()
  assert.are.equal("x = _ljs_sub(x, 1)", expr_code("x -= 1"))
end)

it("compound *= desugars with helper", function()
  assert.are.equal("x = _ljs_mul(x, 2)", expr_code("x *= 2"))
end)

it("compound /= desugars with helper", function()
  assert.are.equal("x = _ljs_div(x, 2)", expr_code("x /= 2"))
end)

it("compound %= desugars with ToNumber", function()
  assert.are.equal("x = _ljs_mod(_ljs_to_number(x), _ljs_to_number(2))", expr_code("x %= 2"))
end)

it("compound += on member expression", function()
  local code = expr_code("obj.x += 1")
  assert(code:find("_ljs_add"), "expected _ljs_add helper")
  assert(code:find("_ljs_to_object"), "expected _ljs_to_object")
  local output = run_js("var obj = {x: 1}; obj.x += 1; console.log(obj.x);")
  assert.are.equal("2\n", output)
end)

it("compound += with string concatenation", function()
  assert.are.equal('x = _ljs_add(x, "hello")', expr_code('x += "hello"'))
end)

it("compound += emits _ljs_add helper definition", function()
  local code = transpile_ok("x += 1;")
  assert(code:find("_ljs_add"), "expected _ljs_add helper in output")
end)

-- ============================================================================
-- Integration tests — relational operators (< > <= >=) with coercion (#100)
-- Per ECMAScript Abstract Relational Comparison (§7.2.15)
-- ============================================================================

it("null < 1 coerces null to 0 → true", function()
  local output = run_js("console.log(null < 1);")
  assert.are.equal("true", output:match("%S+"))
end)

it("true < 2 coerces true to 1 → true", function()
  local output = run_js("console.log(true < 2);")
  assert.are.equal("true", output:match("%S+"))
end)

it("false >= 0 coerces false to 0 → true", function()
  local output = run_js("console.log(false >= 0);")
  assert.are.equal("true", output:match("%S+"))
end)

it("undefined < 1 → false (NaN)", function()
  local output = run_js("console.log(undefined < 1);")
  assert.are.equal("false", output:match("%S+"))
end)

it("NaN < 1 → false", function()
  local output = run_js("console.log(NaN < 1);")
  assert.are.equal("false", output:match("%S+"))
end)

it('"10" > 9 coerces string to number → true', function()
  local output = run_js('console.log("10" > 9);')
  assert.are.equal("true", output:match("%S+"))
end)

it('"abc" < 1 → false (NaN)', function()
  local output = run_js('console.log("abc" < 1);')
  assert.are.equal("false", output:match("%S+"))
end)

it('"b" > "a" → true (lexicographic)', function()
  local output = run_js('console.log("b" > "a");')
  assert.are.equal("true", output:match("%S+"))
end)

it("true > null coerces to 1 > 0 → true", function()
  local output = run_js("console.log(true > null);")
  assert.are.equal("true", output:match("%S+"))
end)

it("function without return yields undefined", function()
  local output = run_js("console.log((function() {})());")
  assert.are.equal("undefined", output:match("%S+"))
end)

it("arrow function without return yields undefined", function()
  local output = run_js([[
    var f = () => {};
    console.log(f());
  ]])
  assert.are.equal("undefined", output:match("%S+"))
end)

it("function with explicit return still works after implicit undefined fix", function()
  local output = run_js("console.log((function() { return 42; })());")
  assert.are.equal("42", output:match("%S+"))
end)

it("bare return still yields undefined", function()
  local output = run_js("console.log((function() { return; })());")
  assert.are.equal("undefined", output:match("%S+"))
end)

-- ============================================================================
-- Block-scoped let (#283)
-- ============================================================================

it("block-scoped let does not leak to outer scope (#283)", function()
  local output = run_js([[
    let x = 1;
    {
      let x = 2;
    }
    console.log(x);
  ]])
  assert.are.equal("1", output:match("%S+"))
end)

it("block-scoped let unit: standalone block wraps in do...end (#283)", function()
  local code = transpile_ok([[
    let x = 1;
    {
      let x = 2;
    }
  ]])
  assert(code:find("do\n", 1, true), "expected do block in output")
  assert(code:find("end\n", 1, true), "expected end block in output")
end)

-- ============================================================================
-- Chained assignment (#291)
-- Per ECMA-262 §13.15: assignment is right-associative and returns the value
-- ============================================================================

it("chained assignment a = b = 5 (#291)", function()
  local output = run_js([[
    let a, b;
    a = b = 5;
    console.log(a, b);
  ]])
  assert.are.equal("5", output:match("%S+"))
end)

it("chained assignment returns value (#291)", function()
  local output = run_js([[
    let a, b;
    let c = (a = b = 42);
    console.log(a, b, c);
  ]])
  assert.are.equal("42", output:match("^%S+"))
end)

-- ============================================================================
-- Chained compound assignment (#342)
-- Per ECMA-262 §13.15: = evaluates RHS then PutValue; RHS compound returns value
-- ============================================================================

it("chained compound assignment a = b += 5 (#342)", function()
  local output = run_js([[
    let a, b;
    a = b += 5;
    console.log(a, b);
  ]])
  assert.are.equal("NaN", output:match("^%S+"))
end)

it("chained compound assignment returns value (#342)", function()
  local output = run_js([[
    let a, b;
    let c = (a = b += 5);
    console.log(a, b, c);
  ]])
  assert.are.equal("NaN", output:match("^%S+"))
end)

it("chained compound assignment with %=", function()
  local output = run_js([[
    let a, b;
    b = 10;
    a = b %= 3;
    console.log(a, b);
  ]])
  assert.are.equal("1", output:match("^%S+"))
end)

it("chained compound eval order: outer member before inner member (#389)", function()
  local output = run_js([[
    let order = [];
    function get(label) { order.push(label); return { x: 10 }; }
    get("first").x = get("second").x += 5;
    console.log(order[0] + "," + order[1]);
  ]])
  assert.are.equal("first,second", output:match("^%S+"))
end)

it("chained compound eval order: ident outer, member inner (#389)", function()
  local output = run_js([[
    let order = [];
    function get(label) { order.push(label); return { x: 10 }; }
    let a;
    a = get("only").x += 5;
    console.log(order[0]);
  ]])
  assert.are.equal("only", output:match("^%S+"))
end)

-- ============================================================================
-- = chain eval order (#400)
-- Per ECMA-262 §13.15.2: evaluate LHS refs left-to-right before RHS value
-- ============================================================================

it("= chain eval order: member targets before RHS value (#400)", function()
  local output = run_js([[
    let order = [];
    function get(label) { order.push(label); return { x: 0 }; }
    function val(label) { order.push(label); return 5; }
    get("A").x = get("B").x = val("C");
    console.log(order[0] + "," + order[1] + "," + order[2]);
  ]])
  assert.are.equal("A,B,C", output:match("^%S+"))
end)

it("= chain eval order: member targets with compound tail (#400)", function()
  local output = run_js([[
    let order = [];
    function get(label) { order.push(label); return { x: 0 }; }
    get("A").x = get("B").x = get("C").x += 5;
    console.log(order[0] + "," + order[1] + "," + order[2]);
  ]])
  assert.are.equal("A,B,C", output:match("^%S+"))
end)

it("= chain eval order: mixed ident and member (#400)", function()
  local output = run_js([[
    let order = [];
    function get(label) { order.push(label); return { x: 0 }; }
    function val(label) { order.push(label); return 5; }
    let a;
    a = get("B").x = val("C");
    console.log(order[0] + "," + order[1]);
  ]])
  assert.are.equal("B,C", output:match("^%S+"))
end)

it("= chain eval order: three member targets with plain RHS (#400)", function()
  local output = run_js([[
    let order = [];
    function get(label) { order.push(label); return { x: 0 }; }
    function val(label) { order.push(label); return 5; }
    get("A").x = get("B").x = get("C").x = val("D");
    console.log(order[0] + "," + order[1] + "," + order[2] + "," + order[3]);
  ]])
  assert.are.equal("A,B,C,D", output:match("^%S+"))
end)

it("$ variable declaration produces valid Lua", function()
  assert.are.equal("local _0024_x = 1", expr_code("let $x = 1;"))
end)

it("$ identifier in expression", function()
  assert.are.equal("local _ = _0024_x", expr_code("$x;"))
end)

it("$$ variable declaration", function()
  assert.are.equal("local _0024__0024_ = 2", expr_code("let $$ = 2;"))
end)

it("$ suffix variable", function()
  assert.are.equal("local x_0024_ = 3", expr_code("let x$ = 3;"))
end)

it("$ variable assignment", function()
  local output = run_js([[
    let $x = 10;
    $x = $x + 5;
    console.log($x);
  ]])
  assert.are.equal("15", output:match("^%S+"))
end)

it("$DONOTEVALUATE tokenizes as identifier", function()
  local output = run_js([[
    let $DONOTEVALUATE = true;
    console.log($DONOTEVALUATE);
  ]])
  assert.are.equal("true", output:match("^%S+"))
end)

it("$ chain assignment $x = $y = 5", function()
  local output = run_js([[
    let $x, $y;
    $x = $y = 5;
    console.log($x, $y);
  ]])
  assert.are.equal("5", output:match("^%S+"))
end)

it("$ compound-in-chain $y = $x += 5", function()
  local output = run_js([[
    let $x = 10, $y;
    $y = $x += 5;
    console.log($y, $x);
  ]])
  assert.are.equal("15", output:match("^%S+"))
end)

-- ============================================================================
-- Computed member key eval order (#403)
-- Per ECMA-262 §13.15.2: key expression evaluated during LHS eval, not PutValue
-- ============================================================================

it("computed key eval order: key before RHS in = chain (#403)", function()
  local output = run_js([[
    let order = [];
    function getObj(label) { order.push(label); return {}; }
    function getKey(label) { order.push(label); return "x"; }
    getObj("A")[getKey("K")] = getObj("B").y = 5;
    console.log(order[0] + "," + order[1] + "," + order[2]);
  ]])
  assert.are.equal("A,K,B", output:match("^%S+"))
end)

it("computed key eval order: both sides computed in = chain (#403)", function()
  local output = run_js([[
    let order = [];
    function getObj(label) { order.push(label); return {}; }
    function getKey(label) { order.push(label); return "x"; }
    getObj("A")[getKey("K1")] = getObj("B")[getKey("K2")] = 5;
    console.log(order[0] + "," + order[1] + "," + order[2] + "," + order[3]);
  ]])
  assert.are.equal("A,K1,B,K2", output:match("^%S+"))
end)

it("computed key eval order: compound chain with computed keys (#403)", function()
  local output = run_js([[
    let order = [];
    function getObj(label) { order.push(label); return { x: 10 }; }
    function getKey(label) { order.push(label); return "x"; }
    getObj("A")[getKey("K1")] = getObj("B")[getKey("K2")] += 5;
    console.log(order[0] + "," + order[1] + "," + order[2] + "," + order[3]);
  ]])
  assert.are.equal("A,K1,B,K2", output:match("^%S+"))
end)
