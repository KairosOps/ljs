local H = require("test.helpers.transpile")
local transpile_ok, emit_ok, run_js = H.transpile_ok, H.emit_ok, H.run_js

describe("Unit tests — functions", function()
  it("function declaration", function()
    local code = transpile_ok("function foo(a, b) { return a; }")
    assert(
      code:find("local foo\nfoo = _ljs_ctor(function(_ljs_this, a, b)", 1, true),
      "expected two-step _ljs_ctor wrapping foo"
    )
    assert(
      not code:find("_ljs_arrow_this = _ljs_bind_this", 1, true),
      "expected no _ljs_arrow_this when this is unused"
    )
    assert(code:find("return a", 1, true), "expected return a")
  end)

  it("arrow function in variable", function()
    local code = transpile_ok("const f = (x) => { return x; };")
    assert(
      code:find("local f\nf = _ljs_arrow_fn(function(_ljs_this, x)", 1, true),
      "expected _ljs_arrow_fn wrapped arrow"
    )
    assert(
      not code:find("local _ljs_arrow_this = _ljs_arrow_this", 1, true),
      "expected no _ljs_arrow_this when this is unused"
    )
  end)

  it("arrow expression body", function()
    local code = transpile_ok("const f = (x) => x + 1;")
    assert(code:find("local f\nf = _ljs_arrow_fn(", 1, true), "expected _ljs_arrow_fn wrapping")
  end)
end)

describe("Unit tests — control flow", function()
  it("if statement", function()
    local code = transpile_ok("if (x) { y; }")
    assert(
      code:find("if _ljs_to_boolean(x) then\n  local _ = y\nend\n", 1, true),
      "expected if x then local _ = y end"
    )
  end)

  it("if/else", function()
    local code = transpile_ok("if (x) { a; } else { b; }")
    assert(
      code:find("if _ljs_to_boolean(x) then\n  local _ = a\nelse\n  local _ = b\nend\n", 1, true),
      "expected if/else"
    )
  end)

  it("else if flattens to elseif", function()
    local code = transpile_ok("if (x) { a; } else if (y) { b; }")
    assert(
      code:find(
        "if _ljs_to_boolean(x) then\n  local _ = a\nelseif _ljs_to_boolean(y) then\n  local _ = b\nend\n",
        1,
        true
      ),
      "expected elseif"
    )
  end)

  it("nested else-if chain from blocks", function()
    local code = transpile_ok("if (a) { 1; } else { if (b) { 2; } else { 3; } }")
    assert(
      code:find(
        "if _ljs_to_boolean(a) then\n  local _ = 1\nelseif _ljs_to_boolean(b) then\n  local _ = 2\nelse\n  local _ = 3\nend\n",
        1,
        true
      ),
      "expected nested elseif"
    )
  end)

  it("while loop", function()
    local code = transpile_ok("while (x) { y; }")
    assert(
      code:find("while _ljs_to_boolean(x) do\n  local _ = y\nend\n", 1, true),
      "expected while x do local _ = y end"
    )
  end)

  it("for...of", function()
    local code = transpile_ok("for (const x of arr) { console.log(x); }")
    assert(code:find("for _ljs_d"), "expected numeric for loop")
    assert(code:find("%.length"), "expected .length bound")
  end)

  it("for...of wraps iterable with _ljs_iter_string", function()
    local code = emit_ok("for (const x of arr) { x; }")
    assert(code:find("_ljs_iter_string"), "expected _ljs_iter_string wrapping of iterable")
  end)

  it("for...of on string iterates characters", function()
    local out = run_js([[
    let r = "";
    for (let c of "abc") { r += c; }
    console.log(r);
  ]])
    assert.are.equal("abc\n", out)
  end)

  it("for...of on multi-byte UTF-8 string iterates code points", function()
    local out = run_js(
      'let n = 0; for (let c of "caf' .. string.char(195, 169) .. '") { n++; } console.log(n);'
    )
    assert.are.equal("4\n", out)
  end)

  it("for...of on emoji string iterates code points", function()
    local out = run_js(
      'let n = 0; for (let c of "'
        .. string.char(240, 159, 152, 128)
        .. '") { n++; } console.log(n);'
    )
    assert.are.equal("1\n", out)
  end)

  it("for...of on mixed ASCII/multi-byte/emoji iterates code points", function()
    local out = run_js(
      'let r = ""; for (let c of "a'
        .. string.char(195, 169) -- é (2-byte)
        .. string.char(240, 159, 152, 128) -- 😀 (4-byte)
        .. 'b") { r += c + " "; } console.log(r);'
    )
    assert.are.equal(
      "a " .. string.char(195, 169) .. " " .. string.char(240, 159, 152, 128) .. " b \n",
      out
    )
  end)
end)

