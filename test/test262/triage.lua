local M = {}

local function split_path(path)
  local dir, filename = path:match("^(.*)/([^/]+)$")
  if not dir then
    return "", path
  end
  return dir, filename
end

local function read_all(input)
  local chunks = {}
  while true do
    local block = input:read(8192)
    if not block then
      break
    end
    chunks[#chunks + 1] = block
  end
  return table.concat(chunks)
end

function M.parse_csv_line(line)
  local status, rest = line:match("^([A-Z_]+),(.*)$")
  if not status then
    return nil
  end
  local comma = rest:find(",", 1, true)
  if comma then
    return status, rest:sub(1, comma - 1), rest:sub(comma + 1)
  else
    return status, rest, ""
  end
end

local function strip_js(ext)
  return ext:gsub("%.js$", "")
end

function M.compute_prefix(filename)
  local base = strip_js(filename)
  base = base:gsub("_T%d+$", "_T")
  base = base:gsub("-%d+$", "-")
  base = base:gsub("%d+$", "")
  return base
end

function M.compute_group_key(path)
  local dir, filename = split_path(path)
  local prefix = M.compute_prefix(filename)
  if dir == "" then
    return prefix
  end
  return dir .. "/" .. prefix
end

local function group_label(path)
  local _, filename = split_path(path)
  return M.compute_prefix(filename)
end

local function run(input)
  local data = read_all(input)
  if data == "" then
    print("no results")
    return
  end

  local groups = {}
  local group_order = {}
  local total_failures = 0

  for line in data:gmatch("[^\r\n]+") do
    local status, path, detail = M.parse_csv_line(line)
    if status and status ~= "PASS" and status ~= "SKIP" then
      total_failures = total_failures + 1

      local key = M.compute_group_key(path)
      local g = groups[key]
      if not g then
        g = {
          prefix = group_label(path),
          count_by_status = { FAIL = 0, PARSE_ERROR = 0, ERROR = 0 },
          total = 0,
          examples = {},
        }
        groups[key] = g
        group_order[#group_order + 1] = key
      end

      g.total = g.total + 1
      if g.count_by_status[status] then
        g.count_by_status[status] = g.count_by_status[status] + 1
      end
      if #g.examples < 2 then
        g.examples[#g.examples + 1] = { status = status, path = path, detail = detail }
      end
    end
  end

  if total_failures == 0 then
    print("no failures")
    return
  end

  table.sort(group_order, function(a, b)
    return groups[a].total > groups[b].total
  end)

  local num_groups = #group_order

  print(
    string.format(
      "test262 failure triage (%d groups, %d total failures)\n",
      num_groups,
      total_failures
    )
  )

  for _, key in ipairs(group_order) do
    local g = groups[key]
    print(
      string.format(
        "  %3d fail  %d parse  %d err   %s",
        g.count_by_status.FAIL,
        g.count_by_status.PARSE_ERROR,
        g.count_by_status.ERROR,
        g.prefix
      )
    )
    for _, ex in ipairs(g.examples) do
      print(string.format("    %s  %s", ex.status, ex.path))
      if ex.detail and ex.detail ~= "" then
        print(string.format("          %s", ex.detail))
      end
    end
    print("")
  end
end

local function main()
  local arg1 = arg and arg[1]
  if arg1 then
    local f, err = io.open(arg1, "r")
    if not f then
      io.stderr:write("error: " .. err .. "\n")
      os.exit(1)
    end
    run(f)
    f:close()
  else
    run(io.stdin)
  end
end

if arg and arg[0] and arg[0]:match("triage") and arg[1] ~= nil and arg[1] ~= "" then
  main()
end

return M
