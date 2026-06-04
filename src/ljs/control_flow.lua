--- Control flow analysis and transformation for the transpiler.
-- Detects and transforms break/continue/return for try/catch/finally lowering
-- and loop continuation.
--
-- Exports: has_continue, has_continue_for, body_ends_unconditionally,
-- detect_control_flow, transform_control_flow, sentinel_handler.
local M = {}

local ast = require("ljs.ast")
local cg = require("ljs.codegen")

local DUMMY_TOKEN = { line = 0, col = 0 }

--- Check whether an AST subtree contains a ContinueStatement.
-- Stops at loop and function boundaries (each loop handles its own continue).
-- @param node (table|nil) AST node
-- @return (boolean) true if a ContinueStatement exists in the subtree
function M.has_continue(node)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_CONTINUE_STATEMENT then
    return true
  end
  if
    node.type == ast.TYPE_WHILE_STATEMENT
    or node.type == ast.TYPE_FOR_OF_STATEMENT
    or node.type == ast.TYPE_FOR_IN_STATEMENT
    or node.type == ast.TYPE_FOR_STATEMENT
    or node.type == ast.TYPE_DO_WHILE_STATEMENT
  then
    return false
  end
  if
    node.type == ast.TYPE_FUNCTION_DECLARATION
    or node.type == ast.TYPE_FUNCTION_EXPRESSION
    or node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return false
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if M.has_continue(v) then
        return true
      end
    end
  end
  return false
end

function M.has_continue_for(node, loop_labels)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_CONTINUE_STATEMENT then
    if node.label then
      for _, lbl in ipairs(loop_labels) do
        if lbl == node.label then
          return true
        end
      end
      return false
    end
    return true
  end
  if
    node.type == ast.TYPE_WHILE_STATEMENT
    or node.type == ast.TYPE_FOR_OF_STATEMENT
    or node.type == ast.TYPE_FOR_IN_STATEMENT
    or node.type == ast.TYPE_FOR_STATEMENT
    or node.type == ast.TYPE_DO_WHILE_STATEMENT
  then
    if #loop_labels == 0 then
      return false
    end
    for _, v in pairs(node) do
      if type(v) == "table" then
        if M.has_continue_for(v, loop_labels) then
          return true
        end
      end
    end
    return false
  end
  if
    node.type == ast.TYPE_FUNCTION_DECLARATION
    or node.type == ast.TYPE_FUNCTION_EXPRESSION
    or node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return false
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if M.has_continue_for(v, loop_labels) then
        return true
      end
    end
  end
  return false
end

