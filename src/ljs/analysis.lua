--- Semantic analysis passes and AST analysis queries.
---
--- Three groups of functionality (all query-only — this module never mutates
--- the scope tree or emits code):
---
---   1. Semantic analysis passes
---      - check_undeclared: finds references with no binding or global
---      - check_tdz:       enforces Temporal Dead Zone for let/const/class
---
---   2. AST analysis helpers (pure structural queries used by the transpiler)
---      - body_references_arguments, body_uses_this, references_identifier
---      - params_reference_arguments, param_defaults_reference_arguments
---      - is_pattern, is_proto_member, has_spread_element
---
---   3. Control flow analysis & transformation
---      - has_continue, has_continue_for, body_ends_unconditionally
---      - detect_control_flow, transform_control_flow
---
--- This module is NOT responsible for:
---   - scope tree construction (→ ljs.scope)
---   - Lua source generation     (→ ljs.codegen / ljs.transpile)
---
--- The recursive walkers in groups 2 and 3 (references_identifier,
--- body_references_arguments, body_uses_this, body_has_direct_eval, has_continue,
--- has_continue_for, detect_control_flow, transform_control_flow) share a single
--- depth-first traversal engine (→ ljs.traversal). Each walker states its own
--- function/loop/switch boundary via the engine's `descend` hook.
---
--- ECMAScript references:
---   undeclared check: §9.4.1 ScriptJob abstract operation
---   TDZ: §14.2.1, §14.3.1.1, §14.3.2.1 (let/const/class before initialization)

local scope_mod = require("ljs.scope")
local ast = require("ljs.ast")
local traversal = require("ljs.traversal")

local M = {}

local FUNCTION_TYPES = scope_mod.FUNCTION_TYPES

--- Set of identifier names treated as predefined globals during undeclared checks.
--- Mixes standard JS globals (Error, console, JSON, …) with Lua runtime globals
--- (tostring, pcall, setmetatable, …) that ljs exposes to transpiled code.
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
  eval = true,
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
  Symbol = true,
  Date = true,
  RegExp = true,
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

--- Check for undeclared variable references in a scope tree.
--- Walks every scope, resolves each reference against the scope tree and the
--- provided globals set.  Skips references inside `typeof` and `delete`
--- expressions (they are safe per ES spec — never throw ReferenceError).
---
--- @param root table  root scope node (from scope.build)
--- @param opts table?  { globals = { [name]=true, … } }  (default: DEFAULT_GLOBALS)
--- @return table  list of { name, node, scope } entries for unresolved references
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

--- Return a new name set containing only the entries of `names` that are NOT
--- in `shadowed`. Used to drop names that a CatchClause / BlockStatement binds
--- locally — those refer to a different binding and so cannot constitute a TDZ
--- violation for the outer name.
local function filter_names(names, shadowed)
  local filtered = {}
  for name in pairs(names) do
    if not shadowed[name] then
      filtered[name] = true
    end
  end
  return filtered
end

--- Collect the set of names bound by block-scoped declarations directly inside
--- a BlockStatement's body: let/const (NOT var — it is function-scoped),
--- FunctionDeclaration, and ClassDeclaration. These shadow outer bindings for
--- the duration of the block (§14.2.3 BlockDeclarationInstantiation).
local function block_shadowed_names(block_node)
  local shadowed = {}
  for _, stmt in ipairs(block_node.body) do
    local t = stmt.type
    if t == ast.TYPE_VARIABLE_DECLARATION and stmt.kind ~= "var" then
      for _, decl in ipairs(stmt.declarations) do
        for _, n in ipairs(scope_mod.extract_binding_names(decl.name)) do
          shadowed[n] = true
        end
      end
    elseif t == ast.TYPE_FUNCTION_DECLARATION then
      if stmt.name then
        shadowed[stmt.name] = true
      end
    elseif t == ast.TYPE_CLASS_DECLARATION then
      if stmt.name then
        shadowed[stmt.name] = true
      end
    end
  end
  return shadowed
