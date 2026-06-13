--- Scope tree data structure and builder for JavaScript semantic analysis.
---
--- Responsibilities:
---   - Scope tree nodes (new, add_child, declare, resolve, find_var_scope)
---   - AST → scope tree construction via `build`, which delegates the
---     depth-first traversal to `traversal.walk_scoped` with a HANDLERS
---     dispatch table for per-node-type child descent.
---   - scope_map annotation: maps every AST node → its enclosing scope tree node,
---     stored as root.scope_map[ast_node] = scope_node; consumed by transpile.lua
---   - Pattern destructuring name extraction (extract_binding_names)
---   - Strict mode propagation through scope nodes
---
--- NOT here (moved to analysis.lua):
---   - Undeclared variable checking (check_undeclared)
---   - Temporal Dead Zone enforcement (check_tdz)
---   - DEFAULT_GLOBALS whitelist
---
--- Scope semantics follow ECMAScript Environment Record hierarchy (§9.1.1):
---   var → nearest var-scoped container (function/global/module) via find_var_scope
---   let/const → immediate enclosing block scope, duplicates rejected (§14.3)
---   function declarations → var-scoped, but in strict mode declared in current scope
---
--- API: new, build, extract_binding_names, declare, resolve, add_child, children_of_type, find_var_scope.
--- Constants: VAR_SCOPED_TYPES, VALID_TYPES, VALID_KINDS, FUNCTION_TYPES.

local M = {}

