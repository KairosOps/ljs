-- Characterization tests for the analysis.lua AST walkers.
--
-- These tests lock the CURRENT behaviour of each public walker before the
-- `ljs.traversal` port (#1075). They parse representative JS snippets and
-- assert the documented boundary semantics:
--   - function / loop / switch barriers (with the arrow-function exception),
--   - property-key skipping (non-computed member property & object key are not
--     references),
--   - computed forms (which ARE references),
--   - CatchClause parameter shadowing,
--   - switch-body break suppression for control-flow analysis.
--
-- Per the refactor contract, these tests are the oracle: if a port makes one
-- fail, the port is wrong, not the test.
local parser = require("ljs.parser")
local analysis = require("ljs.analysis")

local function parse_first(src)
  local ast, err = parser.parse(src)
  if not ast then
    error(string.format("parse failed for %q: %s", src, tostring(err)), 0)
  end
  return ast.body[1]
end

-- Return the BlockStatement body of the first top-level function.
local function fn_body(src)
  return parse_first(src).body
end

-- Return the BlockStatement body of the first top-level loop.
local function loop_body(src)
  return parse_first(src).body
end

-- Read the `_ljs_cf` tag off a transformed throw node.
local function cf_kind(throw_node)
  if throw_node.type ~= "ThrowStatement" then
    return nil
  end
  for _, p in ipairs(throw_node.argument.properties) do
    if p.key.name == "_ljs_cf" then
      return p.value.value
    end
  end
  return nil
end

describe("analysis walkers (characterization)", function()
  describe("references_identifier", function()
    it("finds a bare identifier reference", function()
      assert.is_true(analysis.references_identifier(fn_body("function f() { x; }"), "x"))
    end)

    it("stops at a nested function boundary", function()
      assert.is_false(
        analysis.references_identifier(fn_body("function f() { function g() { x; } }"), "x")
      )
    end)

    it("stops at a nested arrow function boundary", function()
      -- arrows establish their own scope → references_identifier does NOT cross them
      assert.is_false(
        analysis.references_identifier(fn_body("function f() { (() => { x; }); }"), "x")
      )
    end)

    it("does not match a non-computed member property", function()
      assert.is_false(
        analysis.references_identifier(fn_body("function f() { obj.x; }"), "x")
      )
    end)

    it("matches a computed member property", function()
      assert.is_true(analysis.references_identifier(fn_body("function f() { obj[x]; }"), "x"))
    end)

    it("does not match a non-computed object literal key", function()
      assert.is_false(analysis.references_identifier(fn_body("function f() { ({ x: 1 }); }"), "x"))
    end)

    it("matches a computed object literal key", function()
      assert.is_true(analysis.references_identifier(fn_body("function f() { ({ [x]: 1 }); }"), "x"))
    end)

    it("does not recurse into a shadowing catch parameter", function()
      -- catch (x) shadows `x`: the body's `x` refers to the catch binding.
      assert.is_false(
        analysis.references_identifier(fn_body("function f() { try {} catch (x) { x; } }"), "x")
      )
    end)

    it("recurses into a catch body when the param shadows a different name", function()
      -- catch (x) does not shadow `y`; body's `y` is found.
      assert.is_true(
        analysis.references_identifier(fn_body("function f() { try {} catch (x) { y; } }"), "y")
      )
    end)

    it("finds a reference in a catch body (non-shadowing param)", function()
      assert.is_true(
        analysis.references_identifier(fn_body("function f() { try {} catch (e) { x; } }"), "x")
      )
    end)

    it("does not recurse when an object-pattern catch param shadows the name", function()
      -- catch ({x}) shadows `x`: the body's `x` refers to the catch binding.
      assert.is_false(
        analysis.references_identifier(fn_body("function f() { try {} catch ({x}) { x; } }"), "x")
      )
    end)

    it("does not recurse when an array-pattern catch param shadows the name", function()
      -- catch ([a, b]) shadows `a`: the body's `a` refers to the catch binding.
      assert.is_false(
        analysis.references_identifier(fn_body("function f() { try {} catch ([a, b]) { a; } }"), "a")
      )
    end)

    it("recurses into a destructured catch body when the name is not bound", function()
      -- catch ({x}) does not shadow `y`; body's `y` is found.
      assert.is_true(
        analysis.references_identifier(fn_body("function f() { try {} catch ({x}) { y; } }"), "y")
      )
    end)

    it("returns false on a non-table node", function()
      assert.is_false(analysis.references_identifier(nil, "x"))
    end)
  end)

  describe("body_references_arguments", function()
    it("finds a bare `arguments` reference", function()
      assert.is_true(analysis.body_references_arguments(fn_body("function f() { arguments; }")))
    end)

    it("stops at a nested function boundary", function()
      assert.is_false(
        analysis.body_references_arguments(fn_body("function f() { function g() { arguments; } }"))
      )
    end)

    it("does NOT stop at a nested arrow (arrows inherit `arguments`)", function()
      assert.is_true(
        analysis.body_references_arguments(fn_body("function f() { (() => { arguments; }); }"))
      )
    end)

    it("does not match a non-computed member property", function()
      assert.is_false(
        analysis.body_references_arguments(fn_body("function f() { obj.arguments; }"))
      )
    end)

    it("matches a computed member property", function()
      assert.is_true(
        analysis.body_references_arguments(fn_body("function f() { obj[arguments]; }"))
      )
    end)
  end)

  describe("body_uses_this", function()
    it("finds a bare `this`", function()
      assert.is_true(analysis.body_uses_this(fn_body("function f() { this; }")))
    end)

    it("finds `super`", function()
      assert.is_true(analysis.body_uses_this(fn_body("function f() { super.foo(); }")))
    end)

    it("stops at a nested function boundary", function()
      assert.is_false(analysis.body_uses_this(fn_body("function f() { function g() { this; } }")))
    end)

    it("does NOT stop at a nested arrow (arrows inherit `this`)", function()
      assert.is_true(analysis.body_uses_this(fn_body("function f() { (() => this); }")))
    end)

    it("returns false when neither this nor super is used", function()
      assert.is_false(analysis.body_uses_this(fn_body("function f() { x; }")))
    end)
  end)

  describe("body_has_direct_eval", function()
    it("finds a direct eval call", function()
      assert.is_true(analysis.body_has_direct_eval(fn_body("function f() { eval(y); }")))
    end)

    it("stops at a nested function boundary", function()
      assert.is_false(
        analysis.body_has_direct_eval(fn_body("function f() { function g() { eval(y); } }"))
      )
    end)

    it("stops at a nested arrow boundary (all functions are barriers)", function()
      assert.is_false(
        analysis.body_has_direct_eval(fn_body("function f() { (() => { eval(y); }); }"))
      )
    end)

    it("does not treat `obj.eval(...)` as direct eval", function()
      assert.is_false(analysis.body_has_direct_eval(fn_body("function f() { obj.eval(y); }")))
    end)

    it("does not treat a bare `eval` identifier as a direct eval call", function()
      assert.is_false(analysis.body_has_direct_eval(fn_body("function f() { eval; }")))
    end)
  end)

  describe("has_continue", function()
    it("finds a continue in the loop body", function()
      assert.is_true(analysis.has_continue(loop_body("while(true) { continue; }")))
    end)

    it("stops at a nested loop (its continue targets the nested loop)", function()
      assert.is_false(
        analysis.has_continue(loop_body("while(true) { for(;;) { continue; } }"))
      )
    end)

    it("stops at a nested function boundary", function()
      -- continue lives in an inner loop inside a function nested in the outer loop;
      -- the function boundary hides it from the outer loop body.
      assert.is_false(
        analysis.has_continue(
          loop_body("while(true) { (function() { while(false) { continue; } }); }")
        )
      )
    end)

    it("returns false when there is no continue", function()
      assert.is_false(analysis.has_continue(loop_body("while(true) { x; }")))
    end)
  end)

  describe("has_continue_for", function()
    it("matches an unlabeled continue with empty labels", function()
      assert.is_true(analysis.has_continue_for(loop_body("while(true) { continue; }"), {}))
    end)

    it("stops at a nested loop when no labels are given", function()
      assert.is_false(
        analysis.has_continue_for(loop_body("while(true) { for(;;) { continue; } }"), {})
      )
    end)

    it("matches a labeled continue whose label is in the set", function()
      local labelled = parse_first("foo: while(true) { continue foo; }")
      local block = labelled.body.body
      assert.is_true(analysis.has_continue_for(block, { "foo" }))
    end)

    it("does not match a labeled continue whose label is absent", function()
      local labelled = parse_first("foo: while(true) { continue foo; }")
      local block = labelled.body.body
      assert.is_false(analysis.has_continue_for(block, { "other" }))
    end)

    it("matches an unlabeled continue even alongside a non-matching label set", function()
      -- unlabeled continue always matches regardless of labels
      assert.is_true(
        analysis.has_continue_for(loop_body("while(true) { continue; }"), { "foo" })
      )
    end)
  end)

  describe("detect_control_flow", function()
    it("detects an unlabeled break", function()
      local cf = analysis.detect_control_flow(loop_body("while(true) { break; }"))
      assert.is_truthy(cf)
      assert.is_true(cf.break_)
      assert.is_true(cf.break_unlabeled)
      assert.is_nil(cf.break_labeled)
    end)

    it("detects a labeled break", function()
      local labelled = parse_first("foo: while(true) { break foo; }")
      local cf = analysis.detect_control_flow(labelled.body.body)
      assert.is_true(cf.break_)
      assert.is_truthy(cf.break_labeled)
      assert.is_true(cf.break_labeled.foo)
      assert.is_nil(cf.break_unlabeled)
    end)

    it("detects an unlabeled continue", function()
      local cf = analysis.detect_control_flow(loop_body("while(true) { continue; }"))
      assert.is_true(cf.continue_)
      assert.is_true(cf.continue_unlabeled)
    end)

    it("detects a return", function()
      local cf = analysis.detect_control_flow(fn_body("function f() { return y; }"))
      assert.is_true(cf.return_)
    end)

    it("returns nil when nothing escapes", function()
      assert.is_nil(analysis.detect_control_flow(fn_body("function f() { x; }")))
    end)

    it("suppresses a break inside a switch body", function()
      local sw = parse_first("switch(x) { case 1: break; }")
      assert.is_nil(analysis.detect_control_flow(sw))
    end)

    it("still detects a return inside a switch body", function()
      local sw = parse_first("switch(x) { case 1: return y; }")
      local cf = analysis.detect_control_flow(sw)
      assert.is_truthy(cf)
      assert.is_true(cf.return_)
      assert.is_nil(cf.break_)
    end)

    it("treats a loop as a barrier (its break does not escape)", function()
      local loop = parse_first("while(true) { break; }")
      assert.is_nil(analysis.detect_control_flow(loop))
    end)

    it("treats a function as a barrier (its return does not escape)", function()
      assert.is_nil(analysis.detect_control_flow(parse_first("function f() { return y; }")))
    end)

    it("accumulates multiple escaping effects", function()
      -- both a return and a break escape the loop body (block) to the loop
      local cf = analysis.detect_control_flow(loop_body("while(true) { if (x) { return y; } break; }"))
      assert.is_true(cf.return_)
      assert.is_true(cf.break_)
    end)
  end)

  describe("transform_control_flow", function()
    it("rewrites a break into a tagged throw", function()
      local out = analysis.transform_control_flow(loop_body("while(true) { break; }"))
      assert.are.equal("ThrowStatement", out.body[1].type)
      assert.are.equal("break", cf_kind(out.body[1]))
    end)

    it("rewrites a continue into a tagged throw", function()
      local out = analysis.transform_control_flow(loop_body("while(true) { continue; }"))
      assert.are.equal("ThrowStatement", out.body[1].type)
      assert.are.equal("continue", cf_kind(out.body[1]))
    end)

    it("rewrites a return into a tagged throw carrying the value", function()
      local out = analysis.transform_control_flow(fn_body("function f() { return y; }"))
      local ret = out.body[1]
      assert.are.equal("ThrowStatement", ret.type)
      assert.are.equal("return", cf_kind(ret))
      local has_value = false
      for _, p in ipairs(ret.argument.properties) do
        if p.key.name == "_ljs_v" then
          has_value = true
        end
      end
      assert.is_true(has_value)
    end)

    it("preserves a label on a rewritten break", function()
      local labelled = parse_first("foo: while(true) { break foo; }")
      local out = analysis.transform_control_flow(labelled.body.body)
      local br = out.body[1]
      assert.are.equal("ThrowStatement", br.type)
      local lbl = nil
      for _, p in ipairs(br.argument.properties) do
        if p.key.name == "_ljs_lbl" then
          lbl = p.value.value
        end
      end
      assert.are.equal("foo", lbl)
    end)

    it("preserves a break inside a switch body", function()
      local sw = parse_first("switch(x) { case 1: break; }")
      local out = analysis.transform_control_flow(sw)
      -- navigate to the break inside the (copied) switch
      local br = out.cases[1].consequent[1]
      assert.are.equal("BreakStatement", br.type)
    end)

    it("leaves a loop node untouched (barrier)", function()
      local loop = parse_first("while(true) { break; }")
      local out = analysis.transform_control_flow(loop)
      assert.are.equals(loop, out)
    end)

    it("leaves a function node untouched (barrier)", function()
      local fn_decl = parse_first("function f() { return y; }")
      local out = analysis.transform_control_flow(fn_decl)
      assert.are.equals(fn_decl, out)
    end)

    it("does not mutate the original tree", function()
      local block = loop_body("while(true) { break; }")
      local original_type = block.body[1].type
      analysis.transform_control_flow(block)
      assert.are.equal(original_type, block.body[1].type)
    end)
  end)
end)
