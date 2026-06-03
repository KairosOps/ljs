--- Scope tree data structure for JavaScript semantic analysis.
--- Builds scope trees from parsed ASTs, extracts binding names from patterns,
--- and walks the AST to populate scope entries.
---
--- Based on ECMAScript Environment Record hierarchy (§9.1.1):
---   var declarations hoist to the nearest var-scoped container (function/global/module).
---   let/const are block-scoped with duplicate-rejection semantics (§14.3).
---
--- API: new, build, extract_binding_names, walk, declare, resolve, add_child, children_of_type, check_undeclared, DEFAULT_GLOBALS.

local M = {}

--- Scope types that create a new VariableEnvironment (var-scoped containers).
M.VAR_SCOPED_TYPES = {
  global = true,
  ["function"] = true,
  module = true,
}

--- Valid scope types.
M.VALID_TYPES = {
  global = true,
  ["function"] = true,
  block = true,
  loop = true,
  catch = true,
  switch = true,
  ["for"] = true,
  module = true,
}

--- Valid binding kinds.
M.VALID_KINDS = {
  var = true,
  let = true,
  const = true,
  ["function"] = true,
  param = true,
  catch = true,
}

--- Create a new scope node.
--- @param scope_type (string) One of VALID_TYPES
--- @param parent (table|nil) Parent scope, nil for global
--- @return table scope node
function M.new(scope_type, parent, ast_node)
  assert(M.VALID_TYPES[scope_type], "invalid scope type: " .. scope_type)
  return {
    type = scope_type,
    parent = parent or nil,
    node = ast_node,
    bindings = {},
    children = {},
    references = {},
  }
end

--- Declare a binding in this scope.
--- var duplicates in the same scope merge (return existing binding).
--- var also merges with param and function (ECMA-262 §10.2.11 step 29).
--- let/const/function/param/catch duplicates in the same scope return nil + error.
--- @param self (table) Scope node
--- @param name (string) Binding name
--- @param kind (string) One of VALID_KINDS
--- @param node (table) The declaring AST node
--- @return (table|nil) binding entry, or nil on duplicate lexical
--- @return (string|nil) error message, or nil on success
function M.declare(self, name, kind, node)
  assert(M.VALID_KINDS[kind], "invalid binding kind: " .. kind)
  local existing = self.bindings[name]
  if existing then
    if
      kind == "var"
      and (existing.kind == "var" or existing.kind == "param" or existing.kind == "function")
    then
      return existing
    end
    return nil, "duplicate lexical declaration: " .. name
  end
  local binding = {
    name = name,
    kind = kind,
    node = node,
    hoisted = false,
  }
  self.bindings[name] = binding
  return binding
end

--- Resolve a binding by walking up the scope chain.
--- @param self (table) Scope node to start from
--- @param name (string) Binding name to look up
--- @return table|nil binding entry or nil
function M.resolve(self, name)
  local current = self
  while current do
    local binding = current.bindings[name]
    if binding then
      return binding
    end
    current = current.parent
  end
  return nil
end

