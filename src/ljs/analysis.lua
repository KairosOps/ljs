--- Semantic analysis passes for JavaScript scope trees.
--- Provides undeclared variable checking and Temporal Dead Zone (TDZ) enforcement.
---
--- Based on ECMAScript Environment Record semantics:
---   undeclared check: §9.4.1 ScriptJob abstract operation
---   TDZ: §14.2.1, §14.3.1.1, §14.3.2.1 (let/const/class before initialization)
---
--- API: check_undeclared, check_tdz, DEFAULT_GLOBALS.

local scope_mod = require("ljs.scope")

local M = {}

local FUNCTION_TYPES = scope_mod.FUNCTION_TYPES

M.DEFAULT_GLOBALS = {
  Error = true,
  TypeError = true,
  RangeError = true,
  SyntaxError = true,
  ReferenceError = true,
  EvalError = true,
  URIError = true,
  NaN = true,
  Infinity = true,
  undefined = true,
  parseFloat = true,
  parseInt = true,
  isNaN = true,
  isFinite = true,
  Math = true,
  console = true,
  JSON = true,
  Object = true,
  globalThis = true,
  Function = true,
  Array = true,
  Number = true,
  String = true,
  Boolean = true,
  require = true,
  print = true,
  tostring = true,
  tonumber = true,
  type = true,
  pairs = true,
  ipairs = true,
  pcall = true,
  error = true,
  select = true,
  unpack = true,
  rawget = true,
  rawset = true,
  setmetatable = true,
  getmetatable = true,
  table = true,
  string = true,
  math = true,
  coroutine = true,
  io = true,
  os = true,
  debug = true,
  _VERSION = true,
  arg = true,
}

function M.check_undeclared(root, opts)
  opts = opts or {}
  local globals = opts.globals or M.DEFAULT_GLOBALS
  local undeclared = {}
  local function visit(scope_node)
    for _, ref in ipairs(scope_node.references) do
      if not ref.in_typeof and not ref.in_delete then
        local binding = scope_mod.resolve(scope_node, ref.name)
        if not binding and not globals[ref.name] then
          undeclared[#undeclared + 1] = {
            name = ref.name,
            node = ref.node,
            scope = scope_node,
          }
        end
      end
    end
    for _, child in ipairs(scope_node.children) do
      visit(child)
    end
  end
  visit(root)
  return undeclared
end

local TDZ_ERROR = "ReferenceError: Cannot access '%s' before initialization"

local function tdz_err(name)
  error(TDZ_ERROR:format(name), 0)
end

local function references_name_in(node, names, scope_node)
  if not node or type(node) ~= "table" then
    return nil
  end
  local t = node.type
  if t == "Identifier" then
    if names[node.name] then
      local b = scope_mod.resolve(scope_node, node.name)
      if b then
        return node.name
      end
    end
    return nil
  end
  if FUNCTION_TYPES[t] then
    return nil
  end
  if t == "CatchClause" then
    local shadowed = {}
    if node.param then
      for _, n in ipairs(scope_mod.extract_binding_names(node.param)) do
        shadowed[n] = true
      end
    end
    local filtered = {}
    local has_any = false
    for name, _ in pairs(names) do
      if not shadowed[name] then
        filtered[name] = true
        has_any = true
      end
    end
    if not has_any then
      return nil
    end
    return references_name_in(node.body, filtered, scope_node)
  end
  if t == "BlockStatement" then
    local shadowed = {}
    for _, stmt in ipairs(node.body) do
      if stmt.type == "VariableDeclaration" and stmt.kind ~= "var" then
        for _, decl in ipairs(stmt.declarations) do
          for _, n in ipairs(scope_mod.extract_binding_names(decl.name)) do
            shadowed[n] = true
          end
        end
      elseif stmt.type == "FunctionDeclaration" then
        if stmt.name then
          shadowed[stmt.name] = true
        end
      elseif stmt.type == "ClassDeclaration" then
        if stmt.name then
          shadowed[stmt.name] = true
        end
      end
    end
    local filtered = {}
    local has_any = false
    for name, _ in pairs(names) do
      if not shadowed[name] then
        filtered[name] = true
        has_any = true
      end
    end
    if not has_any then
      return nil
    end
    for _, child in ipairs(node.body) do
      local found = references_name_in(child, filtered, scope_node)
      if found then
        return found
      end
    end
    return nil
  end
  if t == "MemberExpression" and not node.computed then
    return references_name_in(node.object, names, scope_node)
  end
  if t == "Property" and not node.computed then
    return references_name_in(node.value, names, scope_node)
  end
  for _, child in pairs(node) do
    if type(child) == "table" then
      local found = references_name_in(child, names, scope_node)
      if found then
        return found
      end
    end
  end
  return nil