local traversal = require("ljs.traversal")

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
--- @param ast_node (table|nil) AST node that created this scope (used by codegen for placement)
--- @param strict (boolean|nil) Whether this scope is in strict mode
--- @return table scope node with fields:
---   type (string), parent (table|nil), node (table), bindings (table),
---   children (table), references (table), strict (boolean),
---   switches (table|nil, lazily created), scope_map (table, root only)
function M.new(scope_type, parent, ast_node, strict)
  assert(M.VALID_TYPES[scope_type], "invalid scope type: " .. scope_type)
  return {
    type = scope_type,
    parent = parent or nil,
    node = ast_node,
    bindings = {},
    children = {},
    references = {},
    strict = strict or false,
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

--- AST node types that create a new function scope.
local FUNCTION_TYPES = {
  FunctionDeclaration = true,
  FunctionExpression = true,
  ArrowFunctionExpression = true,
}
M.FUNCTION_TYPES = FUNCTION_TYPES

--- Check whether a BlockStatement is the direct body of a function.
--- Function body blocks reuse the function scope rather than creating a new block scope,
--- because ECMAScript does not create a separate EnvironmentRecord for the function body.
local function is_function_body_block(node, parent)
  if not parent then
    return false
  end
  if FUNCTION_TYPES[parent.type] then
    return parent.body == node
  end
  return false
end

--- Module-level map built during walk: ast_node → scope_node.
--- Stored as root.scope_map after build() completes and cleared from module state.
--- Used by transpile.lua to look up any AST node's enclosing scope (scope_map[node]).
local _scope_map

-- ---------------------------------------------------------------------------
-- Helpers for child-descent specs
-- ---------------------------------------------------------------------------

--- Drop nil holes from a list (used for ArrayExpression/ArrayPattern elements
--- and optional fields like try/catch/finally).
local function compact(t)
  local out = {}
  for _, v in ipairs(t or {}) do
    if v ~= nil then
      out[#out + 1] = v
    end
  end
  return out
end

--- Wrap an optional node into a child list (empty list if nil).
local function optional(node)
  if node then
    return { node }
  end
  return {}
end

--- Build a child list from a callee + arguments array.
local function children_plus_args(callee, args)
  local out = { callee }
  for _, a in ipairs(args) do
    out[#out + 1] = a
  end
  return out
end

--- Build a child-descent spec that drops ctx flags that most handlers do not
--- propagate (matching the original walk parameter structure).
--- Only Program/BlockStatement set stmt_index; only DeleteExpression,
--- TypeofExpression, and AssignmentPattern preserve in_delete/in_typeof.
--- All other handlers reset all three.
---
--- NOTE: false is used rather than nil because Lua table constructors cannot
--- store nil values ({k = nil} is the empty table). ctx.in_typeof or false
--- already handles false correctly.
local function children(list)
  return {
    children = list,
    ctx_patch = { stmt_index = false, in_delete = false, in_typeof = false },
  }
end

-- ---------------------------------------------------------------------------
-- Handler dispatch table
-- ---------------------------------------------------------------------------
local HANDLERS = {}

-- Statement-list handlers (Program, BlockStatement) — the only handlers that
-- produce per-child ctx_patch entries for stmt_index + flag reset.

HANDLERS["Program"] = function(node, ctx)
  local children = {}
  for i, stmt in ipairs(node.body) do
    children[i] =
      { node = stmt, ctx_patch = { stmt_index = i, in_delete = false, in_typeof = false } }
  end
  return { children = children }
end

HANDLERS["BlockStatement"] = function(node, ctx)
  -- Function body blocks reuse the function scope (no new EnvironmentRecord).
  -- All other blocks create a new block scope for let/const.
  local block_scope
  if is_function_body_block(node, ctx.parent) then
    block_scope = ctx.scope
  else
    block_scope = M.new("block", ctx.scope, node, ctx.scope.strict)
    M.add_child(ctx.scope, block_scope)
  end
  local children = {}
  for i, stmt in ipairs(node.body) do
    children[i] =
      { node = stmt, ctx_patch = { stmt_index = i, in_delete = false, in_typeof = false } }
  end
  return { children = children, ctx_patch = { scope = block_scope } }
end

-- Scope-creating handlers.

HANDLERS["FunctionDeclaration"] = function(node, ctx)
  -- In strict mode, FunctionDeclarations are block-scoped (§10.2.1.1.3);
  -- in sloppy mode they hoist to the nearest var-scoped container.
  local decl_scope
  if ctx.scope.strict then
    decl_scope = ctx.scope
  else
    decl_scope = M.find_var_scope(ctx.scope) --[[@as table]]
  end
  M.declare(decl_scope, node.name, "function", node)
  local fn_strict = node.strict or false
  local fn_scope = M.new("function", ctx.scope, node, fn_strict)
  M.add_child(ctx.scope, fn_scope)
  -- Inject implicit 'arguments' binding unless the function already has
  -- a parameter named 'arguments' (which shadows the built-in).
  local has_arguments_param = false
  for _, param in ipairs(node.params) do
    local names = M.extract_binding_names(param)
    for _, name in ipairs(names) do
      if name == "arguments" then
        has_arguments_param = true
      end
      M.declare(fn_scope, name, "param", param)
    end
  end
  if not has_arguments_param then
    fn_scope.bindings["arguments"] = {
      name = "arguments",
      kind = "param",
      node = node,
      hoisted = false,
    }
  end
  return {
    children = { node.body },
    ctx_patch = { scope = fn_scope, in_delete = false, in_typeof = false },
  }
end

HANDLERS["FunctionExpression"] = function(node, ctx)
  local fn_strict = node.strict or false
  local fn_scope = M.new("function", ctx.scope, node, fn_strict)
  M.add_child(ctx.scope, fn_scope)
  if node.name then
    M.declare(fn_scope, node.name, "function", node)
  end
  -- Inject implicit 'arguments' binding unless the function already has
  -- a parameter named 'arguments' (which shadows the built-in).
  local has_arguments_param = false
  for _, param in ipairs(node.params) do
    local names = M.extract_binding_names(param)
    for _, name in ipairs(names) do
      if name == "arguments" then
        has_arguments_param = true
      end
      M.declare(fn_scope, name, "param", param)
    end
  end
  if not has_arguments_param then
    fn_scope.bindings["arguments"] = {
      name = "arguments",
      kind = "param",
      node = node,
      hoisted = false,
    }
  end
  return {
    children = { node.body },
    ctx_patch = { scope = fn_scope, in_delete = false, in_typeof = false },
  }
end

-- ArrowFunctions don't get an implicit 'arguments' binding (§6.1.7.1).
HANDLERS["ArrowFunctionExpression"] = function(node, ctx)
  local fn_strict = node.strict or false
  local fn_scope = M.new("function", ctx.scope, node, fn_strict)
  M.add_child(ctx.scope, fn_scope)
  for _, param in ipairs(node.params) do
    local names = M.extract_binding_names(param)
    for _, name in ipairs(names) do
      M.declare(fn_scope, name, "param", param)
    end
  end
  return {
    children = { node.body },
    ctx_patch = { scope = fn_scope, in_delete = false, in_typeof = false },
  }
end

HANDLERS["MethodDefinition"] = function(node, ctx)
  local fn_strict = node.strict or false
  local fn_scope = M.new("function", ctx.scope, node, fn_strict)
  M.add_child(ctx.scope, fn_scope)
  if node.value then
    local has_arguments_param = false
    for _, param in ipairs(node.value.params) do
      local names = M.extract_binding_names(param)
      for _, name in ipairs(names) do
        if name == "arguments" then
          has_arguments_param = true
        end
        M.declare(fn_scope, name, "param", param)
      end
    end
    if not has_arguments_param then
      fn_scope.bindings["arguments"] = {
        name = "arguments",
        kind = "param",
        node = node,
        hoisted = false,
      }
    end
    -- Use per-child ctx_patch to set parent to node.value (FunctionExpression)
    -- so is_function_body_block correctly identifies this as a function body
    -- block and reuses the function scope (§9.1.2.4 NewFunctionEnvironment).
    return {
      children = { { node = node.value.body, ctx_patch = { parent = node.value } } },
      ctx_patch = { scope = fn_scope, in_delete = false, in_typeof = false },
    }
  end
  return children({})
end

-- Declaration handlers.

HANDLERS["VariableDeclaration"] = function(node, ctx)
  local kind = node.kind
  local inits = {}
  for _, decl in ipairs(node.declarations) do
    local names = M.extract_binding_names(decl.name)
    for _, name in ipairs(names) do
      if kind == "var" then
        local var_scope = M.find_var_scope(ctx.scope) --[[@as table]]
        local b = M.declare(var_scope, name, "var", decl)
        -- Mark as hoisted when the var lands in an ancestor scope, not the
        -- current one — needed by codegen to emit a nil initializer at the
        -- top of the target scope.
        if b and var_scope ~= ctx.scope then
          b.hoisted = true
        end
      else
        -- stmt_index records the declaration position for TDZ ordering:
        -- a let/const is in the TDZ from scope entry until this statement.
        local b = M.declare(ctx.scope, name, kind, decl)
        if b and ctx.stmt_index then
          b.stmt_index = ctx.stmt_index
        end
      end
    end
    if decl.init then
      inits[#inits + 1] = decl.init
    end
  end
  return children(inits)
end

HANDLERS["ClassDeclaration"] = function(node, ctx)
  local b = M.declare(ctx.scope, node.name, "let", node)
  if b and ctx.stmt_index then
    b.stmt_index = ctx.stmt_index
  end
  local kids = {}
  if node.superClass then
    kids[#kids + 1] = node.superClass
  end
  for _, member in ipairs(node.body) do
    kids[#kids + 1] = member
  end
  return children(kids)
end

-- Special structural handlers.

HANDLERS["CatchClause"] = function(node, ctx)
  -- Catch creates its own scope for the catch parameter (§14.3.3).
  local catch_scope = M.new("catch", ctx.scope, node, ctx.scope.strict)
  M.add_child(ctx.scope, catch_scope)
  if node.param then
    local names = M.extract_binding_names(node.param)
    for _, name in ipairs(names) do
      M.declare(catch_scope, name, "catch", node.param)
    end
  end
  return {
    children = { node.body },
    ctx_patch = { scope = catch_scope, in_delete = false, in_typeof = false },
  }
end

local function handle_for_statement(node, ctx)
  -- for-scopes are only created for let/const declarations; var declarations
  -- hoist out to the nearest var-scoped container, so no new scope is needed.
  local for_scope = nil
  if node.init and node.init.type == "VariableDeclaration" then
    if node.init.kind ~= "var" then
      for_scope = M.new("for", ctx.scope, node, ctx.scope.strict)
      M.add_child(ctx.scope, for_scope)
    end
  end
  local walk_scope = for_scope or ctx.scope
  local kids = {}
  if node.init then
    kids[#kids + 1] = node.init
  end
  if node.test then
    kids[#kids + 1] = node.test
  end
  if node.update then
    kids[#kids + 1] = node.update
  end
  kids[#kids + 1] = node.body
  return {
    children = kids,
    ctx_patch = { scope = walk_scope, in_delete = false, in_typeof = false },
  }
end
HANDLERS["ForStatement"] = handle_for_statement

local function handle_for_iter(node, ctx)
  -- Same for-scope logic as ForStatement: only needed for let/const.
  local for_scope = nil
  if node.left and node.left.type == "VariableDeclaration" then
    if node.left.kind ~= "var" then
      for_scope = M.new("for", ctx.scope, node, ctx.scope.strict)
      M.add_child(ctx.scope, for_scope)
    end
  end
  local walk_scope = for_scope or ctx.scope
  local kids = {}
  if node.left then
    kids[#kids + 1] = node.left
  end
  if node.right then
    kids[#kids + 1] = node.right
  end
  kids[#kids + 1] = node.body
  return {
    children = kids,
    ctx_patch = { scope = walk_scope, in_delete = false, in_typeof = false },
  }
end
HANDLERS["ForOfStatement"] = handle_for_iter
HANDLERS["ForInStatement"] = handle_for_iter

HANDLERS["SwitchStatement"] = function(node, ctx)
  -- Track switch statements on the scope so analysis.lua can check for
  -- duplicate let/const across case clauses (same switch scope).
  ctx.scope.switches = ctx.scope.switches or {}
  ctx.scope.switches[#ctx.scope.switches + 1] = node
  -- Flatten cases: walk discriminant, then each case.test + case.consequent.
  -- SwitchCase nodes themselves are never visited.
  local kids = { node.discriminant }
  for _, case in ipairs(node.cases) do
    if case.test then
      kids[#kids + 1] = case.test
    end
    for _, stmt in ipairs(case.consequent) do
      kids[#kids + 1] = stmt
    end
  end
  return children(kids)
end

-- opts-mutation handlers.

HANDLERS["DeleteExpression"] = function(node, ctx)
  return { children = { node.argument }, ctx_patch = { in_delete = true } }
end

HANDLERS["TypeofExpression"] = function(node, ctx)
  return { children = { node.argument }, ctx_patch = { in_typeof = true } }
end

-- Leaf: Identifier.

HANDLERS["Identifier"] = function(node, ctx)
  if ctx.parent then
    -- Skip non-computed property keys — they're not variable references,
    -- just object literal keys or member expression property names.
    if
      ctx.parent.type == "MemberExpression"
      and ctx.parent.property == node
      and not ctx.parent.computed
    then
      return nil
    end
    if ctx.parent.type == "Property" and ctx.parent.key == node and not ctx.parent.computed then
      return nil
    end
  end
  ctx.scope.references[#ctx.scope.references + 1] = {
    name = node.name,
    node = node,
    in_typeof = ctx.in_typeof or false,
    in_delete = ctx.in_delete or false,
  }
  return nil
end

-- Collapsed pure-recursion handlers (Category C — each was a 3–5 line
-- if-block, now a one-liner child-list declaration).
-- All use children() helper to reset in_delete/in_typeof flags (matching
-- the original walk which drops opts at every non-special handler).

HANDLERS["IfStatement"] = function(n)
  return children(compact({ n.test, n.consequent, n.alternate }))
end
HANDLERS["WhileStatement"] = function(n)
  return children({ n.test, n.body })
end
HANDLERS["DoWhileStatement"] = function(n)
  return children({ n.body, n.test })
end
HANDLERS["TryStatement"] = function(n)
  local kids = { n.block }
  if n.handler then
    kids[#kids + 1] = n.handler
  end
  if n.finalizer then
    kids[#kids + 1] = n.finalizer
  end
  return children(kids)
end
HANDLERS["ReturnStatement"] = function(n)
  return children(optional(n.argument))
end
HANDLERS["ThrowStatement"] = function(n)
  return children(optional(n.argument))
end
HANDLERS["ExpressionStatement"] = function(n)
  return children({ n.expression })
end
HANDLERS["CallExpression"] = function(n)
  return children(children_plus_args(n.callee, n.arguments))
end
HANDLERS["MemberExpression"] = function(n)
  return children({ n.object, n.property })
end
HANDLERS["BinaryExpression"] = function(n)
  return children({ n.left, n.right })
end
HANDLERS["UnaryExpression"] = function(n)
  return children({ n.argument })
end
HANDLERS["UpdateExpression"] = function(n)
  return children({ n.argument })
end
HANDLERS["ConditionalExpression"] = function(n)
  return children({ n.test, n.consequent, n.alternate })
end
HANDLERS["NewExpression"] = function(n)
  return children(children_plus_args(n.callee, n.arguments))
end
HANDLERS["SequenceExpression"] = function(n)
  return children(n.expressions)
end
HANDLERS["ObjectExpression"] = function(n)
  return children(n.properties)
end
HANDLERS["ArrayExpression"] = function(n)
  return children(compact(n.elements))
end
HANDLERS["TemplateLiteral"] = function(n)
  return children(n.expressions)
end
HANDLERS["VoidExpression"] = function(n)
  return children({ n.argument })
end
HANDLERS["AssignmentExpression"] = function(n)
  return children({ n.left, n.right })
end
HANDLERS["SpreadElement"] = function(n)
  return children({ n.argument })
end
HANDLERS["AssignmentPattern"] = function(n)
  return { children = { n.left, n.right } }
end
HANDLERS["ObjectPattern"] = function(n)
  return children(n.properties)
end
HANDLERS["ArrayPattern"] = function(n)
  return children(compact(n.elements))
end
HANDLERS["Property"] = function(n)
  return children({ n.key, n.value })
end
HANDLERS["RestElement"] = function(n)
  return children({ n.argument })
end
HANDLERS["LabelledStatement"] = function(n)
  return children({ n.body })
end
HANDLERS["ClassExpression"] = function(n)
  return children(n.body)
end

-- Excluded types (preserve original fall-through behaviour):
--   ChainExpression  — no handler → no descent (skip: #1085)
--   SwitchCase       — never visited; SwitchStatement flattens
--   TemplateElement  — never visited; TemplateLiteral recurses only expressions
--   VariableDeclarator — never visited; VariableDeclaration walks .init directly

-- ---------------------------------------------------------------------------
-- Visit wrapper
-- ---------------------------------------------------------------------------

--- Visitor callback for traversal.walk_scoped. Annotates every node with its
--- enclosing scope, then dispatches to HANDLERS for the child-descent spec.
--- @param node table  current AST node
--- @param ctx table    threaded state (scope, parent, stmt_index, in_delete, in_typeof)
--- @return table|nil  child-descent spec, or nil for leaf/fall-through
local function visit(node, ctx)
  if node.type then
    _scope_map[node] = ctx.scope
  end
  local h = HANDLERS[node.type]
  if not h then
    return nil
  end -- unlisted → no descent (preserves fall-through, incl. ChainExpression #1085)
  return h(node, ctx)
end

-- ---------------------------------------------------------------------------
-- Build
-- ---------------------------------------------------------------------------

--- Build a scope tree from a parsed AST.
--- @param ast table Program node from parser
--- @return table root scope (global)
function M.build(ast)
  local root = M.new("global", nil, ast, ast.strict or false)
  _scope_map = {}
  traversal.walk_scoped(
    ast,
    visit,
    { scope = root, parent = nil, stmt_index = nil, in_delete = false, in_typeof = false }
  )
  root.scope_map = _scope_map
  _scope_map = nil
  return root
end

return M