describe("for...in transpile tests", function()
  it("for...in with let transpiles to _ljs_for_in_keys", function()
    local code = transpile_ok("for (let key in obj) { console.log(key); }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for...in with const transpiles to _ljs_for_in_keys", function()
    local code = transpile_ok("for (const k in obj) { k; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for...in with expression left transpiles to _ljs_for_in_keys (no local)", function()
    local code = transpile_ok("for (key in obj) { key; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for...in with object literal right transpiles correctly", function()
    local code = transpile_ok("for (let k in {a: 1}) { k; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
    assert(code:find("{a = 1}"), "expected object literal")
  end)

  it("for...in nested with for...of transpiles correctly", function()
    local code = transpile_ok("for (let k in obj) { for (const x of arr) { k; } }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
    assert(code:find("%.length"), "expected numeric for loop for for..of")
  end)

  it("for...in with console.log uses _ljs_console_log", function()
    local code = transpile_ok("for (let k in obj) { console.log(k); }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
    assert(code:find("_ljs_console_log"), "expected _ljs_console_log for console.log")
  end)

  it("for-of still transpiles correctly after for-in (regression)", function()
    local code = transpile_ok("for (const x of arr) { console.log(x); }")
    assert(code:find("%.length"), "expected numeric for loop for for..of")
  end)
end)

describe("C-style for(;;) transpile tests", function()
  it("for(;;) transpiles to while true", function()
    local code = transpile_ok("for (;;) { x; }")
    assert(code:find("while true do"), "expected 'while true do'")
  end)

  it("full for with let init transpiles correctly", function()
    local code = transpile_ok("for (let i = 0; i < 10; i = i + 1) { console.log(i); }")
    assert(code:find("local i = 0"), "expected 'local i = 0'")
    assert(
      code:find("while _ljs_to_boolean%(_ljs_lt%(i, 10%)%) do"),
      "expected 'while _ljs_to_boolean(_ljs_lt(i, 10)) do'"
    )
    assert(code:find("i = _ljs_add%(i, 1%)"), "expected update 'i = _ljs_add(i, 1)'")
  end)

  it("for with expression init transpiles correctly", function()
    local code = transpile_ok("for (i = 0; i < 5; i = i + 1) { x; }")
    assert(code:find("i = 0"), "expected 'i = 0' (no local)")
    local ecode = emit_ok("for (i = 0; i < 5; i = i + 1) { x; }")
    assert(not ecode:find("local i ="), "no local for expression init")
    assert(
      code:find("while _ljs_to_boolean%(_ljs_lt%(i, 5%)%) do"),
      "expected 'while _ljs_to_boolean(_ljs_lt(i, 5)) do'"
    )
  end)

  it("for with nil update transpiles correctly", function()
    local code = transpile_ok("for (let x = 1; x < 5; ) { x; }")
    assert(code:find("local x = 1"), "expected 'local x = 1'")
    assert(
      code:find("while _ljs_to_boolean%(_ljs_lt%(x, 5%)%) do"),
      "expected 'while _ljs_to_boolean(_ljs_lt(x, 5)) do'"
    )
    local ecode = emit_ok("for (let x = 1; x < 5; ) { x; }")
    assert(not ecode:find("x = _ljs_add"), "no _ljs_add update in codegen")
    assert(not ecode:find("x = x %- 1"), "no decrement update in codegen")
  end)

  it("for with nil init+nil test transpiles correctly", function()
    local code = transpile_ok("for (;; x = x + 1) { y; }")
    assert(code:find("while true do"), "expected 'while true do'")
    assert(code:find("_ljs_add%(x, 1%)"), "expected update before end")
  end)

  it("for with nil test transpiles to while true", function()
    local code = transpile_ok("for (let x = 1; ; ) { x; }")
    assert(code:find("local x = 1"), "expected init")
    assert(code:find("while true do"), "expected 'while true do'")
  end)

  it("for with nil init transpiles correctly", function()
    local code = emit_ok("for (; x < 10; x = x + 1) { y; }")
    assert(not code:find("local x"), "no init")
    assert(
      code:find("while _ljs_to_boolean%(_ljs_lt%(x, 10%)%) do"),
      "expected 'while _ljs_to_boolean(_ljs_lt(x, 10)) do'"
    )
    assert(code:find("_ljs_add%(x, 1%)"), "expected update")
  end)

  it("nested for loops transpile with correct indentation", function()
    local code = transpile_ok("for (;;) { for (let j = 0; j < 3; j = j + 1) { x; } }")
    assert(code:find("while true do"), "outer while true")
    assert(code:find("local j = 0"), "inner init")
    assert(code:find("while _ljs_to_boolean%(_ljs_lt%(j, 3%)%) do"), "inner while")
  end)

  it("for-of still transpiles correctly (regression)", function()
    local code = transpile_ok("for (const x of arr) { console.log(x); }")
    assert(code:find("%.length"), "expected numeric for loop for for..of")
  end)

  it("for update placed at end of body", function()
    local code = transpile_ok("for (let i = 0; i < 2; i = i + 1) { f(i); }")
    local body_start = code:find("do\n")
    local update_pos = code:find("i = _ljs_add")
    local end_pos = code:find("end", update_pos)
    assert.is_not_nil(update_pos)
    assert.is_not_nil(end_pos)
    assert(update_pos < end_pos, "update should come before end")
  end)

  it("for with no semicolons in Lua output", function()
    local code = emit_ok("for (let i = 0; i < 3; i = i + 1) { x; }")
    assert(not code:find(";"), "no semicolons in Lua output")
  end)

  it("for(;;) scoping: let init uses local", function()
    local code = transpile_ok("for (let i = 0; i < 1; i = i + 1) { x; }")
    assert(code:find("local i = 0"), "expected 'local i = 0'")
  end)

  it("for(;;) scoping: expression init does not use local", function()
    local code = transpile_ok("for (i = 0; i < 1; i = i + 1) { x; }")
    local ecode = emit_ok("for (i = 0; i < 1; i = i + 1) { x; }")
    assert(not ecode:find("local i ="), "no local for expression init")
    assert(code:find("i = 0"), "expected bare 'i = 0'")
  end)

  it("for(;;) var init transpiles same as let", function()
    local code = transpile_ok("for (var i = 0; i < 3; i = i + 1) { x; }")
    assert(code:find("local i = 0"), "var normalized to local")
    assert(code:find("while _ljs_to_boolean%(_ljs_lt%(i, 3%)%) do"), "expected while condition")
  end)
end)

describe("Expression-only bodies — bare expressions wrapped in local _ = <expr>", function()
  it("bare number in if body is wrapped", function()
    local code = transpile_ok("if (true) { 42; }")
    assert(code:find("local _ = 42", 1, true), "expected 'local _ = 42'")
  end)

  it("bare number in if/else is wrapped", function()
    local code = transpile_ok("if (true) { 42; } else { 0; }")
    assert(code:find("local _ = 42", 1, true), "expected 'local _ = 42' in then")
    assert(code:find("local _ = 0", 1, true), "expected 'local _ = 0' in else")
  end)

  it("bare string in if body is wrapped", function()
    local code = transpile_ok('if (true) { "hello"; }')
    assert(code:find('local _ = "hello"', 1, true), 'expected local _ = "hello"')
  end)

  it("bare identifier in while body is wrapped", function()
    local code = transpile_ok("while (false) { x; }")
    assert(code:find("local _ = x", 1, true), "expected 'local _ = x'")
  end)

  it("bare member expression in if body is wrapped", function()
    local code = transpile_ok("if (true) { obj.prop; }")
    assert(code:find("local _ = _ljs_to_object(obj).prop", 1, true), "expected local _ = member")
  end)

  it("strict equality in body is wrapped", function()
    local code = transpile_ok("if (true) { x === 1; }")
    assert(
      code:find("local _ = _ljs_strict_eq(x, 1)", 1, true),
      "expected local _ = _ljs_strict_eq(x, 1)"
    )
  end)

  it("logical NOT in body is wrapped", function()
    local code = transpile_ok("if (true) { !x; }")
    assert(code:find("local _ = not _ljs_to_boolean(x)", 1, true), "expected local _ = not ...")
  end)

  it("unary minus in body is wrapped", function()
    local code = transpile_ok("if (true) { -x; }")
    assert(code:find("local _ = _ljs_neg(x)", 1, true), "expected local _ = _ljs_neg...")
  end)

  it("call expression in body is NOT wrapped", function()
    local code = transpile_ok("if (true) { foo(); }")
    assert(not code:find("local _ ="), "call expression should not be wrapped")
  end)

  it("assignment expression in body is NOT wrapped", function()
    local code = transpile_ok("if (true) { x = 1; }")
    assert(not code:find("local _ ="), "assignment should not be wrapped")
  end)

  it("bare expr in if body produces valid Lua (integration)", function()
    local output = run_js("if (true) { 42; } else { 0; }")
    assert.are.equal("", output)
  end)

  it("bare expr in while body produces valid Lua (integration)", function()
    local output = run_js("let x = 0; while (x < 1) { x; x = x + 1; }")
    assert.are.equal("", output)
  end)
end)

describe("for...of on arguments (#293)", function()
  it("for...of on arguments iterates values", function()
    local out = run_js([[
    function f() {
      let r = "";
      for (let x of arguments) { r += x; }
      return r;
    }
    console.log(f(1, 2, 3));
  ]])
    assert.are.equal("123\n", out)
  end)

  it("arguments has length and indexed access", function()
    local out = run_js([[
    function f() {
      console.log(arguments.length);
      console.log(arguments[0]);
    }
    f("a", "b");
  ]])
    assert.are.equal("2\na\n", out)
  end)
end)

describe("arguments bugs: arrow inheritance, property false positives, param shadowing", function()
  it("arrow function inherits arguments from enclosing function (#356)", function()
    local out = run_js([[
    function f() {
      const g = () => { return arguments[0]; };
      return g();
    }
    console.log(f(42));
  ]])
    assert.are.equal("42\n", out)
  end)

  it("arrow function body does not emit local arguments preamble (#356)", function()
    local code = transpile_ok("const f = () => { return arguments[0]; };")
    assert(not code:find("local arguments"), "arrow should not emit 'local arguments' preamble")
  end)

  it("obj.arguments does not trigger arguments binding (#357)", function()
    local code = transpile_ok([[
    function f() {
      return obj.arguments;
    }
  ]])
    assert(
      not code:find("local arguments = _ljs_arguments"),
      "obj.arguments should not trigger arguments binding"
    )
  end)

  it("{arguments: x} property key does not trigger arguments binding (#357)", function()
    local code = transpile_ok([[
    function f() {
      const {arguments: a} = obj;
      return a;
    }
  ]])
    assert(
      not code:find("local arguments = _ljs_arguments"),
      "{arguments: x} should not trigger arguments binding"
    )
  end)

  it("obj[arguments] computed does trigger arguments binding (#357)", function()
    local code = transpile_ok([[
    function f() {
      return obj[arguments];
    }
  ]])
    assert(
      code:find("local arguments = _ljs_arguments"),
      "obj[arguments] should trigger arguments binding"
    )
  end)

  it("parameter named arguments shadows arguments object (#358)", function()
    local out = run_js([[
    function f(arguments) {
      return arguments;
    }
    console.log(f(99));
  ]])
    assert.are.equal("99\n", out)
  end)

  it("parameter named arguments does not emit arguments binding (#358)", function()
    local code = transpile_ok("function f(arguments) { return arguments; }")
    assert(
      not code:find("local arguments = _ljs_arguments"),
      "param 'arguments' should not emit _ljs_arguments binding"
    )
  end)
end)

describe("arguments in parameter defaults (#680)", function()
  it("arguments in default param triggers arguments binding (#680)", function()
    local out = run_js([[
    function f(x = arguments[0]) { return x; }
    console.log(f(42));
  ]])
    assert.are.equal("42\n", out)
  end)

  it("arguments in default param: declaration precedes defaults in output (#680)", function()
    local code = transpile_ok("function f(x = arguments[0]) { return x; }")
    local fn_pos = code:find("f = _ljs_ctor")
    assert(fn_pos, "expected function definition")
    local fn_body = code:sub(fn_pos)
    local decl_pos = fn_body:find("local arguments = _ljs_arguments")
    local default_pos = fn_body:find("_ljs_is_undef")
    assert(decl_pos, "expected arguments declaration")
    assert(default_pos, "expected default-value guard")
    assert(decl_pos < default_pos, "arguments declaration must precede default-value guards")
  end)

  it("arguments in destructuring default triggers arguments binding (#680)", function()
    local out = run_js([[
    function f({ x = arguments[0] }) { return x; }
    console.log(f({}));
  ]])
    assert.are.equal("{}\n", out)
  end)
end)

describe("arguments with destructuring params (#684)", function()
  it("arguments[0] with destructuring param contains actual arg (#684)", function()
    local out = run_js([[
    function f({ x }) { return arguments[0]; }
    console.log(typeof f({}));
  ]])
    assert.are.equal("object\n", out)
  end)

  it("arguments.length with destructuring param (#684)", function()
    local out = run_js([[
    function f({ x }) { return arguments.length; }
    console.log(f({}));
  ]])
    assert.are.equal("1\n", out)
  end)

  it("arguments[1] with destructuring and extra args (#684)", function()
    local out = run_js([[
    function f({ x }, y) { return arguments[1]; }
    console.log(f({}, 42));
  ]])
    assert.are.equal("42\n", out)
  end)

  it("arguments default value sees correct arg with destructuring (#684)", function()
    local out = run_js([[
    function f({ x = arguments[0] }) { return x; }
    console.log(f(42));
  ]])
    assert.are.equal("42\n", out)
  end)
end)

describe("for-of/for-in with bare destructuring left-hand side (#440)", function()
  it("for-of with bare array destructuring does not crash (#440)", function()
    local code = transpile_ok("for ([a, b] of arr) { a; }")
    assert(code:find("_ljs_iter_string"), "expected _ljs_iter_string")
    assert(code:find("_ljs_d"), "expected temp variable for destructuring")
  end)

  it("for-of with bare object destructuring does not crash (#440)", function()
    local code = transpile_ok("for ({x, y} of arr) { x; }")
    assert(code:find("_ljs_iter_string"), "expected _ljs_iter_string")
  end)

  it("for-in with bare array destructuring does not crash (#440)", function()
    local code = transpile_ok("for ([a, b] in obj) { a; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for-in with bare object destructuring does not crash (#440)", function()
    local code = transpile_ok("for ({x, y} in obj) { x; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for-of bare array destructuring runtime (#440)", function()
    local out = run_js([=[
    let a = 0, b = 0;
    for ([a, b] of [[1, 2], [3, 4]]) { console.log(a, b); }
  ]=])
    assert.are.equal("1 2\n3 4\n", out)
  end)

  it("for-of bare object destructuring runtime (#440)", function()
    local out = run_js([=[
    let x = 0, y = 0;
    for ({x, y} of [{x: 1, y: 2}, {x: 3, y: 4}]) { console.log(x, y); }
  ]=])
    assert.are.equal("1 2\n3 4\n", out)
  end)
end)

describe("for-of/for-in with destructuring + var/let/const (#449)", function()
  it("for-of with let array destructuring transpiles (#449)", function()
    local code = transpile_ok("for (let [a, b] of arr) { a; }")
    assert(code:find("_ljs_iter_string"), "expected _ljs_iter_string")
    assert(code:find("_ljs_d"), "expected temp variable for destructuring")
  end)

  it("for-of with const object destructuring transpiles (#449)", function()
    local code = transpile_ok("for (const {x, y} of arr) { x; }")
    assert(code:find("_ljs_iter_string"), "expected _ljs_iter_string")
  end)

  it("for-of with var array destructuring transpiles (#449)", function()
    local code = transpile_ok("for (var [a, b] of arr) { a; }")
    assert(code:find("_ljs_iter_string"), "expected _ljs_iter_string")
  end)

  it("for-in with let array destructuring transpiles (#449)", function()
    local code = transpile_ok("for (let [a] in obj) { a; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for-in with let object destructuring transpiles (#449)", function()
    local code = transpile_ok("for (let {x} in obj) { x; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for-of let array destructuring runtime (#449)", function()
    local out = run_js([=[
    for (let [a, b] of [[1, 2], [3, 4]]) { console.log(a, b); }
  ]=])
    assert.are.equal("1 2\n3 4\n", out)
  end)

  it("for-of const object destructuring runtime (#449)", function()
    local out = run_js([=[
    for (const {x, y} of [{x: 1, y: 2}, {x: 3, y: 4}]) { console.log(x, y); }
  ]=])
    assert.are.equal("1 2\n3 4\n", out)
  end)

  it("for-of var array destructuring runtime (#449)", function()
    local out = run_js([=[
    for (var [a, b] of [[5, 6], [7, 8]]) { console.log(a, b); }
  ]=])
    assert.are.equal("5 6\n7 8\n", out)
  end)

  it("for-in let object destructuring runtime (#449)", function()
    local out = run_js([=[
    for (let {length} in {ab: 1, cd: 2}) { console.log(length); }
  ]=])
    assert.are.equal("2\n2\n", out)
  end)

  it("for-in let array destructuring runtime (#449)", function()
    local out = run_js([=[
    for (let [a] in {x: 1}) { console.log(a); }
  ]=])
    assert.are.equal("x\n", out)
  end)
end)

describe("for-of/for-in with computed destructuring left-hand side (#866)", function()
  it("for-of with computed destructuring transpiles", function()
    local code = transpile_ok([=[for ({["x"]: y} of [{x: 1}]) { console.log(y); }]=])
    assert(code:find("_ljs_iter_string"), "expected _ljs_iter_string")
  end)

  it("for-of with computed destructuring runtime", function()
    local out = run_js([=[
    let result = '';
    for ({["x"]: y} of [{x: 1}, {x: 2}]) { result = result + y; }
    console.log(result);
  ]=])
    assert.are.equal("12\n", out)
  end)

  it("for-in with computed destructuring transpiles", function()
    local code = transpile_ok([=[for ({["x"]: y} in {x: 1}) { console.log(y); }]=])
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for-in with computed destructuring runtime", function()
    local out = run_js([=[
    for ({["length"]: l} in {ab: 1, cd: 2}) { console.log(l); }
  ]=])
    assert.are.equal("2\n2\n", out)
  end)
end)

describe("for-in/for with 'let' as identifier in sloppy mode (#788)", function()
  it("for (let in {}) parses with let as identifier (#788)", function()
    local code = transpile_ok("for (let in {}) {}")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for (let ; ; ) parses with let as identifier (#788)", function()
    local code = transpile_ok("for (let ; ; ) {}")
    assert(code:find("for"), "expected for loop")
  end)

  it("for (let [x] in {}) still parses as ForDeclaration (#788)", function()
    local code = transpile_ok("for (let [x] in {}) { x; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for (let {x} in {}) still parses as ForDeclaration (#788)", function()
    local code = transpile_ok("for (let {x} in {}) { x; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for (let x in {}) still parses as ForDeclaration (#788)", function()
    local code = transpile_ok("for (let x in {}) { x; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for (let of [1,2]) still errors (#788)", function()
    local parser = require("ljs.parser")
    local ast, err = parser.parse("for (let of [1,2]) {}")
    assert(ast == nil, "expected parse error for 'for (let of ...)'")
    assert(parser.is_parse_error(err), "expected ParseError")
  end)

  it("for (let in {}) errors in strict mode (#788)", function()
    local parser = require("ljs.parser")
    local ast, err = parser.parse("'use strict'; for (let in {}) {}")
    assert(ast == nil, "expected parse error for 'let' in strict mode")
    assert(parser.is_parse_error(err), "expected ParseError")
  end)
end)

describe("for-loop update after break/return/throw (#562)", function()
  it("for(false;false;false){break;} produces valid Lua (#562)", function()
    local code = emit_ok("for (false; false; false) { break; }")
    assert(not code:find("\n  false\n"), "update should not appear after break")
  end)

  it("for(;;false){break;} omits update (#562)", function()
    local code = emit_ok("for (;; false) { break; }")
    assert(not code:find("false"), "no update after break with nil init/test")
  end)

  it("for with return at end omits update (#562)", function()
    local code = emit_ok("for (var i = 0; i < 10; i = i + 1) { return i; }")
    assert(not code:find("_ljs_add"), "update should not appear after return")
  end)

  it("for with throw at end omits update (#562)", function()
    local code = emit_ok("for (var i = 0; i < 10; i = i + 1) { throw 1; }")
    assert(not code:find("_ljs_add"), "update should not appear after throw")
  end)

  it("for with conditional break still emits update (#562)", function()
    local code = emit_ok("for (var i = 0; i < 10; i = i + 1) { if (i > 5) break; }")
    assert(code:find("_ljs_add"), "update needed when break is conditional")
  end)

  it("for with continue+break emits update (#562)", function()
    local code = emit_ok("for (var i = 0; i < 10; i = i + 1) { if (x) continue; break; }")
    assert(code:find("_ljs_add"), "update needed for continue path even when body ends with break")
  end)

  it("for with conditional break integration (#562)", function()
    local out = run_js([[
    for (var i = 0; i < 10; i = i + 1) {
      if (i > 5) break;
      console.log(i);
    }
  ]])
    assert.are.equal("0\n1\n2\n3\n4\n5\n", out)
  end)
end)

describe(
  "Bare function declarations in if consequent/alternate (#701) Per Annex B.3.3, bare fn decls are wrapped in a synthetic BlockStatement.",
  function()
    it("bare fn decl in if consequent is block-scoped (#701)", function()
      local out = run_js([[
    function outer() {
      if (true) function foo() { return 42; }
      return foo();
    }
    console.log(outer());
  ]])
      assert.are.equal("42\n", out)
    end)

    it("bare fn decl in if alternate is block-scoped (#701)", function()
      local out = run_js([[
    function outer() {
      if (false) x(); else function bar() { return 7; }
      return bar();
    }
    console.log(outer());
  ]])
      assert.are.equal("7\n", out)
    end)

    it("bare fn decl in both consequent and alternate (#701)", function()
      local out = run_js([[
    function outer() {
      if (true) function foo() { return 1; } else function bar() { return 2; }
      return foo();
    }
    console.log(outer());
  ]])
      assert.are.equal("1\n", out)
    end)

    it("bare fn decl in if consequent does not leak hoist to outer scope (#701)", function()
      local code = transpile_ok([[
    function outer() {
      if (true) function inner() { return 1; }
      return inner();
    }
  ]])
      assert(code:find("local inner", 1, true), "expected local inner in function scope")
    end)

    it("bare fn decl in if(false) alternate is accessible (#701)", function()
      local out = run_js([[
    function outer() {
      if (false) function foo() { return 1; } else function bar() { return 99; }
      return bar();
    }
    console.log(outer());
  ]])
      assert.are.equal("99\n", out)
    end)
  end
)

describe("for-of/for-in with member expression LHS (#813)", function()
  it("for-of with member expression LHS does not crash (#813)", function()
    local code = transpile_ok("for (x.y of [1, 2, 3]) { x.y; }")
    assert(code:find("_ljs_iter_string"), "expected _ljs_iter_string")
  end)

  it("for-in with member expression LHS does not crash (#813)", function()
    local code = transpile_ok("for (x.y in {a: 1}) { x.y; }")
    assert(code:find("_ljs_for_in_keys"), "expected _ljs_for_in_keys")
  end)

  it("for-of member expression LHS assigns correctly at runtime (#813)", function()
    local out = run_js([=[
    var obj = { x: {} };
    for (obj.x of [1, 2, 3]) { console.log(obj.x); }
  ]=])
    assert.are.equal("1\n2\n3\n", out)
  end)

  it("for-in member expression LHS assigns correctly at runtime (#813)", function()
    local out = run_js([=[
    var x = {};
    for (x.y in {attr: 'hello'}) { console.log(x.y); }
  ]=])
    assert.are.equal("attr\n", out)
  end)

  it("for-of with computed member expression LHS (#813)", function()
    local out = run_js([=[
    var obj = { key: 'a', a: 0 };
    for (obj[obj.key] of [100, 200]) { console.log(obj.a); }
  ]=])
    assert.are.equal("100\n200\n", out)
  end)

  it("for-of with nested member expression LHS (#813)", function()
    local out = run_js([=[
    var obj = { x: { y: 0 } };
    for (obj.x.y of [10, 20]) { console.log(obj.x.y); }
  ]=])
    assert.are.equal("10\n20\n", out)
  end)

  it("for-of with __proto__ member expression LHS (#813)", function()
    local out = run_js([=[
    var obj = { x: {} };
    for (obj.x.__proto__ of [null]) { console.log(typeof obj.x.hasOwnProperty); }
  ]=])
    assert.are.equal("undefined\n", out)
  end)
end)

describe("var arguments shadows implicit arguments binding (#901)", function()
  it("var arguments with initializer overwrites arguments object", function()
    local out = run_js([[
    function f() { var arguments = 42; return arguments; }
    console.log(f());
  ]])
    assert.are.equal("42\n", out)
  end)

  it("var arguments without initializer preserves arguments object", function()
    local out = run_js([[
    function f() { var arguments; return arguments[0]; }
    console.log(f(10));
  ]])
    assert.are.equal("10\n", out)
  end)

  it("var arguments with initializer and other params", function()
    local out = run_js([[
    function f(x) { var arguments = 99; return arguments; }
    console.log(f(1));
  ]])
    assert.are.equal("99\n", out)
  end)

  it("transpiled var arguments does not emit duplicate local", function()
    local code = transpile_ok("function f() { var arguments = 42; return arguments; }")
    local count = select(2, code:gsub("local arguments", ""))
    assert.are.equal(1, count, "expected exactly one 'local arguments' declaration")
  end)
end)
