-- runner.executor — sequential test-tree executor.
--
-- Walks a definition tree (built by runner.definition) depth-first in
-- declaration order, runs each `it` leaf, classifies the outcome
-- (pass / fail / error / skip), and emits one result record per leaf per
-- the FROZEN schema below. Pure library code: no ljs.* imports, stdlib only.
--
-- ## Failure classification (luassert binding)
-- Raw `require("luassert")` throws a plain STRING on assertion failure.
-- busted monkey-patches luassert so failures throw tagged tables instead.
-- To classify assertion failures as `status="fail"` (distinct from raw
-- `error()` which is `status="error"`), this module replicates that binding:
-- `bind_assert` swaps the `_ENV` upvalue of luassert's `__call` so its
-- internal `error()` throws a value carrying FAILURE_MT. Verified on Lua 5.5.
--
-- ## Frozen result-record schema (consumed by #1119/#1120/#1121/#1122)
--   {
--     suite         = "ljs" | "test262",          -- copy of ctx.suite
--     file          = "test/parser/x_spec.lua",   -- copy of ctx.file
--     describe_path = { "Utilities", "escape_string" }, -- root-to-leaf, EXCLUDING it's own name
--     name          = "plain text",               -- it display name (tags stripped)
--     status        = "pass" | "fail" | "error" | "skip",
--     duration_ms   = 0.41,                       -- os.clock() delta * 1000 (float, CPU time)
--     message       = nil | "first line of err",  -- nil for pass; nil|reason for skip
--     trace         = nil | "<stack traceback>",  -- nil for pass & skip
--     line          = 487,                        -- source line of the it()/pending() call in record.file
--   }
-- (#1119 amendment: `line` added — used by the output handler's `file:line`
--  field on every per-test line.)
--
-- Usage:
--   local executor = require("runner.executor")
--   local records = executor.run(tree, { suite = "ljs", file = "f.lua" })

local M = {}

--- Sentinel metatable carried by tagged assertion failures.
M.FAILURE_MT = {
  __type = "runner.failure",
  __tostring = function(e)
    return e.message
  end,
}

--- Build a tagged failure value carrying FAILURE_MT.
-- @param msg (any) value to embed; coerced to string
-- @return table { message = string } with FAILURE_MT
function M.tag_failure(msg)
  local e = { message = tostring(msg) }
  setmetatable(e, M.FAILURE_MT)
  return e
end

--- Whether a value is a tagged assertion failure.
-- @param obj (any) value thrown from a test body
-- @return boolean
function M.is_failure(obj)
  return type(obj) == "table" and getmetatable(obj) == M.FAILURE_MT
end

