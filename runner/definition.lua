-- runner.definition — test-tree definition API (describe / it / pending).
--
-- Builds an in-memory tree of test nodes during a registration pass driven by
-- `collect`. Pure library code: no ljs.* imports, stdlib only. Designed to be
-- extracted as a standalone rock (#1117); the only state is a module-local
-- scope stack.
--
-- Node shapes (kind enum is exactly "describe" | "it"):
--   describe: { kind="describe", name=display, fn=fn, tags=tagset, children={...} }
--   it:       { kind="it",       name=display, fn=fn, tags=tagset, line=N }
--   pending:  represented as kind="it" with skip=true and skip_reason=display
--
-- For `it` (and `pending`) the `line` field is the source line of the it()/
-- pending() call (caller's frame), captured via debug.getinfo. Required by the
-- gtest output handler (#1119): every result line is prefixed `file:line: `,
-- matching busted's `element.trace.currentline`. `describe` nodes get NO line.
--
-- Tags are parsed from ` #tag` suffixes on names (see parse_tags) and stripped
-- from the display name. Ancestor-tag unioning is a filtering concern (#1119);
-- here tags are stored per-node only.
--
-- Usage:
--   local definition = require("runner.definition")
--   local tree = definition.collect(function()
--     definition.describe("Utilities", function()
--       definition.it("escape_string: plain text #fast", function() ... end)
--       definition.pending("not yet supported")
--     end)
--   end)

local M = {}

-- Current scope stack. The bottom element during `collect` is a synthetic
-- root container whose `children` become the returned tree. `reset` clears it.
local stack = {}

--- Parse ` #tag` suffixes from a name.
-- Rule (busted-compatible): one-or-more spaces + `#` + [A-Za-z0-9-]+.
-- Each match contributes its capture to a set and is removed from the display
-- name; the result is trimmed of leading/trailing whitespace.
-- @param name (string) raw node name, possibly with tag suffixes
-- @return string display name with tags stripped and ends trimmed
-- @return table tagset { [tag] = true }
local function parse_tags(name)
  local tags = {}
  local display = name:gsub(" +#([%w%-]+)", function(c)
    tags[c] = true
    return ""
  end)
  display = display:gsub("^%s+", ""):gsub("%s+$", "")
  return display, tags
end

--- Build a node of the given kind.
-- For `it` (covers both `it` and `pending`), capture the caller's source line:
-- stack from inside make_node is [make_node=1, M.it/M.pending=2, spec caller=3].
-- `describe` nodes carry no line (they are not result-emitting leaves).
local function make_node(kind, raw_name, fn, skip)
  local display, tags = parse_tags(raw_name)
  local node = {
    kind = kind,
    name = display,
    fn = fn,
    tags = tags,
  }
  if kind == "it" then
    node.line = debug.getinfo(3, "l").currentline
  end
  if kind == "describe" then
    node.children = {}
  end
  if skip then
    node.skip = true
    node.skip_reason = display
  end
  return node
end

--- Attach a node to the current top-of-stack scope (no-op if stack is empty,
--- which only happens when called outside a `collect` — undefined use).
local function attach(node)
  local top = stack[#stack]
  if top then
    table.insert(top.children, node)
  end
end

--- Register a describe scope. Pushes a new scope, runs `fn` immediately
--- (nested describe/it/pending calls attach to this scope), then pops.
-- @param name (string) scope name, may carry ` #tag` suffixes
-- @param fn (function) body that registers children
function M.describe(name, fn)
  local node = make_node("describe", name, fn, false)
  attach(node)
  table.insert(stack, node)
  fn()
  stack[#stack] = nil
end

--- Register a leaf `it` node attached to the current scope. `fn` is stored,
--- NOT run — the executor runs it later.
-- @param name (string) test name, may carry ` #tag` suffixes
-- @param fn (function) test body
function M.it(name, fn)
  local node = make_node("it", name, fn, false)
  attach(node)
end

--- Register a pending (skip) leaf node. `fn`, if given, is stored but never
--- run by the executor.
-- @param name (string) test name, may carry ` #tag` suffixes
-- @param fn (function|nil) optional test body
function M.pending(name, fn)
  local node = make_node("it", name, fn, true)
  attach(node)
end

--- Run `fn` against a fresh synthetic root and return its children as the tree.
-- Errors inside `fn` propagate to the caller; the scope stack is always
-- restored (so a failed collect does not leak state).
-- @param fn (function) registration body (calls describe/it/pending)
-- @return table array of top-level nodes registered
function M.collect(fn)
  local saved = stack
  local root = { kind = "describe", children = {}, tags = {} }
  stack = { root }
  local ok, err = pcall(fn)
  stack = saved
  if not ok then
    error(err)
  end
  return root.children
end

--- Clear the scope stack. Defensive isolation between work items.
function M.reset()
  stack = {}
end

return M