end

--- Search `node` for any Identifier whose name is in `names` and resolves to a
--- real binding via `scope_mod.resolve(scope_node, name)`.  Stops at function
--- boundaries (a nested function is a different scope).  For CatchClause /
--- BlockStatement, names bound locally are filtered out of the search set —
--- they refer to a different binding and so cannot constitute a TDZ violation.
---
--- Implemented on the shared `traversal.walk` engine. The (possibly filtered)
--- name set is threaded through `ctx.names`: the visit callback rebinds it at
--- CatchClause (§14.15.2 — catch param BoundNames) and BlockStatement
--- boundaries, and each child receives a fresh copy via `child_ctx`, so a
--- subtree's filtering never leaks to a sibling. The `descend` hook is the
--- function barrier (FUNCTION_TYPES) plus an empty-set early exit; the
--- `children` override skips the CatchClause param bindings.
local function references_name_in(node, names, scope_node)
  if not node or type(node) ~= "table" then
    return nil
  end
  local found = nil
  traversal.walk(node, function(n, ctx)
    local t = n.type
    if t == ast.TYPE_IDENTIFIER then
      if ctx.names[n.name] and scope_mod.resolve(ctx.scope_node, n.name) then
        found = n.name
        return true -- halt the walk
      end
      return nil
    end
    if t == ast.TYPE_CATCH_CLAUSE then
      local shadowed = {}
      if n.param then
        for _, bn in ipairs(scope_mod.extract_binding_names(n.param)) do
          shadowed[bn] = true
        end
      end
      ctx.names = filter_names(ctx.names, shadowed)
      return nil
    end
    if t == ast.TYPE_BLOCK_STATEMENT then
      ctx.names = filter_names(ctx.names, block_shadowed_names(n))
      return nil
    end
  end, {
    descend = function(n, ctx)
      -- function barrier: a nested function opens a new scope
      if FUNCTION_TYPES[n.type] then
        return false
      end
      -- empty-set early exit: nothing left to find in this subtree
      if not next(ctx.names) then
        return false
      end
      return true
    end,
    children = function(n)
      if n.type == ast.TYPE_CATCH_CLAUSE then
        return { n.body }
      end
      return nil
    end,
  }, {
    names = names,
    scope_node = scope_node,
  })
  return found
end

--- Check a destructuring pattern for TDZ violations in its default values.
--- ES semantics: each binding becomes available immediately after its initializer
--- completes, so `let { a = b, b } = …` is a TDZ error but `let { b, a = b } = …`
--- is not.  We remove each binding from tdz_set as soon as it is processed.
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

--- Get the statement list associated with a scope node (block body, function body, etc.).
--- Returns nil if the scope has no iterable statement list.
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

--- Check a single statement for TDZ violations and remove initialised names from tdz_set.
--- Two phases: (1) check if the statement references any name still in current_tdz,
--- (2) remove any let/const/class names declared by this statement from tdz_set
--- so they are no longer dead for subsequent statements.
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

--- Check TDZ for let/const bindings in a block/function/global scope.
--- Builds a tdz_set mapping binding names → their statement index, then walks
--- statements in order, checking each against only names declared at or after
--- that statement index.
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

--- TDZ check for switch statements, which have flat scoping across all cases.
--- We assign a single global index across all case consequents so that a
--- let/const declared in one case is dead in all preceding cases.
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

--- TDZ check for for-loop scopes (ForStatement, ForInStatement, ForOfStatement).
--- The loop's own bindings are dead in the init/right/test/update expressions.
--- For destructuring in for-of/for-in, also checks defaults against the tdz_set.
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