--- Sentinel metatable carried by a body-signaled skip (#1126). Symmetric to
--- FAILURE_MT: lets a test body `error(executor.tag_skip(reason))` to classify
--- the outcome as status="skip" (vs the registration-time node.skip path).
M.SKIP_MT = {
  __type = "runner.skip",
  __tostring = function(e)
    return e.message
  end,
}

--- Build a tagged skip value carrying SKIP_MT.
-- @param msg (any) value to embed; coerced to string
-- @return table { message = string } with SKIP_MT
function M.tag_skip(msg)
  local e = { message = tostring(msg) }
  setmetatable(e, M.SKIP_MT)
  return e
end

--- Whether a value is a tagged body-signaled skip. Distinct from is_failure:
-- a value carries exactly one metatable, so the two are mutually exclusive.
-- @param obj (any) value thrown from a test body
-- @return boolean
function M.is_skip(obj)
  return type(obj) == "table" and getmetatable(obj) == M.SKIP_MT
end

-- Set of already-bound assert modules. Stored module-locally (NOT on the
-- assert module itself, whose metatable intercepts all field access for its
-- `assert.is.X` chaining and would make any flag appear truthy). Weak keys so
-- a replaced assert module can still be garbage-collected.
local bound_asserts = setmetatable({}, { __mode = "k" })

--- Swap the `_ENV` upvalue of luassert's call functions so their internal
-- `error()` throws a tagged failure instead of a plain string. Idempotent.
--
-- busted (init.lua:117-118) binds TWO functions: the module's `__call`
-- (the `assert(bool, msg)` form) and `assert.is_true`'s `__call` (the shared
-- assertion runner that every `assert.is_X` / `assert.are.X` uses via
-- luassert's `__state_meta`). We mirror that: binding both covers every
-- assertion path. Under busted, busted's own `bindfenv` gives each of these
-- functions a SEPARATE env (breaking upvalue sharing), so binding only one
-- does not propagate — both must be bound.
-- @param assert_mod (table) the luassert module
function M.bind_assert(assert_mod)
  if bound_asserts[assert_mod] then
    return
  end
  local function bind_one(f)
    local i = 1
    while true do
      local name, val = debug.getupvalue(f, i)
      if not name then
        return
      end
      if name == "_ENV" then
        local proxy = setmetatable({
          error = function(msg)
            error(M.tag_failure(msg), 2)
          end,
        }, { __index = val })
        debug.setupvalue(f, i, proxy)
        return
      end
      i = i + 1
    end
  end

  local targets = {}
  local mt = getmetatable(assert_mod)
  if mt and mt.__call then
    targets[#targets + 1] = mt.__call
  end
  local state_mt = assert_mod.is_true and getmetatable(assert_mod.is_true)
  if state_mt and state_mt.__call then
    targets[#targets + 1] = state_mt.__call
  end
  for _, f in ipairs(targets) do
    bind_one(f)
  end
  bound_asserts[assert_mod] = true
end

--- Build a worker env table for `load(chunk, name, "t", env)` and bind the
-- assert module once. The `load` call itself is #1121's job.
-- The env carries a `_G` fallback via metatable (`__index = _G`) so loaded spec
-- files can use `require`, `string`, `table`, etc. (#1120 §1.5: without this,
-- every ljs spec fails on its first top-level `require("ljs.parser")`). The
-- fallback is on the metatable, so it does NOT surface as a record key.
-- @param definition_mod (table) runner.definition
-- @param assert_mod (table) luassert module
-- @return table env with describe/it/pending/assert; metatable __index=_G
function M.make_worker_env(definition_mod, assert_mod)
  M.bind_assert(assert_mod)
  local env = {
    describe = definition_mod.describe,
    it = definition_mod.it,
    pending = definition_mod.pending,
    assert = assert_mod,
  }
  return setmetatable(env, { __index = _G })
end

--- First line of a string (up to first `\n`), trimmed; empty -> sentinel.
-- @param s (string)
-- @return string
local function first_line(s)
  local line = s:match("^([^\n]*)")
  line = line:gsub("^%s+", ""):gsub("%s+$", "")
  if line == "" then
    return "(no message)"
  end
  return line
end

--- xpcall error handler: capture the error value and a live traceback.
-- Called while the stack is still live (before unwinding), so debug.traceback
-- sees the real failing frame.
local function handler(err)
  local s = tostring(err)
  return {
    err = err,
    msg_first = first_line(s),
    trace = debug.traceback(s, 2),
  }
end

--- Shallow-copy a path array so record.describe_path is never shared.
local function copy_path(path)
  local p = {}
  for i, v in ipairs(path) do
    p[i] = v
  end
  return p
end

--- Run a single leaf node and produce its result record.
local function run_leaf(node, path, ctx)
  local rec = {
    suite = ctx.suite,
    file = ctx.file,
    describe_path = copy_path(path),
    name = node.name,
    line = node.line,
  }

  if node.skip then
    rec.status = "skip"
    rec.duration_ms = 0
    rec.message = nil
    rec.trace = nil
    return rec
  end

  if node.fn == nil then
    -- Defensive: an it registered without a body. busted lazily ignores these;
    -- skip is the safe choice.
    rec.status = "skip"
    rec.duration_ms = 0
    rec.message = "no body"
    rec.trace = nil
    return rec
  end

  local t0 = os.clock()
  local ok, info = xpcall(node.fn, handler)
  local t1 = os.clock()
  rec.duration_ms = (t1 - t0) * 1000

  if ok then
    rec.status = "pass"
    rec.message = nil
    rec.trace = nil
  elseif M.is_failure(info.err) then
    rec.status = "fail"
    rec.message = info.msg_first
    rec.trace = info.trace
  elseif M.is_skip(info.err) then
    -- Body-signaled skip (#1126): message = reason first-line, trace = nil.
    -- duration_ms stays the real measured value (the body ran up to the skip).
    rec.status = "skip"
    rec.message = info.msg_first
    rec.trace = nil
  else
    rec.status = "error"
    rec.message = info.msg_first
    rec.trace = info.trace
  end
  return rec
end

--- Walk the tree depth-first in declaration order, emitting one record per leaf.
-- @param tree (table) array of root-level nodes from definition.collect
-- @param ctx (table) { suite = string, file = string }
-- @param on_record (function|nil) if non-nil, invoked once per leaf with its
--   result record immediately after the leaf runs, in walk order. The record
--   is the same table appended to the returned list.
-- @return table array of result records in walk order (identical whether or
--   not on_record is supplied)
function M.run(tree, ctx, on_record)
  local records = {}

  local function walk(nodes, path)
    for _, node in ipairs(nodes) do
      if node.kind == "describe" then
        local child_path = copy_path(path)
        table.insert(child_path, node.name)
        walk(node.children, child_path)
      else
        local rec = run_leaf(node, path, ctx)
        records[#records + 1] = rec
        if on_record then on_record(rec) end
      end
    end
  end

  walk(tree, {})
  return records
end

return M