end

local function check_destructuring_tdz(pattern, tdz_set, scope_node)
  if not pattern or type(pattern) ~= "table" then
    return
  end
  if pattern.type == "AssignmentPattern" then
    local found = references_name_in(pattern.right, tdz_set, scope_node)
    if found then
      tdz_err(found)
    end
    check_destructuring_tdz(pattern.left, tdz_set, scope_node)
    for _, n in ipairs(scope_mod.extract_binding_names(pattern.left)) do
      tdz_set[n] = nil
    end
  elseif pattern.type == "ObjectPattern" then
    for _, prop in ipairs(pattern.properties) do
      local target = prop.type == "RestElement" and prop.argument or prop.value
      check_destructuring_tdz(target, tdz_set, scope_node)
      for _, n in ipairs(scope_mod.extract_binding_names(target)) do
        tdz_set[n] = nil
      end
    end
  elseif pattern.type == "ArrayPattern" then
    for _, elem in ipairs(pattern.elements) do
      if elem then
        check_destructuring_tdz(elem, tdz_set, scope_node)
        for _, n in ipairs(scope_mod.extract_binding_names(elem)) do
          tdz_set[n] = nil
        end
      end
    end
  elseif pattern.type == "RestElement" then
    check_destructuring_tdz(pattern.argument, tdz_set, scope_node)
    for _, n in ipairs(scope_mod.extract_binding_names(pattern.argument)) do
      tdz_set[n] = nil
    end
  end
end

local function get_stmt_list(scope_node)
  local node = scope_node.node
  if not node then
    return nil
  end
  if scope_node.type == "global" then
    return node.body
  elseif scope_node.type == "function" then
    if node.body and node.body.type == "BlockStatement" then
      return node.body.body
    end
  elseif scope_node.type == "block" or scope_node.type == "for" then
    if node.type == "BlockStatement" then
      return node.body
    end
  end
  return nil
end

local function check_stmt_tdz(stmt, current_tdz, scope_node, tdz_set)
  if next(current_tdz) then
    if stmt.type == "VariableDeclaration" and stmt.kind ~= "var" then
      for _, decl in ipairs(stmt.declarations) do
        if decl.init then
          local found = references_name_in(decl.init, current_tdz, scope_node)
          if found then
            tdz_err(found)
          end
        end
        if decl.name and decl.name.type ~= "Identifier" then
          local nested_tdz = {}
          for n, _ in pairs(current_tdz) do
            nested_tdz[n] = true
          end
          for _, n in ipairs(scope_mod.extract_binding_names(decl.name)) do
            if not nested_tdz[n] then
              nested_tdz[n] = true
            end
          end
          check_destructuring_tdz(decl.name, nested_tdz, scope_node)
        end
        for _, n in ipairs(scope_mod.extract_binding_names(decl.name)) do
          current_tdz[n] = nil
        end
      end
    elseif stmt.type == "ClassDeclaration" then
      if stmt.superClass then
        local found = references_name_in(stmt.superClass, current_tdz, scope_node)
        if found then
          tdz_err(found)
        end
      end
    else
      local found = references_name_in(stmt, current_tdz, scope_node)
      if found then
        tdz_err(found)
      end
    end
  end

  if stmt.type == "VariableDeclaration" and stmt.kind ~= "var" then
    for _, decl in ipairs(stmt.declarations) do
      for _, n in ipairs(scope_mod.extract_binding_names(decl.name)) do
        tdz_set[n] = nil
      end
    end
  elseif stmt.type == "ClassDeclaration" then
    tdz_set[stmt.name] = nil
  end
