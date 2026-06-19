-- runner.suite — Suite interface + registry.
--
-- A Suite is a plain table implementing the interface (#1120 §3):
--   name     = string
--   discover = function(opts)             -> work_items[]  (RAW; no cross-cutting filter applied here)
--   register = function(work_item, env)   -> nil           (builds a describe/it tree via env)
--   tags_for = function(work_item)        -> tagset        ({ [tag] = true, ... })
--
-- discover(opts): opts may carry the cross-cutting filter fields (tags,
-- exclude_tags, filter, filter_out) PLUS suite-local fields (ljs_root,
-- ljs_pattern). A suite is FREE to ignore opts entirely (ljs does: its discover
-- does no io.open, so there is nothing to pre-filter) — the central
-- runner.discovery.apply_filters always re-applies on the returned list. A
-- PATH-DECIDABLE suite (test262: tags + id derivable from the path alone) may
-- OPT IN by calling runner.discovery.passes_filters inside discover() to skip
-- the file read for paths that would be filtered out anyway (#1195); this is a
-- pure optimization and does not change collect()'s output.
--
-- Built-in suites ("ljs", "test262") are LAZY-loaded on first access via get().
-- Requiring this module loads NEITHER built-in: the test262 suite transitively
-- imports ljs.transpile via test/test262/engine.lua, and lazy-load isolates the
-- core registry from that dependency (#1120 §1.2). It also keeps the busted
-- single-process runner from caching a real engine that a later test wants to
-- mock.
--
-- File-vs-dir collision: the issue listed `runner/suite.lua` as the deliverable.
-- Lua's package path cannot have both `runner/suite.lua` and `runner/suite/`
-- resolve to the same module name; the DIRECTORY form (`runner/suite/init.lua`)
-- is used, mirroring #1119's resolution for `runner/output/`.
--
-- Test hook: `reset()` clears the registry's name→suite map (does NOT unload
-- already-`require`d built-in modules, which remain cached in package.loaded).

local M = {}

-- name -> suite
local REGISTRY = {}
-- array of names in user-registration order (built-ins excluded; they have a fixed order)
local ORDER = {}

-- Fixed order for built-ins; lazy-loaded on demand.
local BUILTIN_ORDER = { "ljs", "test262" }
local BUILTIN_MODULES = {
  ljs = "runner.suite.ljs",
  test262 = "runner.suite.test262",
}

--- Register a Suite under `name`. Validates minimal shape (discover/register/
--- tags_for must be functions; name must be a non-empty string). Re-registering
--- a name replaces the entry without changing its position in ORDER.
-- @param name (string) non-empty suite name
-- @param suite (table) { name, discover, register, tags_for }
function M.register(name, suite)
  if type(name) ~= "string" or name == "" then
    error("runner.suite.register: name must be a non-empty string", 2)
  end
  if type(suite) ~= "table"
      or type(suite.discover) ~= "function"
      or type(suite.register) ~= "function"
      or type(suite.tags_for) ~= "function" then
    error("runner.suite.register: suite must have discover/register/tags_for functions", 2)
  end
  if not REGISTRY[name] then
    ORDER[#ORDER + 1] = name
  end
  REGISTRY[name] = suite
end

--- Fetch a suite by name. User-registered first; otherwise lazy-load the named
--- built-in on first access (and cache it in the registry).
-- @param name (string) suite name
-- @return table|nil suite, or nil if unknown
function M.get(name)
  if REGISTRY[name] then
    return REGISTRY[name]
  end
  local mod_name = BUILTIN_MODULES[name]
  if not mod_name then
    return nil
  end
  local suite = require(mod_name)
  if not REGISTRY[name] then
    ORDER[#ORDER + 1] = name
  end
  REGISTRY[name] = suite
  return suite
end

--- Return all suites in canonical order: built-ins (in BUILTIN_ORDER) first,
--- then user-registered suites (in registration order). Dedups by name.
-- @return table array of suites
function M.all()
  local list, seen = {}, {}
  for _, name in ipairs(BUILTIN_ORDER) do
    local s = M.get(name)
    if s and not seen[name] then
      seen[name] = true
      list[#list + 1] = s
    end
  end
  for _, name in ipairs(ORDER) do
    if not seen[name] then
      seen[name] = true
      list[#list + 1] = REGISTRY[name]
    end
  end
  return list
end

--- Test hook: clear user registrations. Does NOT unload built-in modules from
--- package.loaded — those are re-fetched lazily on next get().
function M.reset()
  REGISTRY = {}
  ORDER = {}
end

return M
