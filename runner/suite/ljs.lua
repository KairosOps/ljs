-- runner.suite.ljs — ljs spec-file suite.
--
-- Discovers Lua spec files (work item = file) and registers them by loadfileing
-- the spec against the worker env. Pure stdlib + lfs: NO ljs.* imports (layering
-- rule — runner CORE must be ljs-free; the only ljs seam is test262 via engine).
--
-- Work item shape (FROZEN, plain-serializable per #1117 Decision 2):
--   { suite = "ljs", id = "test/codegen_spec.lua", payload = "test/codegen_spec.lua" }
-- `id` is repo-root-relative (so --filter matching is meaningful); `payload` is
-- the path loadfile should open (same string today).
--
-- discover opts (passed through from discovery.collect):
--   ljs_root    — discovery root (default "test")
--   ljs_pattern — file pattern, Lua regex (default "_spec%.lua$")
--
-- #1195 note: discover() deliberately does NOT opt in to the path-based
-- pre-filter — it does no io.open (only lfs.attributes metadata in walk), so
-- there is no file read to skip. The central runner.discovery.apply_filters
-- handles --tags/--filter for ljs as usual; tags_for always returns {} here.

local lfs = require("lfs")

local M = { name = "ljs" }

--- Depth-first walk; collect file paths (relative to repo root) matching
--- `pattern`. Subdirs are sorted alphabetically for stable order, mirroring
--- engine.lua's discover_suites ordering. `prefix` is the repo-relative path of
--- `dir` (so for ljs_root="test", top-level files become "test/codegen_spec.lua";
--- for ljs_root="test/runner", they become "test/runner/executor_spec.lua").
local function walk(dir, prefix, out, pattern)
  local subdirs = {}
  local ok, iter, obj = pcall(lfs.dir, dir)
  if not ok then
    return
  end
  for entry in iter, obj do
    if entry ~= "." and entry ~= ".." then
      local full = dir .. "/" .. entry
      local repo_rel = prefix .. "/" .. entry
      local attrs = lfs.attributes(full)
      if attrs then
        if attrs.mode == "directory" then
          subdirs[#subdirs + 1] = { full = full, repo_rel = repo_rel }
        elseif attrs.mode == "file" and repo_rel:match(pattern) then
          out[#out + 1] = repo_rel
        end
      end
    end
  end
  table.sort(subdirs, function(a, b) return a.repo_rel < b.repo_rel end)
  for _, sd in ipairs(subdirs) do
    walk(sd.full, sd.repo_rel, out, pattern)
  end
end

--- Discover spec files under opts.ljs_root matching opts.ljs_pattern.
--- Returns RAW work items; cross-cutting filters are applied centrally by
--- runner.discovery.
-- @param opts (table|nil) { ljs_root=string?, ljs_pattern=string? }
-- @return table array of work items
function M.discover(opts)
  opts = opts or {}
  local root = opts.ljs_root or "test"
  local pattern = opts.ljs_pattern or "_spec%.lua$"
  local files = {}
  walk(root, root, files, pattern)
  local items = {}
  for _, f in ipairs(files) do
    items[#items + 1] = { suite = "ljs", id = f, payload = f }
  end
  return items
end

--- Load the spec file (loadfile with the worker env) and run its top-level
--- chunk so its describe/it calls attach to the current definition scope. A
--- loadfile failure (e.g. syntax error) is surfaced as a single synthetic
--- `it("load", ...)` that errors when run, so the failure appears in the
--- record stream rather than propagating out of `collect`.
-- @param work_item (table) { payload = <path> }
-- @param env (table) worker env from executor.make_worker_env
function M.register(work_item, env)
  local path = work_item.payload
  local chunk, err = loadfile(path, "t", env)
  if not chunk then
    env.describe(path, function()
      env.it("load", function()
        error("loadfile failed: " .. tostring(err))
      end)
    end)
    return
  end
  chunk()
end

--- Tags for an ljs work item. ljs specs carry no #tag annotations today; the
--- interface slot is here for future use.
-- @param _work_item (table) ignored
-- @return table empty tagset
function M.tags_for(_work_item)
  return {}
end

return M