end

local function check_scope_tdz(scope_node)
  local stmts = get_stmt_list(scope_node)
  if not stmts then
    return
  end

  local tdz_set = {}
  for name, b in pairs(scope_node.bindings) do
    if b.kind == "let" or b.kind == "const" then
      if b.stmt_index then
        tdz_set[name] = b.stmt_index
      end
    end
  end
  if not next(tdz_set) then
    return
  end

  for i, stmt in ipairs(stmts) do
    local current_tdz = {}
    for name, idx in pairs(tdz_set) do
      if idx >= i then
        current_tdz[name] = true
      end
    end

    check_stmt_tdz(stmt, current_tdz, scope_node, tdz_set)
  end
end

local function check_switch_tdz(scope_node, switch_node)
  local tdz_set = {}
  local global_idx = 0
  for _, case in ipairs(switch_node.cases) do
    for _, stmt in ipairs(case.consequent) do
      global_idx = global_idx + 1
      if stmt.type == "VariableDeclaration" and stmt.kind ~= "var" then
        for _, decl in ipairs(stmt.declarations) do
          for _, n in ipairs(scope_mod.extract_binding_names(decl.name)) do
            tdz_set[n] = global_idx
          end
        end
      elseif stmt.type == "ClassDeclaration" then
        tdz_set[stmt.name] = global_idx
      end
    end
  end
  if not next(tdz_set) then
    return
  end

  global_idx = 0
  for _, case in ipairs(switch_node.cases) do
    for _, stmt in ipairs(case.consequent) do
      global_idx = global_idx + 1
      local current_tdz = {}
      for name, idx in pairs(tdz_set) do
        if idx >= global_idx then
          current_tdz[name] = true
        end
      end

      check_stmt_tdz(stmt, current_tdz, scope_node, tdz_set)
    end
  end
end

local function check_for_tdz(scope_node)
  local node = scope_node.node
  if not node then
    return
  end

  local for_names = {}
  for name, b in pairs(scope_node.bindings) do
    if b.kind == "let" or b.kind == "const" then
      for_names[name] = true
    end
  end
  if not next(for_names) then
    return
  end

  if node.type == "ForOfStatement" or node.type == "ForInStatement" then
    if node.right then
      local found = references_name_in(node.right, for_names, scope_node)
      if found then
        tdz_err(found)
      end
    end
    if node.left and node.left.type == "VariableDeclaration" then
      local pattern = node.left.declarations[1].name
      if pattern and pattern.type ~= "Identifier" then
        local tdz_set = {}
        for n, _ in pairs(for_names) do
          tdz_set[n] = true
        end
        check_destructuring_tdz(pattern, tdz_set, scope_node)
      end
    end
  elseif node.type == "ForStatement" then
    if node.init then
      if node.init.type == "VariableDeclaration" then
        local init_tdz = {}
        for n, _ in pairs(for_names) do
          init_tdz[n] = true
        end
        for _, decl in ipairs(node.init.declarations) do
          if decl.init then
            local found = references_name_in(decl.init, init_tdz, scope_node)
            if found then
              tdz_err(found)
            end
          end
          for _, n in ipairs(scope_mod.extract_binding_names(decl.name)) do
            init_tdz[n] = nil
          end
        end
      else
        local found = references_name_in(node.init, for_names, scope_node)
        if found then
          tdz_err(found)
        end
      end
    end
  end
end

function M.check_tdz(root)
  local function visit(scope_node)
    check_scope_tdz(scope_node)
    if scope_node.type == "for" then
      check_for_tdz(scope_node)
    end
    if scope_node.switches then
      for _, switch_node in ipairs(scope_node.switches) do
        check_switch_tdz(scope_node, switch_node)
      end
    end
    for _, child in ipairs(scope_node.children) do
      visit(child)
    end
  end
  visit(root)
