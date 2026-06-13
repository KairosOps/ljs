--- Shared AST traversal engine.
---
--- A single depth-first, pre-order walker that encapsulates the two boundary
--- rules that were copy-pasted across ~9 recursive walkers in `analysis.lua`:
---
---   1. Child selection that skips property-name slots. For a non-computed
---      `MemberExpression` the `.property` is an IdentifierName (a name, not a
---      reference) and is never recursed into; likewise the `.key` of a
---      non-computed `Property`. Computed forms (`obj[expr]`, `{ [expr]: v }`)
---      ARE references and are recursed into.
---   2. Depth-first pre-order traversal with a parent pointer threaded through.
---
--- Per-walker boundaries (function / loop / switch, with their subtle
--- variations like the arrow-function exception or label-conditional loops) are
--- NOT baked in here. Each caller states its own boundary via the `descend`
--- hook, so the engine stays generic while every walker keeps its exact
--- barrier set.
---
--- Three entry points share the same core:
---   * `walk`         — read-only query; `visit` returns truthy to HALT.
---   * `transform`    — returns a rebuilt shallow copy; `xform` returns a node to
---                       splice in (stopping descent) or nil to copy-and-descend.
---   * `walk_scoped`  — visitor-driven state-threading walker; `visit` returns a
---                       child-descent spec with ctx patches. Used by the scope
---                       builder (scope.lua) to thread `current_scope`, `stmt_index`,
---                       `in_delete`, and `in_typeof` through the AST.
---
--- ECMAScript references:
---   §13.3 Property Accessors — a non-computed `MemberExpression . IdentifierName`
---   behaves as `MemberExpression [ <identifier-name-string> ]`; the property
---   name is converted to its StringValue and is never evaluated as an
---   Identifier reference.

local M = {}

local ast = require("ljs.ast")

--- Whether `node[key]` holds a property NAME (not a reference) that the engine
--- must not recurse into. Returns true for non-computed `MemberExpression`'s
--- `property` and non-computed `Property`'s `key`.
local function is_name_slot(node, key)
  local t = node.type
  if t == ast.TYPE_MEMBER_EXPRESSION and not node.computed and key == "property" then
    return true
  end
  if t == ast.TYPE_PROPERTY and not node.computed and key == "key" then
    return true
  end
  return false
end

--- Default child selection: a flat array of child nodes to recurse into.
--- Skips property-name slots (see `is_name_slot`) and expands array-valued
--- fields into their elements. Used by `walk` when no `opts.children` override
--- applies.
local function children_of(node)
  local out = {}
  for k, v in pairs(node) do
    if type(v) == "table" and not is_name_slot(node, k) then
      if v.type == nil then
        -- array of nodes: expand into elements
        for _, elem in pairs(v) do
          if type(elem) == "table" then
            out[#out + 1] = elem
          end
        end
      else
        out[#out + 1] = v
      end
    end
  end
  return out
end

M.children_of = children_of

--- Build a child ctx by copying the parent ctx (preserving any walker-attached
--- state such as `in_switch`) and setting `depth`/`parent`. A fresh table per
--- child prevents state mutated while visiting one subtree from leaking into a
--- sibling subtree.
local function child_ctx(parent_ctx, parent_node)
  local c = {}
  for k, v in pairs(parent_ctx) do
    c[k] = v
  end
  c.depth = (parent_ctx.depth or 0) + 1
  c.parent = parent_node
  return c
end

--- Resolve the children to recurse into for `node`, honouring an optional
--- `opts.children` override (returns nil to fall back to the default).
local function resolve_children(node, opts)
  if opts and opts.children then
    local override = opts.children(node)
    if override ~= nil then
      return override
    end
  end
  return children_of(node)
end

--- Query walk: depth-first, pre-order, read-only.
---
--- @param node table          root AST node
--- @param visit fun(node: table, ctx: table): boolean?  pre-order callback; return truthy to HALT the walk
--- @param opts table?         { descend = fun(node, ctx): boolean, children = fun(node): table[]? }
--- @param ctx table?          { depth = 0, parent = nil }; threaded/extended by the engine
--- @return boolean truthy if `visit` halted the walk
function M.walk(node, visit, opts, ctx)
  if type(node) ~= "table" then
    return false
  end
  ctx = ctx or {}
  if ctx.depth == nil then
    ctx.depth = 0
  end
  if visit(node, ctx) then
    return true
  end
  if opts and opts.descend and not opts.descend(node, ctx) then
    return false
  end
  for _, child in ipairs(resolve_children(node, opts)) do
    if M.walk(child, visit, opts, child_ctx(ctx, node)) then
      return true
    end
  end
  return false
end

--- Transform: returns a rebuilt shallow copy. The original tree is not mutated.
---
--- `xform` may set state on `ctx` (e.g. mark `ctx.in_switch` when entering a
--- switch); that state propagates into the subtree via the per-child ctx and
--- does not leak to siblings.
---
--- @param node table              root AST node
--- @param xform fun(node: table, ctx: table): table?  return a REPLACEMENT node (stops descent
---                                                   into it) or nil to copy-and-descend
--- @param opts table?             { descend = fun(node, ctx): boolean }
--- @param ctx table?              { depth = 0, parent = nil }
--- @return table  transformed AST node
function M.transform(node, xform, opts, ctx)
  if type(node) ~= "table" then
    return node
  end
  ctx = ctx or {}
  if ctx.depth == nil then
    ctx.depth = 0
  end
  local replaced = xform(node, ctx)
  if replaced ~= nil then
    return replaced
  end
  if opts and opts.descend and not opts.descend(node, ctx) then
    return node
  end
  local copy = {}
  for k, v in pairs(node) do
    if type(v) == "table" and not is_name_slot(node, k) then
      copy[k] = M.transform(v, xform, opts, child_ctx(ctx, node))
    else
      copy[k] = v
    end
  end
  return copy
end

--- State-threading depth-first walker for the scope builder.
---
--- Reuses child_ctx (ctx copy + depth/parent threading). Does NOT use
--- children_of / is_name_slot — child selection is entirely visitor-driven
--- so each node type reproduces the scope builder's exact traversal.
---
--- @param node table        root AST node
--- @param visit fun(node, ctx): table?  visitor; returns a child-descent spec (below)
--- @param ctx table          caller-defined threaded state (e.g. {scope, parent, depth, stmt_index, in_delete, in_typeof})
---
--- Child-descent spec returned by visit:
---   nil                      → leaf / self-managed: do not descend
---   { children = <list>, ctx_patch = <table?> }
---     <list> entries:
---       a plain node N                 → recurse N with child_ctx(ctx,node) merged with ctx_patch
---       { node = N, ctx_patch = P }    → recurse N with child_ctx(ctx,node) merged with ctx_patch then P
---     ctx_patch keys with value nil delete the key from the child ctx (used to reset flags)
function M.walk_scoped(node, visit, ctx)
  if type(node) ~= "table" then return end
  ctx = ctx or {}
  if ctx.depth == nil then ctx.depth = 0 end
  local spec = visit(node, ctx)
  if spec == nil then return end
  local patch = spec.ctx_patch or {}
  for _, entry in ipairs(spec.children) do
    local child, cpatch
    if type(entry) == "table" and entry.node ~= nil then
      child = entry.node
      cpatch = entry.ctx_patch
    else
      child = entry
      cpatch = nil
    end
    local cctx = child_ctx(ctx, node)
    for k, v in pairs(patch) do
      cctx[k] = v
    end
    if cpatch then
      for k, v in pairs(cpatch) do
        cctx[k] = v
      end
    end
    M.walk_scoped(child, visit, cctx)
  end
end

return M
