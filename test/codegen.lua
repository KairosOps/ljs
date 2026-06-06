local cg = require("ljs.codegen")
local T = require("test.ljs_test")
local test, assert_eq = T.test, T.assert_eq

-- ============================================================================
-- Utilities
-- ============================================================================

it("escape_string: plain text", function()
  assert.are.equal("hello", cg.escape_string("hello"))
end)

it("escape_string: special chars", function()
  assert.are.equal('a\\nb\\tc\\\\d\\"e', cg.escape_string('a\nb\tc\\d"e'))
end)

it("escape_string: control chars", function()
  assert.are.equal("\\007", cg.escape_string(string.char(7)))
end)

it("escape_string: carriage return", function()
  assert.are.equal("a\\rb", cg.escape_string("a\rb"))
end)

it("escape_string: mixed newlines", function()
  assert.are.equal("a\\r\\nb", cg.escape_string("a\r\nb"))
end)

it("escape_string: empty", function()
  assert.are.equal("", cg.escape_string(""))
end)

it("pad: levels", function()
  assert.are.equal("", cg.pad(0))
  assert.are.equal("  ", cg.pad(1))
  assert.are.equal("      ", cg.pad(3))
end)

-- ============================================================================
-- Expressions
-- ============================================================================

it("number: integers and floats", function()
  assert.are.equal("42", cg.number(42))
  assert.are.equal("3.14", cg.number(3.14))
  assert.are.equal("0", cg.number(0))
end)

it("string: basic", function()
  assert.are.equal('"hello"', cg.string("hello"))
end)

it("string: escapes", function()
  assert.are.equal('"a\\nb"', cg.string("a\nb"))
end)

it("string: empty", function()
  assert.are.equal('""', cg.string(""))
end)

it("boolean", function()
  assert.are.equal("true", cg.boolean(true))
  assert.are.equal("false", cg.boolean(false))
end)

it("nil_val", function()
  assert.are.equal("nil", cg.nil_val())
end)

it("ident", function()
  assert.are.equal("foo", cg.ident("foo"))
end)

it("ident mangles $", function()
  assert.are.equal("_0024_x", cg.ident("$x"))
end)

it("mangle_ident: $$", function()
  assert.are.equal("_0024__0024_", cg.mangle_ident("$$"))
end)

it("mangle_ident: no $", function()
  assert.are.equal("foo", cg.mangle_ident("foo"))
end)