local function check_param_defaults_tdz(scope_node)
  local node = scope_node.node
  if not node or not node.params then
    return
  end
  local has_defaults = false
  for _, p in ipairs(node.params) do
    if p.type == "AssignmentPattern" then
      has_defaults = true
      break
    end
  end
  if not has_defaults then
    return
  end

  local tdz_set = {}
  for _, p in ipairs(node.params) do
    for _, name in ipairs(scope_mod.extract_binding_names(p)) do
      tdz_set[name] = true
    end
  end

  for _, p in ipairs(node.params) do
    if p.type == "AssignmentPattern" then
      local found = references_name_in(p.right, tdz_set, scope_node)
      if found then
        tdz_err(found)
      end
      local binding = p.left
      if
        binding.type == "ObjectPattern"
        or binding.type == "ArrayPattern"
        or binding.type == "AssignmentPattern"
      then
        check_destructuring_tdz(binding, tdz_set, scope_node)
      end
    end
    for _, name in ipairs(scope_mod.extract_binding_names(p)) do
      tdz_set[name] = nil
    end
  end
end

--- Enforce Temporal Dead Zone rules across an entire scope tree.
--- Walks the tree checking block scopes, for-loop scopes, and switch statements.
--- Throws an error with a ReferenceError message on violation.
---
--- @param root table  root scope node (from scope.build)
function M.check_tdz(root)
  local function visit(scope_node)
    check_scope_tdz(scope_node)
    if scope_node.type == "function" then
      check_param_defaults_tdz(scope_node)
    end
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

--- Extract the binding name from a simple parameter node.
--- Returns the name string for Identifier, AssignmentPattern (left.name),
--- and RestElement (argument.name).  Returns nil for patterns.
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

--- Check whether an AST subtree contains a reference to an identifier by name.
--- Stops at function boundaries (new scope — `this` inside is a different `this`).
--- For non-computed MemberExpression, only walks the object (property is not a reference).
--- For non-computed Property, only walks the value (key is not a reference).
--- For CatchClause, skips the catch parameter if it shadows `name`.
---
--- @param node table   AST node to search
--- @param name string  identifier name to look for
--- @return boolean
function M.references_identifier(node, name)
  if type(node) ~= "table" then
    return false
  end
  local found = false
  traversal.walk(node, function(n)
    if n.type == ast.TYPE_IDENTIFIER and n.name == name then
      found = true
      return true -- halt the walk
    end
  end, {
    descend = function(n)
      return not FUNCTION_TYPES[n.type]
    end,
    -- CatchClause param shadows `name`: if `name` is among the catch param's
    -- BoundNames, the body's `name` refers to the catch binding, not the outer
    -- one — do not recurse. Handles both BindingIdentifier and destructuring
    -- (ObjectPattern/ArrayPattern) params via extract_binding_names.
    children = function(n)
      if n.type == ast.TYPE_CATCH_CLAUSE then
        for _, bn in ipairs(scope_mod.extract_binding_names(n.param)) do
          if bn == name then
            return {} -- shadowed: nothing to recurse into
          end
        end
        return { n.body } -- recurse body only, never the param bindings
      end
      return nil -- default property-key-aware child selection
    end,
  })
  return found
end

--- Check whether an AST subtree references the `arguments` identifier.
--- Stops at regular function boundaries (each function gets its own `arguments`),
--- but NOT at arrow functions (they inherit the enclosing `arguments`).
---
--- @param node table  AST node (typically a function body)
--- @return boolean
function M.body_references_arguments(node)
  if type(node) ~= "table" then
    return false
  end
  local found = false
  traversal.walk(node, function(n)
    if n.type == ast.TYPE_IDENTIFIER and n.name == "arguments" then
      found = true
      return true -- halt the walk
    end
  end, {
    -- arrows inherit `arguments`; only FunctionDeclaration/Expression are barriers
    descend = function(n)
      return n.type ~= ast.TYPE_FUNCTION_DECLARATION and n.type ~= ast.TYPE_FUNCTION_EXPRESSION
    end,
  })
  return found
end

--- Check whether any parameter default value in a destructuring pattern references `arguments`.
--- Recursively walks ObjectPattern, ArrayPattern, and AssignmentPattern nodes,
--- checking only the right-hand side (default) of AssignmentPattern nodes.
---
--- @param node table  a pattern node (ObjectPattern, ArrayPattern, AssignmentPattern)
--- @return boolean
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