--- Register a child scope. Sets child.parent to self.
--- @param self (table) Parent scope node
--- @param child (table) Scope to add as child
function M.add_child(self, child)
  child.parent = self
  self.children[#self.children + 1] = child
end

--- Get child scopes filtered by type.
--- @param self (table) Scope node
--- @param scope_type (string) Scope type to filter by
--- @return table list of child scopes matching type
function M.children_of_type(self, scope_type)
  local result = {}
  for _, child in ipairs(self.children) do
    if child.type == scope_type then
      result[#result + 1] = child
    end
  end
  return result
end

--- Extract binding names from a pattern node (Identifier, ObjectPattern, ArrayPattern, etc.)
--- @param target (table) AST pattern node
--- @param out (table|nil) Array to append names to
--- @return table array of binding name strings
function M.extract_binding_names(target, out)
  out = out or {}
  if not target then
    return out
  end
  if target.type == "Identifier" then
    out[#out + 1] = target.name
  elseif target.type == "ObjectPattern" then
    for _, prop in ipairs(target.properties) do
      if prop.type == "RestElement" then
        M.extract_binding_names(prop.argument, out)
      else
        M.extract_binding_names(prop.value, out)
      end
    end
  elseif target.type == "ArrayPattern" then
    for _, elem in ipairs(target.elements) do
      M.extract_binding_names(elem, out)
    end
  elseif target.type == "AssignmentPattern" then
    M.extract_binding_names(target.left, out)
  elseif target.type == "RestElement" then
    M.extract_binding_names(target.argument, out)
  end
  return out
end

--- Find nearest var-scoped ancestor scope.
--- @param self (table) Scope node
--- @return table|nil var-scoped scope
function M.find_var_scope(self)
  local current = self
  while current do
    if M.VAR_SCOPED_TYPES[current.type] then
      return current
    end
    current = current.parent
  end
  return nil
end

local FUNCTION_TYPES = {
  FunctionDeclaration = true,
  FunctionExpression = true,
  ArrowFunctionExpression = true,
}

local function is_function_body_block(node, parent)
  if not parent then
    return false
  end
  if FUNCTION_TYPES[parent.type] then
    return parent.body == node
  end
  return false
end

local function walk(node, current_scope, parent_node, opts, stmt_index)
  if not node or type(node) ~= "table" then
    return
  end
  local t = node.type

  if t == "Program" then
    for i, stmt in ipairs(node.body) do
      walk(stmt, current_scope, node, nil, i)
    end
    return
  end

  if t == "FunctionDeclaration" then
    local var_scope = M.find_var_scope(current_scope) --[[@as table]]
    M.declare(var_scope, node.name, "function", node)
    local fn_scope = M.new("function", current_scope, node)
    M.add_child(current_scope, fn_scope)
    for _, param in ipairs(node.params) do
      local names = M.extract_binding_names(param)
      for _, name in ipairs(names) do
        M.declare(fn_scope, name, "param", param)
      end
    end
    walk(node.body, fn_scope, node)
    return
  end

  if t == "FunctionExpression" then
    local fn_scope = M.new("function", current_scope, node)
    M.add_child(current_scope, fn_scope)
    if node.name then
      M.declare(fn_scope, node.name, "function", node)
    end
    for _, param in ipairs(node.params) do
      local names = M.extract_binding_names(param)
      for _, name in ipairs(names) do
        M.declare(fn_scope, name, "param", param)
      end
    end
    walk(node.body, fn_scope, node)
    return
  end

  if t == "ArrowFunctionExpression" then
    local fn_scope = M.new("function", current_scope, node)
    M.add_child(current_scope, fn_scope)
    for _, param in ipairs(node.params) do
      local names = M.extract_binding_names(param)
      for _, name in ipairs(names) do
        M.declare(fn_scope, name, "param", param)
      end
    end
    walk(node.body, fn_scope, node)
    return
  end

  if t == "VariableDeclaration" then
    local kind = node.kind
    for _, decl in ipairs(node.declarations) do
      local names = M.extract_binding_names(decl.name)
      for _, name in ipairs(names) do
        if kind == "var" then
          local var_scope = M.find_var_scope(current_scope) --[[@as table]]
          local b = M.declare(var_scope, name, "var", decl)
          if b and var_scope ~= current_scope then
            b.hoisted = true
          end
        else
          local b = M.declare(current_scope, name, kind, decl)
          if b and stmt_index then
            b.stmt_index = stmt_index
          end
        end
      end
      if decl.init then
        walk(decl.init, current_scope, decl)
      end
    end
    return
  end

  if t == "BlockStatement" then
    if is_function_body_block(node, parent_node) then
      for i, stmt in ipairs(node.body) do
        walk(stmt, current_scope, node, nil, i)
      end
    else
      local block_scope = M.new("block", current_scope, node)
      M.add_child(current_scope, block_scope)
      for i, stmt in ipairs(node.body) do
        walk(stmt, block_scope, node, nil, i)
      end
    end
    return
  end

  if t == "ForStatement" then
    local for_scope = nil
    if node.init and node.init.type == "VariableDeclaration" then
      if node.init.kind ~= "var" then
        for_scope = M.new("for", current_scope, node)
        M.add_child(current_scope, for_scope)
      end
    end
    local walk_scope = for_scope or current_scope
    if node.init then
      walk(node.init, walk_scope, node)
    end
    if node.test then
      walk(node.test, walk_scope, node)
    end
    if node.update then
      walk(node.update, walk_scope, node)
    end
    walk(node.body, walk_scope, node)
    return
  end

  if t == "ForOfStatement" or t == "ForInStatement" then
    local for_scope = nil
    if node.left and node.left.type == "VariableDeclaration" then
      if node.left.kind ~= "var" then
        for_scope = M.new("for", current_scope, node)
        M.add_child(current_scope, for_scope)
      end
    end
    local walk_scope = for_scope or current_scope
    if node.left then
      walk(node.left, walk_scope, node)
    end
    if node.right then
      walk(node.right, walk_scope, node)
    end
    walk(node.body, walk_scope, node)
    return
  end

  if t == "CatchClause" then
    local catch_scope = M.new("catch", current_scope, node)
    M.add_child(current_scope, catch_scope)
    if node.param then
      local names = M.extract_binding_names(node.param)
      for _, name in ipairs(names) do
        M.declare(catch_scope, name, "catch", node.param)
      end
    end
    walk(node.body, catch_scope, node)
    return
  end

  if t == "TryStatement" then
    walk(node.block, current_scope, node)
    if node.handler then
      walk(node.handler, current_scope, node)
    end
    if node.finalizer then
      walk(node.finalizer, current_scope, node)
    end
    return
  end

  if t == "SwitchStatement" then
    walk(node.discriminant, current_scope, node)
    for _, case in ipairs(node.cases) do
      if case.test then
        walk(case.test, current_scope, node)
      end
      for _, stmt in ipairs(case.consequent) do
        walk(stmt, current_scope, case)
      end
    end
    return
  end

  if t == "ClassDeclaration" then
    M.declare(current_scope, node.name, "let", node)
    for _, member in ipairs(node.body) do
      walk(member, current_scope, node)
    end
    return
  end

  if t == "ClassExpression" then
    for _, member in ipairs(node.body) do
      walk(member, current_scope, node)
    end
    return
  end

  if t == "MethodDefinition" then
    local fn_scope = M.new("function", current_scope, node)
    M.add_child(current_scope, fn_scope)
    if node.value then
      for _, param in ipairs(node.value.params) do
        local names = M.extract_binding_names(param)
        for _, name in ipairs(names) do
          M.declare(fn_scope, name, "param", param)
        end
      end
      walk(node.value.body, fn_scope, node.value)
    end
    return
  end

  if t == "LabelledStatement" then
    walk(node.body, current_scope, node)
    return
  end

  if t == "IfStatement" then
    walk(node.test, current_scope, node)
    walk(node.consequent, current_scope, node)
    if node.alternate then
      walk(node.alternate, current_scope, node)
    end
    return
  end

  if t == "WhileStatement" then
    walk(node.test, current_scope, node)
    walk(node.body, current_scope, node)
    return
  end

  if t == "DoWhileStatement" then
    walk(node.body, current_scope, node)
    walk(node.test, current_scope, node)
    return
  end

  if t == "ReturnStatement" or t == "ThrowStatement" then
    if node.argument then
      walk(node.argument, current_scope, node)
    end
    return
  end

  if t == "ExpressionStatement" then
    walk(node.expression, current_scope, node)
    return
  end

  if t == "CallExpression" then
    walk(node.callee, current_scope, node)
    for _, arg in ipairs(node.arguments) do
      walk(arg, current_scope, node)
    end
    return
  end

  if t == "MemberExpression" then
    walk(node.object, current_scope, node)
    walk(node.property, current_scope, node)
    return
  end

  if t == "BinaryExpression" then
    walk(node.left, current_scope, node)
    walk(node.right, current_scope, node)
    return
  end

  if t == "UnaryExpression" or t == "UpdateExpression" then
    walk(node.argument, current_scope, node)
    return
  end

  if t == "ConditionalExpression" then
    walk(node.test, current_scope, node)
    walk(node.consequent, current_scope, node)
    walk(node.alternate, current_scope, node)
    return
  end

  if t == "NewExpression" then
    walk(node.callee, current_scope, node)
    for _, arg in ipairs(node.arguments) do
      walk(arg, current_scope, node)
    end
    return
  end

  if t == "SequenceExpression" then
    for _, expr in ipairs(node.expressions) do
      walk(expr, current_scope, node)
    end
    return
  end

  if t == "ObjectExpression" then
    for _, prop in ipairs(node.properties) do
      if prop.type == "SpreadElement" then
        walk(prop.argument, current_scope, prop)
      else
        walk(prop.key, current_scope, prop)
        walk(prop.value, current_scope, prop)
      end
    end
    return
  end

  if t == "ArrayExpression" then
    for _, elem in ipairs(node.elements) do
      if elem then
        walk(elem, current_scope, node)
      end
    end
    return
  end

  if t == "TemplateLiteral" then
    for _, expr in ipairs(node.expressions) do
      walk(expr, current_scope, node)
    end
    return
  end

  if t == "VoidExpression" then
    walk(node.argument, current_scope, node)
    return
  end

  if t == "DeleteExpression" then
    local child_opts = {}
    for k, v in pairs(opts or {}) do
      child_opts[k] = v
    end
    child_opts.in_delete = true
    walk(node.argument, current_scope, node, child_opts)
    return
  end

  if t == "TypeofExpression" then
    local child_opts = {}
    for k, v in pairs(opts or {}) do
      child_opts[k] = v
    end
    child_opts.in_typeof = true
    walk(node.argument, current_scope, node, child_opts)
    return
  end

  if t == "AssignmentExpression" then
    walk(node.left, current_scope, node)
    walk(node.right, current_scope, node)
    return
  end

  if t == "SpreadElement" then
    walk(node.argument, current_scope, node)
    return
  end

  if t == "AssignmentPattern" then
    walk(node.left, current_scope, node, opts)
    walk(node.right, current_scope, node, opts)
    return
  end

  if t == "Identifier" then
    if parent_node then
      if
        parent_node.type == "MemberExpression"
        and parent_node.property == node
        and not parent_node.computed
      then
        return
      end
      if
        parent_node.type == "Property"
        and parent_node.key == node
        and not parent_node.computed
      then
        return
      end
    end
    current_scope.references[#current_scope.references + 1] = {
      name = node.name,
      node = node,
      in_typeof = opts and opts.in_typeof or false,
      in_delete = opts and opts.in_delete or false,
    }
    return
  end
end

--- Build a scope tree from a parsed AST.
--- @param ast table Program node from parser
--- @return table root scope (global)
function M.build(ast)
  local root = M.new("global", nil, ast)
  walk(ast, root, nil)
  return root
end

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
  local function visit(scope)
    for _, ref in ipairs(scope.references) do
      if not ref.in_typeof and not ref.in_delete then
        local binding = M.resolve(scope, ref.name)
        if not binding and not globals[ref.name] then
          undeclared[#undeclared + 1] = {
            name = ref.name,
            node = ref.node,
            scope = scope,
          }
        end
      end
    end
    for _, child in ipairs(scope.children) do
      visit(child)
    end
  end
  visit(root)
  return undeclared
end

return M
