--- Control flow analysis and transformation for the transpiler.
-- Pure AST-walking functions that detect and transform break/continue/return
-- for try/catch/finally lowering and loop continuation.
--
-- All functions operate on the AST produced by `ljs.parser` and use type
-- constants from `ljs.ast`. `sentinel_handler` also uses `ljs.codegen` to
-- emit Lua syntax nodes.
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

function M.references_identifier(node, name)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_IDENTIFIER and node.name == name then
    return true
  end
  if
    node.type == ast.TYPE_FUNCTION_DECLARATION
    or node.type == ast.TYPE_FUNCTION_EXPRESSION
    or node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return false
  end
  if node.type == ast.TYPE_MEMBER_EXPRESSION and not node.computed then
    return M.references_identifier(node.object, name)
  end
  if node.type == ast.TYPE_PROPERTY and not node.computed then
    return M.references_identifier(node.value, name)
  end
  if node.type == ast.TYPE_CATCH_CLAUSE then
    if node.param and node.param.name == name then
      return false
    end
    return M.references_identifier(node.body, name)
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if M.references_identifier(v, name) then
        return true
      end
    end
  end
  return false
end

function M.extract_binding_names(target, out)
  out = out or {}
  if not target then
    return out
  end
  if target.type == ast.TYPE_IDENTIFIER then
    out[#out + 1] = target.name
  elseif target.type == ast.TYPE_OBJECT_PATTERN then
    for _, prop in ipairs(target.properties) do
      if prop.type == ast.TYPE_REST_ELEMENT then
        M.extract_binding_names(prop.argument, out)
      else
        M.extract_binding_names(prop.value, out)
      end
    end
  elseif target.type == ast.TYPE_ARRAY_PATTERN then
    for _, elem in ipairs(target.elements) do
      M.extract_binding_names(elem, out)
    end
  elseif target.type == ast.TYPE_ASSIGNMENT_PATTERN then
    M.extract_binding_names(target.left, out)
  elseif target.type == ast.TYPE_REST_ELEMENT then
    M.extract_binding_names(target.argument, out)
  end
  return out
end

function M.check_sequential_tdz(pattern, not_initialized)
  if not pattern or type(pattern) ~= "table" then
    return
  end
  if pattern.type == ast.TYPE_ASSIGNMENT_PATTERN then
    for name, _ in pairs(not_initialized) do
      if M.references_identifier(pattern.right, name) then
        error("ReferenceError: Cannot access '" .. name .. "' before initialization", 0)
      end
    end
    M.check_sequential_tdz(pattern.left, not_initialized)
    for _, n in ipairs(M.extract_binding_names(pattern.left)) do
      not_initialized[n] = nil
    end
  elseif pattern.type == ast.TYPE_OBJECT_PATTERN then
    for _, prop in ipairs(pattern.properties) do
      local target = prop.type == ast.TYPE_REST_ELEMENT and prop.argument or prop.value
      M.check_sequential_tdz(target, not_initialized)
      for _, n in ipairs(M.extract_binding_names(target)) do
        not_initialized[n] = nil
      end
    end
  elseif pattern.type == ast.TYPE_ARRAY_PATTERN then
    for _, elem in ipairs(pattern.elements) do
      if elem then
        M.check_sequential_tdz(elem, not_initialized)
        for _, n in ipairs(M.extract_binding_names(elem)) do
          not_initialized[n] = nil
        end
      end
    end
  elseif pattern.type == ast.TYPE_REST_ELEMENT then
    M.check_sequential_tdz(pattern.argument, not_initialized)
    for _, n in ipairs(M.extract_binding_names(pattern.argument)) do
      not_initialized[n] = nil
    end
  end
end

function M.scope_shadows_name(node, name)
  if node.type == ast.TYPE_BLOCK_STATEMENT then
    for _, s in ipairs(node.body) do
      if s.type == ast.TYPE_VARIABLE_DECLARATION and s.kind ~= "var" then
        for _, d in ipairs(s.declarations) do
          local names = M.extract_binding_names(d.name)
          for _, n in ipairs(names) do
            if n == name then
              return true
            end
          end
        end
      end
    end
    return false
  end
  if node.type == ast.TYPE_FOR_STATEMENT then
    if
      node.init
      and node.init.type == ast.TYPE_VARIABLE_DECLARATION
      and node.init.kind ~= "var"
    then
      for _, d in ipairs(node.init.declarations) do
        local names = M.extract_binding_names(d.name)
        for _, n in ipairs(names) do
          if n == name then
            return true
          end
        end
      end
    end
    return false
  end
  if node.type == ast.TYPE_FOR_OF_STATEMENT or node.type == ast.TYPE_FOR_IN_STATEMENT then
    if node.left.type == ast.TYPE_VARIABLE_DECLARATION and node.left.kind ~= "var" then
      for _, d in ipairs(node.left.declarations) do
        local names = M.extract_binding_names(d.name)
        for _, n in ipairs(names) do
          if n == name then
            return true
          end
        end
      end
    end
    return false
  end
  if node.type == ast.TYPE_SWITCH_STATEMENT then
    for _, c in ipairs(node.cases) do
      for _, s in ipairs(c.consequent) do
        if s.type == ast.TYPE_VARIABLE_DECLARATION and s.kind ~= "var" then
          for _, d in ipairs(s.declarations) do
            local names = M.extract_binding_names(d.name)
            for _, n in ipairs(names) do
              if n == name then
                return true
              end
            end
          end
        end
      end
    end
    return false
  end
  return false
end

function M.references_identifier_scope_aware(node, name)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_IDENTIFIER and node.name == name then
    return true
  end
  if
    node.type == ast.TYPE_FUNCTION_DECLARATION
    or node.type == ast.TYPE_FUNCTION_EXPRESSION
    or node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
  then
    return false
  end
  if node.type == ast.TYPE_VARIABLE_DECLARATOR then
    return node.init and M.references_identifier_scope_aware(node.init, name) or false
  end
  if node.type == ast.TYPE_MEMBER_EXPRESSION and not node.computed then
    return M.references_identifier_scope_aware(node.object, name)
  end
  if node.type == ast.TYPE_PROPERTY and not node.computed then
    return M.references_identifier_scope_aware(node.value, name)
  end
  if node.type == ast.TYPE_CATCH_CLAUSE then
    if node.param and node.param.name == name then
      return false
    end
    return M.references_identifier_scope_aware(node.body, name)
  end
  if M.scope_shadows_name(node, name) then
    return false
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if M.references_identifier_scope_aware(v, name) then
        return true
      end
    end
  end
  return false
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