--- Check whether an AST subtree uses `this` or `super`.
--- Stops at regular function boundaries (their own `this`), but NOT at arrow
--- functions (they inherit `this` from the enclosing scope).
---
--- @param node table  AST node (typically a function body)
--- @return boolean
function M.body_uses_this(node)
  if type(node) ~= "table" then
    return false
  end
  local found = false
  traversal.walk(node, function(n)
    if n.type == ast.TYPE_THIS_EXPRESSION or n.type == ast.TYPE_SUPER_EXPRESSION then
      found = true
      return true -- halt the walk
    end
  end, {
    -- arrows inherit `this`; only FunctionDeclaration/Expression are barriers
    descend = function(n)
      return n.type ~= ast.TYPE_FUNCTION_DECLARATION and n.type ~= ast.TYPE_FUNCTION_EXPRESSION
    end,
  })
  return found
end

--- Check whether an AST subtree references `super` (SuperProperty / SuperCall).
--- Arrow functions inherit `super` from the enclosing method, so the walk
--- descends into them; only regular FunctionDeclaration/Expression are
--- barriers (their own super binding).
---
--- @param node table  AST node (typically a function body)
--- @return boolean
function M.uses_super(node)
  if type(node) ~= "table" then
    return false
  end
  local found = false
  traversal.walk(node, function(n)
    if n.type == ast.TYPE_SUPER_EXPRESSION then
      found = true
      return true -- halt the walk
    end
  end, {
    descend = function(n)
      return n.type ~= ast.TYPE_FUNCTION_DECLARATION and n.type ~= ast.TYPE_FUNCTION_EXPRESSION
    end,
  })
  return found
end

--- Check whether a function body contains a direct eval call
--- (an unshadowed `eval(...)` call, not inside a nested function).
--- Eval can access `this`, so the caller must bind _ljs_arrow_this.
--- @param node table  AST node
--- @return boolean
function M.body_has_direct_eval(node)
  if type(node) ~= "table" then
    return false
  end
  local found = false
  traversal.walk(node, function(n)
    if n.type == ast.TYPE_CALL_EXPRESSION then
      local callee = n.callee
      if callee and callee.type == ast.TYPE_IDENTIFIER and callee.name == "eval" then
        found = true
        return true -- halt the walk
      end
    end
  end, {
    descend = function(n)
      return not FUNCTION_TYPES[n.type]
    end,
  })
  return found
end

--- Check whether a node is a destructuring pattern.
--- @param p table  AST node
--- @return boolean  true if ArrayPattern or ObjectPattern
function M.is_pattern(p)
  return p.type == ast.TYPE_ARRAY_PATTERN or p.type == ast.TYPE_OBJECT_PATTERN
end

--- Check whether an AST subtree contains a SuperProperty access
--- (super.x / super[k]), as opposed to a SuperCall (super()).
--- Used to decide whether a constructor closure must capture its own class
--- name (the [[HomeObject]] is Class.prototype) — super() alone only needs
--- the parent constructor, which is already in scope.
--- Arrow functions inherit `super`, so the walk descends into them; only
--- regular FunctionDeclaration/Expression are barriers.
---
--- @param node table  AST node (typically a function body)
--- @return boolean
function M.uses_super_property(node)
  if type(node) ~= "table" then
    return false
  end
  local found = false
  traversal.walk(node, function(n)
    if
      n.type == ast.TYPE_MEMBER_EXPRESSION
      and n.object ~= nil
      and n.object.type == ast.TYPE_SUPER_EXPRESSION
    then
      found = true
      return true -- halt the walk
    end
  end, {
    descend = function(n)
      return n.type ~= ast.TYPE_FUNCTION_DECLARATION and n.type ~= ast.TYPE_FUNCTION_EXPRESSION
    end,
  })
  return found
end