end

local ast = require("ljs.ast")

local function param_name(p)
  if p.type == ast.TYPE_IDENTIFIER then
    return p.name
  elseif p.type == ast.TYPE_ASSIGNMENT_PATTERN then
    return p.left.name
  elseif p.type == ast.TYPE_REST_ELEMENT then
    return p.argument.name
  end
  return nil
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

function M.body_references_arguments(node)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_IDENTIFIER and node.name == "arguments" then
    return true
  end
  if node.type == ast.TYPE_FUNCTION_DECLARATION or node.type == ast.TYPE_FUNCTION_EXPRESSION then
    return false
  end
  if node.type == ast.TYPE_MEMBER_EXPRESSION and not node.computed then
    return M.body_references_arguments(node.object)
  end
  if node.type == ast.TYPE_PROPERTY and not node.computed then
    return M.body_references_arguments(node.value)
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if M.body_references_arguments(v) then
        return true
      end
    end
  end
  return false
end

function M.param_defaults_reference_arguments(node)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_ASSIGNMENT_PATTERN then
    if M.body_references_arguments(node.right) then
      return true
    end
    return M.param_defaults_reference_arguments(node.left)
  end
  if node.type == ast.TYPE_OBJECT_PATTERN then
    for _, prop in ipairs(node.properties) do
      if prop.type == ast.TYPE_PROPERTY then
        if M.param_defaults_reference_arguments(prop.value) then
          return true
        end
      elseif prop.type == ast.TYPE_REST_ELEMENT then
        if M.param_defaults_reference_arguments(prop.argument) then
          return true
        end
      end
    end
    return false
  end
  if node.type == ast.TYPE_ARRAY_PATTERN then
    for _, elem in ipairs(node.elements) do
      if M.param_defaults_reference_arguments(elem) then
        return true
      end
    end
    return false
  end
  return false
end

function M.body_uses_this(node)
  if not node or type(node) ~= "table" then
    return false
  end
  if node.type == ast.TYPE_THIS_EXPRESSION then
    return true
  end
  if node.type == ast.TYPE_SUPER_EXPRESSION then
    return true
  end
  if node.type == ast.TYPE_FUNCTION_DECLARATION or node.type == ast.TYPE_FUNCTION_EXPRESSION then
    return false
  end
  if node.type == ast.TYPE_MEMBER_EXPRESSION and not node.computed then
    return M.body_uses_this(node.object)
  end
  if node.type == ast.TYPE_PROPERTY and not node.computed then
    return M.body_uses_this(node.value)
  end
  for _, v in pairs(node) do
    if type(v) == "table" then
      if M.body_uses_this(v) then
        return true
      end
    end
  end
  return false
end

function M.is_pattern(p)
  return p.type == ast.TYPE_ARRAY_PATTERN or p.type == ast.TYPE_OBJECT_PATTERN
end

function M.params_reference_arguments(params)
  local has_arguments_param = false
  for _, p in ipairs(params) do
    if param_name(p) == "arguments" then
      has_arguments_param = true
      break
    end
  end
  if has_arguments_param then
    return false
  end
  for _, p in ipairs(params) do
    if p.type == ast.TYPE_ASSIGNMENT_PATTERN then
      if M.body_references_arguments(p.right) then
        return true
      end
      if M.is_pattern(p.left) and M.param_defaults_reference_arguments(p.left) then
        return true
      end
    elseif M.is_pattern(p) and M.param_defaults_reference_arguments(p) then
      return true
    end
  end
  return false
end

function M.is_proto_member(node)
  if not node.computed and node.property.name == "__proto__" then
    return true
  end
  if
    node.computed
    and node.property.type == ast.TYPE_STRING_LITERAL
    and node.property.value == "__proto__"
  then
    return true
  end
  return false
end

function M.has_spread_element(nodes)
  for _, n in ipairs(nodes) do
    if n.type == ast.TYPE_SPREAD_ELEMENT then
      return true
    end
  end
  return false
end

local DUMMY_TOKEN = { line = 0, col = 0 }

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

return M
