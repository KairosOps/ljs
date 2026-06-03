--- Scope tree data structure for JavaScript semantic analysis.
--- Pure data structure — no AST walking, no integration with the parser or
--- transpiler. Consumers build and query the tree via the public API.
---
--- Based on ECMAScript Environment Record hierarchy (§9.1.1):
---   var declarations hoist to the nearest var-scoped container (function/global/module).
---   let/const are block-scoped with duplicate-rejection semantics (§14.3).
---
--- API: new, declare, resolve, add_child, children_of_type.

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
  }
end

--- Declare a binding in this scope.
--- var duplicates in the same scope merge (return existing binding).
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
    if kind == "var" and existing.kind == "var" then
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

return M
