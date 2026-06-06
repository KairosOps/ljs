local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail
local tok, assert_tok, assert_tokenize_fail = P.tok, P.assert_tok, P.assert_tokenize_fail
local parser = P.parser
local TK = parser.TOKEN

describe("Switch tests", function()
  -- SWITCH/CASE/BREAK TESTS
  --===========================================================================

  it("tokenize switch/case/default/break keywords", function()
    local src = "switch case default break"
    assert_tok(src, 1, "switch", "switch")
    assert_tok(src, 2, "case", "case")
    assert_tok(src, 3, "default", "default")
    assert_tok(src, 4, "break", "break")
  end)

  it("tokenize 'switchboard' as Identifier (not keyword prefix)", function()
    assert_tok("switchboard", 1, "Identifier", "switchboard")
  end)

  it("tokenize 'caseInsensitive' as Identifier", function()
    assert_tok("caseInsensitive", 1, "Identifier", "caseInsensitive")
  end)

  it("tokenize 'breakdown' as Identifier", function()
    assert_tok("breakdown", 1, "Identifier", "breakdown")
  end)

  it("tokenize 'continue' keyword", function()
    assert_tok("continue", 1, "continue", "continue")
  end)

  it("tokenize 'continuation' as Identifier (not keyword prefix)", function()
    assert_tok("continuation", 1, "Identifier", "continuation")
  end)

  -- SwitchStatement: basic structure

  it("parse minimal switch with one case + break", function()
    assert_parse_ok("switch (x) { case 1: break; }", {
      A.switch(A.id("x"), {
        A.case(A.num(1), {
          A.break_(),
        }),
      }),
    })
  end)

  it("parse switch with default only", function()
    assert_parse_ok("switch (x) { default: y; }", {
      A.switch(A.id("x"), {
        A.default({
          A.expr_stmt(A.id("y")),
        }),
      }),
    })
  end)

  it("parse empty switch body", function()
    assert_parse_ok("switch (x) {}", {
      A.switch(A.id("x"), {}),
    })
  end)

  it("parse multiple cases with break", function()
    assert_parse_ok("switch (x) { case 1: a; break; case 2: b; break; }", {
      A.switch(A.id("x"), {
        A.case(A.num(1), {
          A.expr_stmt(A.id("a")),
          A.break_(),
        }),
        A.case(A.num(2), {
          A.expr_stmt(A.id("b")),
          A.break_(),
        }),
      }),
    })
  end)

  it("parse case fallthrough (empty consequent)", function()
    assert_parse_ok("switch (x) { case 1: case 2: break; }", {
      A.switch(A.id("x"), {
        A.case(A.num(1), {}),
        A.case(A.num(2), {
          A.break_(),
        }),
      }),
    })
  end)

  it("parse case + default + case (default in middle)", function()
    assert_parse_ok("switch (x) { case 1: a; break; default: b; break; case 2: c; break; }", {
      A.switch(A.id("x"), {
        A.case(A.num(1), {
          A.expr_stmt(A.id("a")),
          A.break_(),
        }),
        A.default({
          A.expr_stmt(A.id("b")),
          A.break_(),
        }),
        A.case(A.num(2), {
          A.expr_stmt(A.id("c")),
          A.break_(),
        }),
      }),
    })
  end)

  -- SwitchStatement: discriminant expressions

  it("parse switch discriminant is binary expression", function()
    local ast = parser.parse("switch (a + b) {}")
    assert(ast)
    local sw = ast.body[1]
    assert.are.equal("SwitchStatement", sw.type)
    assert.are.equal("BinaryExpression", sw.discriminant.type)
    assert.are.equal("+", sw.discriminant.operator)
  end)

  it("parse switch discriminant is call expression", function()
    local ast = parser.parse("switch (f()) {}")
    assert(ast)
    local sw = ast.body[1]
    assert.are.equal("CallExpression", sw.discriminant.type)
    assert.are.equal("f", sw.discriminant.callee.name)
  end)

  it("parse switch discriminant is member expression", function()
    local ast = parser.parse("switch (obj.prop) {}")
    assert(ast)
    local sw = ast.body[1]
    assert.are.equal("MemberExpression", sw.discriminant.type)
    assert.are.equal("obj", sw.discriminant.object.name)
    assert.are.equal("prop", sw.discriminant.property.name)
  end)

  it("parse switch discriminant is ternary expression", function()
    local ast = parser.parse("switch (a ? 1 : 2) {}")
    assert(ast)
    local sw = ast.body[1]
    assert.are.equal("ConditionalExpression", sw.discriminant.type)
    assert.are.equal("a", sw.discriminant.test.name)
  end)

  -- SwitchStatement: case test expressions

  it("parse case test is string literal", function()
    local ast = parser.parse('switch (x) { case "hello": break; }')
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal("StringLiteral", case.test.type)
    assert.are.equal("hello", case.test.value)
  end)

  it("parse case test is identifier", function()
    local ast = parser.parse("switch (x) { case myVar: break; }")
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal("Identifier", case.test.type)
    assert.are.equal("myVar", case.test.name)
  end)

  it("parse case test is boolean", function()
    local ast = parser.parse("switch (x) { case true: break; }")
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal("BooleanLiteral", case.test.type)
    assert.are.equal(true, case.test.value)
  end)

  it("parse case test is member expression", function()
    local ast = parser.parse("switch (x) { case obj.key: break; }")
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal("MemberExpression", case.test.type)
    assert.are.equal("obj", case.test.object.name)
    assert.are.equal("key", case.test.property.name)
  end)

  it("parse case test is computed member", function()
    local ast = parser.parse("switch (x) { case arr[0]: break; }")
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal("MemberExpression", case.test.type)
    assert.are.equal(true, case.test.computed)
    assert.are.equal("arr", case.test.object.name)
  end)

  -- SwitchStatement: case body variations

  it("parse case body with multiple statements", function()
    local ast = parser.parse("switch (x) { case 1: a; b; c; break; }")
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal(4, #case.consequent)
    assert.are.equal("a", case.consequent[1].expression.name)
    assert.are.equal("b", case.consequent[2].expression.name)
    assert.are.equal("c", case.consequent[3].expression.name)
    assert.are.equal("BreakStatement", case.consequent[4].type)
  end)

  it("parse case body with variable declaration", function()
    local ast = parser.parse("switch (x) { case 1: let y = 2; break; }")
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal("VariableDeclaration", case.consequent[1].type)
    assert.are.equal("let", case.consequent[1].kind)
    assert.are.equal("BreakStatement", case.consequent[2].type)
  end)

  it("parse case body with if/else", function()
    local ast = parser.parse("switch (x) { case 1: if (a) { b; } break; }")
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal("IfStatement", case.consequent[1].type)
    assert.are.equal("a", case.consequent[1].test.name)
    assert.are.equal("BreakStatement", case.consequent[2].type)
  end)

  it("parse case body with return", function()
    local ast = parser.parse("function f(x) { switch (x) { case 1: return x; } }")
    assert(ast)
    local case = ast.body[1].body.body[1].cases[1]
    assert.are.equal("ReturnStatement", case.consequent[1].type)
    assert.are.equal("x", case.consequent[1].argument.name)
  end)

  it("parse case body with throw", function()
    local ast = parser.parse('switch (x) { case 1: throw "err"; }')
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal("ThrowStatement", case.consequent[1].type)
    assert.are.equal("err", case.consequent[1].argument.value)
  end)

  it("parse case with empty body at end of switch", function()
    assert_parse_ok("switch (x) { case 1: }", {
      A.switch(A.id("x"), {
        A.case(A.num(1), {}),
      }),
    })
  end)

  it("parse case with empty default at end", function()
    assert_parse_ok("switch (x) { default: }", {
      A.switch(A.id("x"), {
        A.default({}),
      }),
    })
  end)

  -- SwitchStatement: default position

  it("parse default first", function()
    local ast = parser.parse("switch (x) { default: a; break; case 1: b; break; }")
    assert(ast)
    assert.are.equal(2, #ast.body[1].cases)
    assert.are.equal(nil, ast.body[1].cases[1].test)
    assert.are.equal(1, ast.body[1].cases[2].test.value)
  end)

  it("parse default last", function()
    local ast = parser.parse("switch (x) { case 1: a; break; default: b; break; }")
    assert(ast)
    assert.are.equal(2, #ast.body[1].cases)
    assert.are.equal(1, ast.body[1].cases[1].test.value)
    assert.are.equal(nil, ast.body[1].cases[2].test)
  end)

  -- BreakStatement

  it("error: bare break at top level", function()
    assert_parse_fail("break;", "break")
  end)

  it("parse break without semicolon before }", function()
    assert_parse_ok("switch (x) { case 1: break }", {
      A.switch(A.id("x"), {
        A.case(A.num(1), {
          A.break_(),
        }),
      }),
    })
  end)

  it("parse break inside while loop", function()
    local ast = parser.parse("while (true) { break; }")
    assert(ast)
    local brk = ast.body[1].body.body[1]
    assert.are.equal("BreakStatement", brk.type)
  end)

  it("parse break inside for loop", function()
    local ast = parser.parse("for (;;) { break; }")
    assert(ast)
    local brk = ast.body[1].body.body[1]
    assert.are.equal("BreakStatement", brk.type)
  end)

  it("parse break inside do...while", function()
    local ast = parser.parse("do { break; } while (true);")
    assert(ast)
    local brk = ast.body[1].body.body[1]
    assert.are.equal("BreakStatement", brk.type)
  end)

  -- ContinueStatement

  it("error: bare continue at top level", function()
    assert_parse_fail("continue;", "continue")
  end)

  it("parse continue without semicolon before }", function()
    assert_parse_ok("while (x) { continue }", {
      A.while_(
        A.id("x"),
        A.block({
          A.continue_(),
        })
      ),
    })
  end)

  it("parse continue inside while loop", function()
    local ast = parser.parse("while (true) { continue; }")
    assert(ast)
    local cont = ast.body[1].body.body[1]
    assert.are.equal("ContinueStatement", cont.type)
  end)

  it("parse continue inside for-of loop", function()
    local ast = parser.parse("for (let x of arr) { continue; }")
    assert(ast)
    local cont = ast.body[1].body.body[1]
    assert.are.equal("ContinueStatement", cont.type)
  end)

  it("parse continue inside for-in loop", function()
    local ast = parser.parse("for (let k in obj) { continue; }")
    assert(ast)
    local cont = ast.body[1].body.body[1]
    assert.are.equal("ContinueStatement", cont.type)
  end)

  it("parse continue inside C-style for loop", function()
    local ast = parser.parse("for (;;) { continue; }")
    assert(ast)
    local cont = ast.body[1].body.body[1]
    assert.are.equal("ContinueStatement", cont.type)
  end)

  it("parse continue inside do...while", function()
    local ast = parser.parse("do { continue; } while (true);")
    assert(ast)
    local cont = ast.body[1].body.body[1]
    assert.are.equal("ContinueStatement", cont.type)
  end)

  it("parse continue inside nested if within loop", function()
    local ast = parser.parse("while (x) { if (a) { continue; } b; }")
    assert(ast)
    local if_stmt = ast.body[1].body.body[1]
    assert.are.equal("IfStatement", if_stmt.type)
    local cont = if_stmt.consequent.body[1]
    assert.are.equal("ContinueStatement", cont.type)
  end)

  it("parse continue inside switch within loop", function()
    local ast = parser.parse("while (x) { switch (a) { case 1: continue; } }")
    assert(ast)
    local sw = ast.body[1].body.body[1]
    assert.are.equal("SwitchStatement", sw.type)
    local cont = sw.cases[1].consequent[1]
    assert.are.equal("ContinueStatement", cont.type)
  end)

  it("parse continue in nested loops (inner and outer)", function()
    local ast = parser.parse("while (a) { while (b) { continue; } continue; }")
    assert(ast)
    local outer = ast.body[1]
    local inner = outer.body.body[1]
    local inner_cont = inner.body.body[1]
    assert.are.equal("ContinueStatement", inner_cont.type)
    local outer_cont = outer.body.body[2]
    assert.are.equal("ContinueStatement", outer_cont.type)
  end)

  it("parse continue mixed with break in switch inside loop", function()
    local ast = parser.parse(
      "while (x) { switch (a) { case 1: continue; case 2: break; default: continue; } }"
    )
    assert(ast)
    local sw = ast.body[1].body.body[1]
    assert.are.equal("ContinueStatement", sw.cases[1].consequent[1].type)
    assert.are.equal("BreakStatement", sw.cases[2].consequent[1].type)
    assert.are.equal("ContinueStatement", sw.cases[3].consequent[1].type)
  end)

  it("parse continue after other statements", function()
    local ast = parser.parse("while (x) { a; b; continue; c; }")
    assert(ast)
    local body = ast.body[1].body.body
    assert.are.equal("ExpressionStatement", body[1].type)
    assert.are.equal("ExpressionStatement", body[2].type)
    assert.are.equal("ContinueStatement", body[3].type)
    assert.are.equal("ExpressionStatement", body[4].type)
  end)

  it("parse multiple continues in same loop body", function()
    local ast = parser.parse("while (x) { if (a) { continue; } if (b) { continue; } c; }")
    assert(ast)
    local body = ast.body[1].body.body
    assert.are.equal("ContinueStatement", body[1].consequent.body[1].type)
    assert.are.equal("ContinueStatement", body[2].consequent.body[1].type)
  end)

  it("error: continue as expression operand", function()
    assert_parse_fail("let x = continue;", nil)
  end)

  it("error: labeled continue with undefined label", function()
    assert_parse_fail("while (x) { continue foo; }", "undefined label")
  end)

  -- Integration

  it("integration: switch after variable declaration", function()
    local ast = parser.parse("let x = 1; switch (x) { case 1: break; }")
    assert(ast)
    assert.are.equal(2, #ast.body)
    assert.are.equal("VariableDeclaration", ast.body[1].type)
    assert.are.equal("SwitchStatement", ast.body[2].type)
  end)

  it("integration: switch inside function body", function()
    local ast =
      parser.parse("function f(x) { switch (x) { case 1: return x; default: return 0; } }")
    assert(ast)
    local fn = ast.body[1]
    assert.are.equal("FunctionDeclaration", fn.type)
    local sw = fn.body.body[1]
    assert.are.equal("SwitchStatement", sw.type)
    assert.are.equal(2, #sw.cases)
    assert.are.equal(1, sw.cases[1].test.value)
    assert.are.equal(nil, sw.cases[2].test)
  end)

  it("integration: switch inside while", function()
    local ast = parser.parse("while (cond) { switch (x) { case 1: break; } }")
    assert(ast)
    local sw = ast.body[1].body.body[1]
    assert.are.equal("SwitchStatement", sw.type)
  end)

  it("integration: nested switch statements", function()
    local ast = parser.parse("switch (a) { case 1: switch (b) { case 2: break; } break; }")
    assert(ast)
    local outer = ast.body[1]
    assert.are.equal("SwitchStatement", outer.type)
    assert.are.equal(1, outer.cases[1].test.value)
    local inner = outer.cases[1].consequent[1]
    assert.are.equal("SwitchStatement", inner.type)
    assert.are.equal(2, inner.cases[1].test.value)
    local brk = outer.cases[1].consequent[2]
    assert.are.equal("BreakStatement", brk.type)
  end)

  it("integration: switch inside for loop", function()
    local ast = parser.parse("for (;;) { switch (x) { case 1: break; default: break; } }")
    assert(ast)
    local sw = ast.body[1].body.body[1]
    assert.are.equal("SwitchStatement", sw.type)
    assert.are.equal(2, #sw.cases)
  end)

  it("integration: switch with complex case body", function()
    local ast = parser.parse("switch (x) { case 1: let y = 2; if (y > 0) { y; } break; }")
    assert(ast)
    local case = ast.body[1].cases[1]
    assert.are.equal(3, #case.consequent)
    assert.are.equal("VariableDeclaration", case.consequent[1].type)
    assert.are.equal("IfStatement", case.consequent[2].type)
    assert.are.equal("BreakStatement", case.consequent[3].type)
  end)

  it("error: break inside if (not in loop or switch)", function()
    assert_parse_fail("if (x) { break; }", "break")
  end)

  it("error: continue inside if (not in loop)", function()
    assert_parse_fail("if (x) { continue; }", "continue")
  end)

  it("error: break inside function declaration", function()
    assert_parse_fail("function f() { break; }", "break")
  end)

  it("error: continue inside function declaration", function()
    assert_parse_fail("function f() { continue; }", "continue")
  end)

  it("error: continue inside bare switch (not in loop)", function()
    assert_parse_fail("switch (x) { case 1: continue; }", "continue")
  end)

  it("error: break inside function expression", function()
    assert_parse_fail("let f = function() { break; };", "break")
  end)

  it("error: continue inside function expression", function()
    assert_parse_fail("let f = function() { continue; };", "continue")
  end)

  it("error: break inside arrow function", function()
    assert_parse_fail("let f = () => { break; };", "break")
  end)

  it("error: continue inside arrow function", function()
    assert_parse_fail("let f = () => { continue; };", "continue")
  end)

  it("ok: break in while loop", function()
    assert_parse_ok("while (true) { break; }", {
      A.while_(A.bool(true), A.block({ A.break_() })),
    })
  end)

  it("ok: continue in while loop", function()
    assert_parse_ok("while (true) { continue; }", {
      A.while_(A.bool(true), A.block({ A.continue_() })),
    })
  end)

  it("ok: break in for loop", function()
    assert_parse_ok("for (;;) { break; }", {
      A.for_(nil, nil, nil, A.block({ A.break_() })),
    })
  end)

  it("ok: continue in for loop", function()
    assert_parse_ok("for (;;) { continue; }", {
      A.for_(nil, nil, nil, A.block({ A.continue_() })),
    })
  end)

  it("ok: break in do-while", function()
    assert_parse_ok("do { break; } while (true);", {
      A.do_while(A.block({ A.break_() }), A.bool(true)),
    })
  end)

  it("ok: continue in do-while", function()
    assert_parse_ok("do { continue; } while (true);", {
      A.do_while(A.block({ A.continue_() }), A.bool(true)),
    })
  end)

  it("ok: break in switch (no loop)", function()
    assert_parse_ok("switch (x) { case 1: break; }", {
      A.switch(A.id("x"), {
        A.case(A.num(1), { A.break_() }),
      }),
    })
  end)

  it("ok: continue in switch inside loop", function()
    assert_parse_ok("while (x) { switch (a) { case 1: continue; } }", {
      A.while_(
        A.id("x"),
        A.block({
          A.switch(A.id("a"), {
            A.case(A.num(1), { A.continue_() }),
          }),
        })
      ),
    })
  end)

  it("ok: break in nested loop", function()
    assert_parse_ok("while (a) { for (;;) { break; } }", {
      A.while_(
        A.id("a"),
        A.block({
          A.for_(nil, nil, nil, A.block({ A.break_() })),
        })
      ),
    })
  end)

  it("ok: break/continue inside if within loop", function()
    assert_parse_ok("while (x) { if (a) { break; } if (b) { continue; } }", {
      A.while_(
        A.id("x"),
        A.block({
          A.if_(A.id("a"), A.block({ A.break_() })),
          A.if_(A.id("b"), A.block({ A.continue_() })),
        })
      ),
    })
  end)

  it("ok: break/continue reset across function boundary", function()
    local ast = parser.parse("while (x) { function f() { } break; }")
    assert(ast)
    assert.are.equal(1, #ast.body)
    assert.are.equal("WhileStatement", ast.body[1].type)
    assert.are.equal(2, #ast.body[1].body.body)
    assert.are.equal("FunctionDeclaration", ast.body[1].body.body[1].type)
    assert.are.equal("BreakStatement", ast.body[1].body.body[2].type)
  end)

  it("ok: break in switch inside loop (both valid)", function()
    assert_parse_ok("while (x) { switch (a) { case 1: break; } }", {
      A.while_(
        A.id("x"),
        A.block({
          A.switch(A.id("a"), {
            A.case(A.num(1), { A.break_() }),
          }),
        })
      ),
    })
  end)

  it("error: break in nested function inside loop", function()
    assert_parse_fail("while (x) { function f() { break; } }", "break")
  end)

  it("error: continue in nested function inside loop", function()
    assert_parse_fail("while (x) { function f() { continue; } }", "continue")
  end)

  -- parse_tokens isolation

  local function tok_constructor(type, value, line, col)
    return { type = type, value = value, line = line or 1, col = col or 1 }
  end

  it("parse_tokens: minimal switch", function()
    local tokens = {
      tok_constructor(TK.SWITCH, "switch"),
      tok_constructor(TK.LPAREN),
      tok_constructor(TK.IDENTIFIER, "x"),
      tok_constructor(TK.RPAREN),
      tok_constructor(TK.LBRACE),
      tok_constructor(TK.CASE, "case"),
      tok_constructor(TK.NUMBER, 1),
      tok_constructor(TK.COLON),
      tok_constructor(TK.BREAK, "break"),
      tok_constructor(TK.SEMICOLON),
      tok_constructor(TK.RBRACE),
      tok_constructor(TK.EOF),
    }
    local ast = parser.parse_tokens(tokens)
    P.assert_contains(
      ast,
      A.program({
        A.switch(A.id("x"), {
          A.case(A.num(1), {
            A.break_(),
          }),
        }),
      })
    )
  end)

  it("parse_tokens: break statement at top level fails", function()
    local tokens = {
      tok_constructor(TK.BREAK, "break"),
      tok_constructor(TK.SEMICOLON),
      tok_constructor(TK.EOF),
    }
    local ast, err = parser.parse_tokens(tokens)
    assert(ast == nil, "expected parse failure for bare break")
    assert(err ~= nil, "expected error for bare break")
  end)

  it("parse_tokens: continue statement at top level fails", function()
    local tokens = {
      tok_constructor(TK.CONTINUE, "continue"),
      tok_constructor(TK.SEMICOLON),
      tok_constructor(TK.EOF),
    }
    local ast, err = parser.parse_tokens(tokens)
    assert(ast == nil, "expected parse failure for bare continue")
    assert(err ~= nil, "expected error for bare continue")
  end)
end)