--- Check whether any parameter default value in a params list references `arguments`.
--- If a parameter is explicitly named `arguments`, the implicit `arguments` object
--- is shadowed and this returns false (no need to alias it).
---
--- @param params table  list of parameter AST nodes
--- @return boolean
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

--- Check whether a MemberExpression accesses the `__proto__` property.
--- Matches both dotted (`obj.__proto__`) and computed-string (`obj["__proto__"]`)
--- forms — both trigger ES prototype-pollution semantics.
---
--- @param node table  MemberExpression AST node
--- @return boolean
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

--- Check whether a list of nodes (typically CallExpression arguments or
--- ArrayExpression elements) contains at least one SpreadElement.
---
--- @param nodes table  list of AST nodes
--- @return boolean
function M.has_spread_element(nodes)
  for _, n in ipairs(nodes) do
    if n.type == ast.TYPE_SPREAD_ELEMENT then
      return true
    end
  end
  return false
end

--- Check whether an AST subtree contains a `continue` statement that targets the
--- *enclosing* loop.  Stops at nested loops (their `continue` targets *them*, not
--- the outer loop) and at function boundaries.
---
--- @param node table  AST node (typically a loop body)
--- @return boolean
function M.has_continue(node)
  if type(node) ~= "table" then
    return false
  end
  local found = false
  traversal.walk(node, function(n)
    if n.type == ast.TYPE_CONTINUE_STATEMENT then
      found = true
      return true -- halt the walk
    end
  end, {
    descend = function(n)
      return not ast.ITERATION_TYPES[n.type] and not FUNCTION_TYPES[n.type]
    end,
  })
  return found
end

