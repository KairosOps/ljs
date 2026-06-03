local T = require("test.ljs_test")
local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local test, assert_eq, assert_table_eq = T.test, T.assert_eq, T.assert_table_eq
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail
local parser = P.parser

test("parse labelled statement wrapping for loop", function()
  assert_parse_ok("outer: for (;;) { break outer; }", {
    A.labelled(
      "outer",
      A.for_(
        nil,
        nil,
        nil,
        A.block({
          A.break_("outer"),
        })
      )
    ),
  })
end)

test("parse labelled break with label field", function()
  local ast = parser.parse("outer: for (;;) { break outer; }")
  assert(ast)
  local labelled = ast.body[1]
  assert_eq(labelled.type, "LabelledStatement")
  assert_eq(labelled.label, "outer")
  local brk = labelled.body.body.body[1]
  assert_eq(brk.type, "BreakStatement")
  assert_eq(brk.label, "outer")
end)

test("parse labelled continue", function()
  assert_parse_ok("outer: for (;;) { continue outer; }", {
    A.labelled(
      "outer",
      A.for_(
        nil,
        nil,
        nil,
        A.block({
          A.continue_("outer"),
        })
      )
    ),
  })
end)

test("parse nested labels", function()
  assert_parse_ok("a: b: for (;;) { break a; }", {
    A.labelled(
      "a",
      A.labelled(
        "b",
        A.for_(
          nil,
          nil,
          nil,
          A.block({
            A.break_("a"),
          })
        )
      )
    ),
  })
end)

test("parse labelled while loop", function()
  assert_parse_ok("loop: while (x) { break loop; }", {
    A.labelled(
      "loop",
      A.while_(
        A.id("x"),
        A.block({
          A.break_("loop"),
        })
      )
    ),
  })
end)

test("unlabeled break/continue have nil label", function()
  local ast = parser.parse("for (;;) { break; continue; }")
  assert(ast)
  local brk = ast.body[1].body.body[1]
  assert_eq(brk.type, "BreakStatement")
  assert_eq(brk.label, nil)
  local cont = ast.body[1].body.body[2]
  assert_eq(cont.type, "ContinueStatement")
  assert_eq(cont.label, nil)
end)

test("error: break nonexistent label", function()
  assert_parse_fail("outer: for (;;) { break nonexistent; }", "undefined label")
end)

test("error: continue label not on iteration statement", function()
  assert_parse_fail("outer: for (;;) { inner: { continue inner; } }", "iteration")
end)

test("error: duplicate label", function()
  assert_parse_fail("a: a: for (;;) { break a; }", "duplicate")
end)

test("label scope: labels don't leak across function boundary", function()
  assert_parse_fail("function f() { outer: for (;;) { } } break outer;", "undefined label")
end)

test("label scope: labels don't leak across function boundary (break inside)", function()
  assert_parse_fail("outer: for (;;) { function f() { break outer; } }", "undefined label")
end)

test("break label from plain block is valid", function()
  assert_parse_ok("lbl: { break lbl; }", {
    A.labelled(
      "lbl",
      A.block({
        A.break_("lbl"),
      })
    ),
  })
end)

test("parse labelled do-while", function()
  assert_parse_ok("loop: do { break loop; } while (x);", {
    A.labelled(
      "loop",
      A.do_while(
        A.block({
          A.break_("loop"),
        }),
        A.id("x")
      )
    ),
  })
end)

test("parse labelled switch with break", function()
  assert_parse_ok("s: switch (x) { case 1: break s; }", {
    A.labelled(
      "s",
      A.switch(A.id("x"), {
        A.case(A.num(1), { A.break_("s") }),
      })
    ),
  })
end)

test("parse labelled for-of", function()
  assert_parse_ok("loop: for (let x of arr) { break loop; }", {
    A.labelled(
      "loop",
      A.for_of(
        A.let("x"),
        A.id("arr"),
        A.block({
          A.break_("loop"),
        })
      )
    ),
  })
end)

test("parse labelled for-in", function()
  assert_parse_ok("loop: for (let k in obj) { break loop; }", {
    A.labelled(
      "loop",
      A.for_in(
        A.let("k"),
        A.id("obj"),
        A.block({
          A.break_("loop"),
        })
      )
    ),
  })
end)

test("continue on labelled iteration from nested loop", function()
  assert_parse_ok("outer: for (;;) { for (;;) { continue outer; } }", {
    A.labelled(
      "outer",
      A.for_(
        nil,
        nil,
        nil,
        A.block({
          A.for_(
            nil,
            nil,
            nil,
            A.block({
              A.continue_("outer"),
            })
          ),
        })
      )
    ),
  })
end)

test("error: unlabeled break at top level", function()
  assert_parse_fail("break;", "break")
end)