function M.body_ends_unconditionally(node)
  if not node or type(node) ~= "table" then
    return false
  end
  local stmts
  if node.type == ast.TYPE_BLOCK_STATEMENT then
    stmts = node.body
  else
    stmts = { node }
  end
  if not stmts or #stmts == 0 then
    return false
  end
  local last = stmts[#stmts]
  return last.type == ast.TYPE_BREAK_STATEMENT
    or last.type == ast.TYPE_RETURN_STATEMENT
    or last.type == ast.TYPE_THROW_STATEMENT
end

-- Detect break/continue/return that would cross a pcall function boundary.
-- Stops at loop boundaries (for break/continue) and function boundaries.
-- @param node (table|nil) AST node
-- @param in_switch (boolean|nil) true when inside a SwitchStatement (break exits switch, not loop)
-- @return (table|nil) { break, continue, return } flags, or nil if none
function M.detect_control_flow(node, in_switch)
  if not node or type(node) ~= "table" then
    return nil
  end
  local t = node.type
  if t == ast.TYPE_BREAK_STATEMENT then
    if in_switch then
      return nil
    end
    local result = { break_ = true }
    if node.label then
      result.break_labeled = { [node.label] = true }
    else
      result.break_unlabeled = true
    end
    return result
  end
  if t == ast.TYPE_CONTINUE_STATEMENT then
    local result = { continue_ = true }
    if node.label then
      result.continue_labeled = { [node.label] = true }
    else
      result.continue_unlabeled = true
    end
    return result
  end
  if t == ast.TYPE_RETURN_STATEMENT then
    return { return_ = true }
  end
  if
    t == ast.TYPE_WHILE_STATEMENT
    or t == ast.TYPE_FOR_OF_STATEMENT
    or t == ast.TYPE_FOR_IN_STATEMENT
    or t == ast.TYPE_FOR_STATEMENT
    or t == ast.TYPE_DO_WHILE_STATEMENT
  then
    return nil
  end
  if
    t == ast.TYPE_FUNCTION_DECLARATION
    or t == ast.TYPE_FUNCTION_EXPRESSION
    or t == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return nil
  end
  local child_in_switch = in_switch or t == ast.TYPE_SWITCH_STATEMENT
  local result = nil
  for _, v in pairs(node) do
    if type(v) == "table" then
      local inner = M.detect_control_flow(v, child_in_switch)
      if inner then
        if not result then
          result = {}
        end
        if inner.break_ then
          result.break_ = true
        end
        if inner.continue_ then
          result.continue_ = true
        end
        if inner.return_ then
          result.return_ = true
        end
        if inner.break_unlabeled then
          result.break_unlabeled = true
        end
        if inner.continue_unlabeled then
          result.continue_unlabeled = true
        end
        if inner.break_labeled then
          result.break_labeled = result.break_labeled or {}
          for lbl in pairs(inner.break_labeled) do
            result.break_labeled[lbl] = true
          end
        end
        if inner.continue_labeled then
          result.continue_labeled = result.continue_labeled or {}
          for lbl in pairs(inner.continue_labeled) do
            result.continue_labeled[lbl] = true
          end
        end
      end
    end
  end
  return result
end

--- Deep-clone an AST subtree, replacing break/continue/return with throw-sentinel.
-- Stops at loop boundaries (for break/continue) and function boundaries.
-- @param node (table|nil) AST node
-- @param in_switch (boolean|nil) true when inside a SwitchStatement (break exits switch, not loop)
-- @return (table|nil) transformed node
function M.transform_control_flow(node, in_switch)
  if not node or type(node) ~= "table" then
    return node
  end
  local t = node.type
  if t == ast.TYPE_BREAK_STATEMENT then
    if in_switch then
      return node
    end
    local props = {
      ast.property(
        ast.identifier("_ljs_cf", DUMMY_TOKEN),
        ast.string_literal("break", DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      ),
    }
    if node.label then
      props[#props + 1] = ast.property(
        ast.identifier("_ljs_lbl", DUMMY_TOKEN),
        ast.string_literal(node.label, DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      )
    end
    return ast.throw_statement(ast.object_expression(props, DUMMY_TOKEN), DUMMY_TOKEN)
  end
  if t == ast.TYPE_CONTINUE_STATEMENT then
    local props = {
      ast.property(
        ast.identifier("_ljs_cf", DUMMY_TOKEN),
        ast.string_literal("continue", DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      ),
    }
    if node.label then
      props[#props + 1] = ast.property(
        ast.identifier("_ljs_lbl", DUMMY_TOKEN),
        ast.string_literal(node.label, DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      )
    end
    return ast.throw_statement(ast.object_expression(props, DUMMY_TOKEN), DUMMY_TOKEN)
  end
  if t == ast.TYPE_RETURN_STATEMENT then
    local props = {
      ast.property(
        ast.identifier("_ljs_cf", DUMMY_TOKEN),
        ast.string_literal("return", DUMMY_TOKEN),
        false,
        DUMMY_TOKEN
      ),
    }
    if node.argument then
      props[#props + 1] =
        ast.property(ast.identifier("_ljs_v", DUMMY_TOKEN), node.argument, false, DUMMY_TOKEN)
    end
    return ast.throw_statement(ast.object_expression(props, DUMMY_TOKEN), DUMMY_TOKEN)
  end
  if
    t == ast.TYPE_WHILE_STATEMENT
    or t == ast.TYPE_FOR_OF_STATEMENT
    or t == ast.TYPE_FOR_IN_STATEMENT
    or t == ast.TYPE_FOR_STATEMENT
    or t == ast.TYPE_DO_WHILE_STATEMENT
  then
    return node
  end
  if
    t == ast.TYPE_FUNCTION_DECLARATION
    or t == ast.TYPE_FUNCTION_EXPRESSION
    or t == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return node
  end
  local child_in_switch = in_switch or t == ast.TYPE_SWITCH_STATEMENT
  local copy = {}
  for k, v in pairs(node) do
    if type(v) == "table" then
      copy[k] = M.transform_control_flow(v, child_in_switch)
    else
      copy[k] = v
    end
  end
  return copy
end

--- Generate post-pcall sentinel check code.
-- Checks if pcall error is a control-flow sentinel and re-emits it.
-- @param indent (number) indentation level
-- @return (string) Lua code for sentinel handling
function M.sentinel_handler(indent, err_var, cf, rethrow, ctx)
  err_var = err_var or "err"
  local outer_test = cg.binop(
    "and",
    cg.binop("==", cg.call("type", { err_var }), cg.string("table")),
    cg.call("rawget", { err_var, cg.string("_ljs_cf") })
  )
  local inner_body = ""
  if cf.break_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("break")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      if cf.break_unlabeled then
        local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop(
              "and",
              cg.binop("==", cf_val, cg.string("break")),
              cg.binop("==", lbl_val, cg.nil_val())
            ),
            cg.break_stmt(indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
      if cf.break_labeled then
        local targets_map = ctx._label_targets or {}
        for label in pairs(cf.break_labeled) do
          local targets = targets_map[label]
          if targets then
            local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
            inner_body = inner_body
              .. cg.if_stmt(
                cg.binop(
                  "and",
                  cg.binop("==", cf_val, cg.string("break")),
                  cg.binop("==", lbl_val, cg.string(label))
                ),
                cg.goto_stmt(targets.brk, indent + 2),
                nil,
                nil,
                indent + 1
              )
          end
        end
      end
      if not cf.break_unlabeled and not cf.break_labeled then
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop("==", cf_val, cg.string("break")),
            cg.break_stmt(indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
    end
  end
  if cf.continue_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("continue")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      if cf.continue_unlabeled then
        local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop(
              "and",
              cg.binop("==", cf_val, cg.string("continue")),
              cg.binop("==", lbl_val, cg.nil_val())
            ),
            cg.goto_stmt("_continue", indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
      if cf.continue_labeled then
        local targets_map = ctx._label_targets or {}
        for label in pairs(cf.continue_labeled) do
          local targets = targets_map[label]
          if targets then
            local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
            inner_body = inner_body
              .. cg.if_stmt(
                cg.binop(
                  "and",
                  cg.binop("==", cf_val, cg.string("continue")),
                  cg.binop("==", lbl_val, cg.string(label))
                ),
                cg.goto_stmt(targets.cont, indent + 2),
                nil,
                nil,
                indent + 1
              )
          end
        end
      end
      if not cf.continue_unlabeled and not cf.continue_labeled then
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop("==", cf_val, cg.string("continue")),
            cg.goto_stmt("_continue", indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
    end
  end
  if cf.return_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("return")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("return")),
          cg.return_stmt(cg.call("rawget", { err_var, cg.string("_ljs_v") }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    end
  end
  if rethrow then
    inner_body = inner_body .. cg.expr_stmt(cg.call("error", { err_var, "0" }), indent + 1)
  end
  return cg.if_stmt(outer_test, inner_body, nil, nil, indent)
end

return M