it("mangle_ident: returns single value", function()
  local results = { cg.mangle_ident("foo") }
  assert.are.equal(1, #results)
end)

it("join: empty list", function()
  assert.are.equal("", cg.join({}))
end)

it("join: single element", function()
  assert.are.equal("x", cg.join({ "x" }))
end)

it("join: multiple elements", function()
  assert.are.equal("a, b, c", cg.join({ "a", "b", "c" }))
end)

it("paren", function()
  assert.are.equal("(x + 1)", cg.paren("x + 1"))
end)

it("bracket_key: string expression", function()
  assert.are.equal('["key"]', cg.bracket_key('"key"'))
end)

it("bracket_key: numeric expression", function()
  assert.are.equal("[42]", cg.bracket_key("42"))
end)

it("do_block: no indent", function()
  assert.are.equal("do\n  x = 1\nend\n", cg.do_block("  x = 1\n", 0))
end)

it("do_block: with indent", function()
  assert.are.equal("  do\n    x = 1\n  end\n", cg.do_block("    x = 1\n", 1))
end)

it("binop: arithmetic and comparison", function()
  assert.are.equal("a + b", cg.binop("+", "a", "b"))
  assert.are.equal("x == 1", cg.binop("==", "x", "1"))
  assert.are.equal("x ~= y", cg.binop("~=", "x", "y"))
end)

it("unop: not and negation", function()
  assert.are.equal("not x", cg.unop("not", "x"))
  assert.are.equal("-x", cg.unop("-", "x"))
end)

it("call: no args", function()
  assert.are.equal("f()", cg.call("f", {}))
end)

it("call: with args", function()
  assert.are.equal("f(a, b)", cg.call("f", { "a", "b" }))
end)

it("call: expression callee", function()
  assert.are.equal("math.floor(3.14)", cg.call("math.floor", { "3.14" }))
end)

it("member_dot", function()
  assert.are.equal("obj.prop", cg.member_dot("obj", "prop"))
end)

it("member_index: string key", function()
  assert.are.equal('t["key"]', cg.member_index("t", '"key"'))
end)

it("member_index: numeric key", function()
  assert.are.equal("t[1]", cg.member_index("t", "1"))
end)

it("object: empty", function()
  assert.are.equal("{}", cg.object({}))
end)

it("object: with fields", function()
  assert.are.equal("{a = 1, b = 2}", cg.object({ { key = "a", value = "1" }, { key = "b", value = "2" } }))
end)

it("array: empty", function()
  assert.are.equal("{}", cg.array({}))
end)

it("array: with elements", function()
  assert.are.equal("{1, 2, 3}", cg.array({ "1", "2", "3" }))
end)

-- ============================================================================
-- Statements
-- ============================================================================

it("local_decl: uninitialized", function()
  assert.are.equal("local x\n", cg.local_decl("x", nil, 0))
end)

it("local_decl: with init", function()
  assert.are.equal("local x = 42\n", cg.local_decl("x", "42", 0))
end)

it("local_decl: with indent", function()
  assert.are.equal("  local x = 1\n", cg.local_decl("x", "1", 1))
end)

it("local_decl: multi-assign", function()
  assert.are.equal("local ok, err = pcall(fn)\n", cg.local_decl("ok, err", "pcall(fn)", 0))
end)

it("local_fn", function()
  assert.are.equal("local function foo(a, b)\n  return a\nend\n", cg.local_fn("foo", "a, b", "  return a\n", 0))
end)

it("local_fn: with indent", function()
  assert.are.equal("  local function f()\n    x()\n  end\n", cg.local_fn("f", "", "    x()\n", 1))
end)

it("fn_expr", function()
  assert.are.equal("function(x)\n  return x\nend", cg.fn_expr("x", "  return x\n", 0))
end)

it("return_stmt: with value", function()
  assert.are.equal("return 42\n", cg.return_stmt("42", 0))
end)

it("return_stmt: bare", function()
  assert.are.equal("return\n", cg.return_stmt(nil, 0))
end)

it("return_stmt: with indent", function()
  assert.are.equal("  return x\n", cg.return_stmt("x", 1))
end)

it("break_stmt", function()
  assert.are.equal("break\n", cg.break_stmt(0))
  assert.are.equal("  break\n", cg.break_stmt(1))
end)

it("expr_stmt", function()
  assert.are.equal("f()\n", cg.expr_stmt("f()", 0))
  assert.are.equal("  x = 1\n", cg.expr_stmt("x = 1", 1))
end)

it("discard_stmt", function()
  assert.are.equal("local _ = 42\n", cg.discard_stmt("42", 0))
  assert.are.equal("  local _ = x == 1\n", cg.discard_stmt("x == 1", 1))
end)

it("while_stmt", function()
  assert.are.equal("while x > 0 do\n  x = x - 1\nend\n", cg.while_stmt("x > 0", "  x = x - 1\n", 0))
end)

it("repeat_until", function()
  assert.are.equal("repeat\n  x = x + 1\nuntil not (x < 10)\n", cg.repeat_until("not (x < 10)", "  x = x + 1\n", 0))
end)

it("repeat_until indented", function()
  assert.are.equal("  repeat\n    x = x + 1\n  until not done\n", cg.repeat_until("not done", "    x = x + 1\n", 1))
end)

it("for_in_stmt", function()
  assert.are.equal("for k, v in pairs(t) do\n  print(k)\nend\n", cg.for_in_stmt("k, v", "pairs(t)", "  print(k)\n", 0))
end)

it("numeric_for", function()
  assert.are.equal("for i = 1, 10 do\n  print(i)\nend\n", cg.numeric_for("i", "1", "10", "  print(i)\n", 0))
end)

it("if_stmt: simple", function()
  assert.are.equal("if x then\n  y()\nend\n", cg.if_stmt("x", "  y()\n", nil, nil, 0))
end)

it("if_stmt: with else", function()
  assert.are.equal("if x then\n  a()\nelse\n  b()\nend\n", cg.if_stmt("x", "  a()\n", nil, "  b()\n", 0))
end)

it("if_stmt: with elseif", function()
  local elseifs = { { test = "y", body = "  b()\n" } }
  assert.are.equal("if x then\n  a()\nelseif y then\n  b()\nend\n", cg.if_stmt("x", "  a()\n", elseifs, nil, 0))
end)

it("if_stmt: with elseif and else", function()
  local elseifs = { { test = "y", body = "  b()\n" } }
  assert.are.equal("if x then\n  a()\nelseif y then\n  b()\nelse\n  c()\nend\n", cg.if_stmt("x", "  a()\n", elseifs, "  c()\n", 0))
end)

it("if_stmt: with indent", function()
  assert.are.equal("  if x then\n    y()\n  end\n", cg.if_stmt("x", "    y()\n", nil, nil, 1))
end)

-- ============================================================================
-- Compositions (realistic patterns)
-- ============================================================================

it("composition: pcall wrap for try/catch", function()
  local try_body = "    risky()\n"
  local fn = cg.fn_expr("", try_body, 1)
  local pcall_expr = cg.call("pcall", { fn })
  local decl = cg.local_decl("ok, e", pcall_expr, 0)
  local catch = cg.if_stmt("not ok", "    handleError(e)\n", nil, nil, 0)
  assert.are.equal("local ok, e = pcall(function()\n    risky()\n  end)\nif not ok then\n    handleError(e)\nend\n", decl .. catch)
end)

it("composition: for..of with ipairs", function()
  local iter = cg.call("ipairs", { "items" })
  local body = "    print(item)\n"
  assert.are.equal("for _, item in ipairs(items) do\n    print(item)\nend\n", cg.for_in_stmt("_, item", iter, body, 0))
end)

-- ============================================================================
-- Goto and labels
-- ============================================================================

it("goto_stmt: no indent", function()
  assert.are.equal("goto _continue\n", cg.goto_stmt("_continue", 0))
end)

it("goto_stmt: with indent", function()
  assert.are.equal("  goto _continue\n", cg.goto_stmt("_continue", 1))
end)

it("goto_stmt: deep indent", function()
  assert.are.equal("      goto _continue\n", cg.goto_stmt("_continue", 3))
end)

it("label: no indent", function()
  assert.are.equal("::_continue::\n", cg.label("_continue", 0))
end)

it("label: with indent", function()
  assert.are.equal("  ::_continue::\n", cg.label("_continue", 1))
end)

it("label: deep indent", function()
  assert.are.equal("      ::_continue::\n", cg.label("_continue", 3))
end)

-- ============================================================================
-- Inline statements
-- ============================================================================

it("local_inline", function()
  assert.are.equal("local _t = x", cg.local_inline("_t", "x"))
end)

it("local_inline: with expression", function()
  assert.are.equal("local _t = obj.x", cg.local_inline("_t", "obj.x"))
end)

it("return_inline", function()
  assert.are.equal("return x", cg.return_inline("x"))
end)

it("return_inline: expression", function()
  assert.are.equal("return _t", cg.return_inline("_t"))
end)

it("inline_if_return", function()
  assert.are.equal("if x then return 1 else return 0 end", cg.inline_if_return("x", "1", "0"))
end)

it("inline_if_return: with expressions", function()
  assert.are.equal("if a > b then return a else return b end", cg.inline_if_return("a > b", "a", "b"))
end)

-- ============================================================================
-- IIFE
-- ============================================================================

it("iife: single statement", function()
  assert.are.equal("(function() x = 1 end)()", cg.iife({ "x = 1" }))
end)

it("iife: multiple statements", function()
  assert.are.equal("(function() local _t = x; x = x + 1; return _t end)()", cg.iife({ "local _t = x", "x = x + 1", "return _t" }))
end)

it("iife: two statements", function()
  assert.are.equal("(function() x = _ljs_add(x, 1); return x end)()", cg.iife({ "x = _ljs_add(x, 1)", "return x" }))
end)

it("iife: with inline_if_return", function()
  assert.are.equal("(function() if x then return 1 else return 0 end end)()", cg.iife({ cg.inline_if_return("x", "1", "0") }))
end)

-- ============================================================================
-- Composition: update expression patterns
-- ============================================================================

it("composition: prefix ++ IIFE", function()
  local arg = "i"
  local val = cg.call("_ljs_add", { arg, "1" })
  assert.are.equal("(function() i = _ljs_add(i, 1); return i end)()", cg.iife({ cg.binop("=", arg, val), cg.return_inline(arg) }))
end)

it("composition: postfix ++ IIFE", function()
  local arg = "i"
  local val = cg.call("_ljs_add", { arg, "1" })
  assert.are.equal("(function() local _t = i; i = _ljs_add(i, 1); return _t end)()", cg.iife({ cg.local_inline("_t", arg), cg.binop("=", arg, val), cg.return_inline("_t") }))
end)

it("composition: prefix -- IIFE", function()
  local arg = "i"
  local val = cg.binop("-", arg, "1")
  assert.are.equal("(function() i = i - 1; return i end)()", cg.iife({ cg.binop("=", arg, val), cg.return_inline(arg) }))
end)

it("composition: ternary IIFE", function()
  assert.are.equal("(function() if flag then return 42 else return 0 end end)()", cg.iife({ cg.inline_if_return("flag", "42", "0") }))
end)
