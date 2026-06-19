-- runner.discovery — cross-cutting test discovery + filtering + shard slice.
--
-- collect(suite_names, opts) -> work_items[]. Pipeline (#1117 Decision 7):
--   1. Suite selection (suite_names; nil/empty = all registered suites).
--   2. Per-suite discover (suite-specific drops only — e.g. test262 feature-skip).
--   3. Tag filter (--tags):      AND across groups, OR within a group.
--   4. Exclude-tag filter (--exclude-tags): De Morgan dual of #3.
--   5. --filter (Lua pattern on work-item id, keeps matching).
--   6. --filter_out (Lua pattern on work-item id, drops matching).
--   7. Shard slice (contiguous, reserved for #1122 worker dispatch).
--
-- --filter operates on the work-item `id` (file path for ljs, test rel for
-- test262) — NOT per-it name. Behavioral narrowing vs busted (which filters
-- per-it); consistent with #1117 Decision 3 (ljs granularity = file) and with
-- discovery's contract (work items, not its).
--
-- Public helper: `passes_filters(tags, id, opts)` is the ONE definition of the
-- per-item filter decision (tags → exclude_tags → filter → filter_out).
-- `apply_filters` calls it centrally on the discovered work-item list (the
-- byte-identical safety net for ANY flag combination). Suites whose tags/ids
-- are cheaply computable from the PATH (test262: tags via engine.path_to_tags,
-- id == rel) may OPT IN by calling passes_filters inside discover() to reject
-- non-matching paths BEFORE the file is opened (#1195) — skipping io.open +
-- frontmatter + syntax work. Such a pre-filter can only OVER-read (the central
-- apply_filters re-applies on the result), never UNDER-read. Filter LOGIC
-- stays here; suites only ASK, never duplicate it.
--
-- Pure stdlib + runner.suite only. NO ljs.* imports (layering rule).

local suite_mod = require("runner.suite")

local M = {}

--- True if `tags` (a set) contains any tag in `group` (an array).
local function matches_any(tags, group)
  for _, t in ipairs(group) do
    if tags[t] then
      return true
    end
  end
  return false
end

--- Include filter: AND across groups — every group must have ≥1 matching tag.
--- Empty groups array (or nil normalized to {}) includes everything.
local function passes_tag_filter(tags, groups)
  for _, g in ipairs(groups) do
    if not matches_any(tags, g) then
      return false
    end
  end
  return true
end

--- Exclude filter (De Morgan dual of include): a work item is excluded iff EVERY
--- group has ≥1 matching tag. If any group has no matching tag, the item is kept.
--- Empty groups array excludes nothing.
local function passes_exclude_filter(tags, groups)
  if #groups == 0 then
    return true
  end
  for _, g in ipairs(groups) do
    if not matches_any(tags, g) then
      return true -- this group doesn't match → not excluded
    end
  end
  return false -- every group matched → excluded
end

--- Public pure helper: does an item with `tags` and `id` survive all
--- cross-cutting filters in `opts` (tags → exclude_tags → filter → filter_out)?
--- Used centrally by apply_filters AND opt-in by suites whose tags/ids are
--- cheaply computable from the path (e.g. test262) so they can skip the file
--- read entirely when the item would be filtered out. Returns true when no
--- filter is set (opts = nil or all filter fields nil/empty). Filter logic
--- lives here, in runner.discovery — suites only ASK, never duplicate it.
function M.passes_filters(tags, id, opts)
  opts = opts or {}
  if not passes_tag_filter(tags, opts.tags or {}) then return false end
  if not passes_exclude_filter(tags, opts.exclude_tags or {}) then return false end
  if opts.filter and not id:find(opts.filter) then return false end
  if opts.filter_out and id:find(opts.filter_out) then return false end
  return true
end

--- Apply cross-cutting filters (tags → exclude_tags → filter → filter_out) to a
--- list of work items. Tags are fetched per-item via the owning suite's
--- tags_for. Delegates the per-item decision to M.passes_filters so the filter
--- precedence is defined in exactly one place.
local function apply_filters(items, opts)
  local out = {}
  for _, wi in ipairs(items) do
    local suite = suite_mod.get(wi.suite)
    local tags = suite and suite.tags_for(wi) or {}
    if M.passes_filters(tags, wi.id, opts) then
      out[#out + 1] = wi
    end
  end
  return out
end

--- Contiguous shard slice: ceil(n/shard_count) per shard, shard_index selects
--- the 1-based slice. nil shard_count (or ≤1) returns items unchanged.
local function slice(items, shard_index, shard_count)
  if not shard_count or shard_count <= 1 then
    return items
  end
  if not shard_index or shard_index < 1 or shard_index > shard_count then
    error(string.format(
      "runner.discovery: invalid shard %s/%s",
      tostring(shard_index), tostring(shard_count)
    ), 2)
  end
  local n = #items
  local per = math.ceil(n / shard_count)
  local start = (shard_index - 1) * per + 1
  local stop = math.min(start + per - 1, n)
  local out = {}
  for i = start, stop do
    out[#out + 1] = items[i]
  end
  return out
end

--- Collect work items from the named suites (nil/empty = all registered suites),
--- applying cross-cutting filters and a shard slice.
-- @param suite_names (table|nil) array of suite names; nil/empty = all
-- @param opts (table|nil) { tags, exclude_tags, filter, filter_out,
--                          shard_index, shard_count, ljs_root, ljs_pattern, ... }
-- @return table array of work items
function M.collect(suite_names, opts)
  opts = opts or {}
  -- 1. Suite selection.
  local selected = {}
  if not suite_names or #suite_names == 0 then
    for _, s in ipairs(suite_mod.all()) do
      selected[#selected + 1] = s
    end
  else
    for _, name in ipairs(suite_names) do
      local s = suite_mod.get(name)
      if not s then
        error("runner.discovery: unknown suite " .. tostring(name), 2)
      end
      selected[#selected + 1] = s
    end
  end
  -- 2. Per-suite discover (suite-specific drops only).
  local items = {}
  for _, s in ipairs(selected) do
    for _, wi in ipairs(s.discover(opts) or {}) do
      items[#items + 1] = wi
    end
  end
  -- 3-6. Cross-cutting filters (precedence: tags → exclude_tags → filter → filter_out).
  local filtered = apply_filters(items, opts)
  -- 7. Shard slice (reserved for #1122 worker dispatch).
  return slice(filtered, opts.shard_index, opts.shard_count)
end

return M