--- Like has_continue, but scoped to a specific set of loop labels.
--- Unlabeled `continue` always matches.  Labeled `continue` matches only if its
--- label is in `loop_labels`.  Stops at nested loops unless their label is in
--- `loop_labels` (an inner loop's unlabeled continue targets that inner loop, not us).
---
--- @param node table       AST node (typically a loop body)
--- @param loop_labels table list of label strings for the target loop(s)
--- @return boolean
function M.has_continue_for(node, loop_labels)
  if type(node) ~= "table" then
    return false
  end
  local found = false
  traversal.walk(node, function(n)
    if n.type == ast.TYPE_CONTINUE_STATEMENT then
      if not n.label then
        found = true
        return true -- unlabeled continue targets the enclosing loop
      end
      for _, lbl in ipairs(loop_labels) do
        if lbl == n.label then
          found = true
          return true
        end
      end
    end
  end, {
    descend = function(n)
      if FUNCTION_TYPES[n.type] then
        return false
      end
      if ast.ITERATION_TYPES[n.type] then
        -- label-conditional: only descend into a nested loop when the target
        -- loop has labels (we are looking for a labeled continue inside it).
        return #loop_labels > 0
      end
      return true
    end,
  })
  return found
end

--- Check whether a block (or single statement) ends with an unconditional
--- control-flow statement (break, return, or throw).  Used to determine
--- whether a switch case "falls through" to the next case.
---
--- @param node table  BlockStatement or any statement AST node
--- @return boolean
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

--- Walk an AST subtree and collect the set of control-flow effects that escape it.
--- Returns a table with some combination of:
---   break_            — any break escapes
---   break_unlabeled   — an unlabeled break escapes
---   break_labeled     — { [label]=true } set of labeled breaks that escape
---   continue_         — any continue escapes
---   continue_unlabeled — an unlabeled continue escapes
---   continue_labeled  — { [label]=true } set of labeled continues that escape
---   return_           — a return escapes
---
--- Breaks inside switch bodies are NOT counted (they don't escape the switch).
--- Loops and functions are boundaries — their inner control flow doesn't escape.
---
--- @param node table      AST node
--- @param in_switch boolean?  true when recursing inside a switch (suppresses break)
--- @return table|nil  control-flow summary, or nil if none escape
function M.detect_control_flow(node, in_switch)
  if type(node) ~= "table" then
    return nil
  end
  local result = nil

  local function record(kind, label)
    if not result then
      result = {}
    end
    result[kind] = true
    if kind == "break_" then
      if label then
        result.break_labeled = result.break_labeled or {}
        result.break_labeled[label] = true
      else
        result.break_unlabeled = true
      end
    elseif kind == "continue_" then
      if label then
        result.continue_labeled = result.continue_labeled or {}
        result.continue_labeled[label] = true
      else
        result.continue_unlabeled = true
      end
    end
  end

  traversal.walk(node, function(n, ctx)
    local t = n.type
    if t == ast.TYPE_BREAK_STATEMENT then
      if not ctx.in_switch then
        record("break_", n.label)
      end
    elseif t == ast.TYPE_CONTINUE_STATEMENT then
      record("continue_", n.label)
    elseif t == ast.TYPE_RETURN_STATEMENT then
      record("return_")
    elseif t == ast.TYPE_SWITCH_STATEMENT then
      -- mark the subtree: breaks inside a switch body do not escape it
      ctx.in_switch = true
    end
  end, {
    descend = function(n)
      return not ast.ITERATION_TYPES[n.type] and not FUNCTION_TYPES[n.type]
    end,
  }, {
    in_switch = in_switch,
  })
  return result
end

local DUMMY_TOKEN = { line = 0, col = 0 }

-- Build a synthetic `throw { _ljs_cf = kind, [_ljs_lbl = label], [_ljs_v = value] }`
-- statement used to encode control flow that Lua cannot express natively.
local function cf_throw(kind, label, value)
  local props = {
    ast.property(
      ast.identifier("_ljs_cf", DUMMY_TOKEN),
      ast.string_literal(kind, DUMMY_TOKEN),
      false,
      DUMMY_TOKEN
    ),
  }
  if label then
    props[#props + 1] = ast.property(
      ast.identifier("_ljs_lbl", DUMMY_TOKEN),
      ast.string_literal(label, DUMMY_TOKEN),
      false,
      DUMMY_TOKEN
    )
  end
  if value then
    props[#props + 1] =
      ast.property(ast.identifier("_ljs_v", DUMMY_TOKEN), value, false, DUMMY_TOKEN)
  end
  return ast.throw_statement(ast.object_expression(props, DUMMY_TOKEN), DUMMY_TOKEN)
end

--- Transform break / continue / return statements into `throw` statements that
--- throw a tagged object (`{ _ljs_cf = "break"|"continue"|"return", ... }`).
--- This lets the codegen wrap blocks in `pcall` to intercept control flow that
--- Lua cannot express natively (e.g. break/continue across if/else branches).
--- Returns a shallow copy of the subtree with transformed nodes; original is not mutated.
---
--- Breaks inside switch bodies are left as-is (they map to Lua's native behavior).
--- Loops and functions are boundaries — their bodies are not transformed.
---
--- @param node table      AST node
--- @param in_switch boolean?  true when recursing inside a switch (preserves breaks)
--- @return table  transformed AST node
function M.transform_control_flow(node, in_switch)
  if type(node) ~= "table" then
    return node
  end
  return traversal.transform(node, function(n, ctx)
    local t = n.type
    if t == ast.TYPE_BREAK_STATEMENT then
      if ctx.in_switch then
        return n -- preserved: breaks inside a switch map to native Lua behavior
      end
      return cf_throw("break", n.label)
    elseif t == ast.TYPE_CONTINUE_STATEMENT then
      return cf_throw("continue", n.label)
    elseif t == ast.TYPE_RETURN_STATEMENT then
      return cf_throw("return", nil, n.argument)
    elseif t == ast.TYPE_SWITCH_STATEMENT then
      -- mark the subtree so breaks inside the switch body are preserved
      ctx.in_switch = true
      return nil -- descend, copying
    end
    return nil -- descend, copying
  end, {
    descend = function(n)
      return not ast.ITERATION_TYPES[n.type] and not FUNCTION_TYPES[n.type]
    end,
  }, {
    in_switch = in_switch,
  })
end

return M
