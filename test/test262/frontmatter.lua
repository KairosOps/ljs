local M = {}

local function parse_bracket_list(s)
  if not s then return {} end
  local inner = s:match("^%[(.*)%]$")
  if not inner then return {} end
  if inner:match("^%s*$") then return {} end
  local result = {}
  for raw_item in inner:gmatch("([^,]+)") do
    local item = raw_item:match("^%s*(.-)%s*$")
    item = item:match('^"(.*)"$') or item:match("^'(.*)'$") or item
    if item ~= "" then
      result[#result + 1] = item
    end
  end
  return result
end

function M.parse(source)
  local body = source:match("/%*%-%-%-\n(.-)\n%-%-%-")
  if not body then
    return { flag_set = {}, features = {}, includes = {}, negative = nil }
  end

  local flag_set = {}
  local features = {}
  local includes = {}
  local negative = nil

  local state = "IDLE"
  local lines = {}
  for line in body:gmatch("([^\n]+)") do
    lines[#lines + 1] = line
  end

  local i = 1
  while i <= #lines do
    local line = lines[i]
    local stripped = line:match("^%s*(.-)%s*$")

    if state == "IN_NEGATIVE" then
      local indent = #line:match("^(%s*)")
      if indent > 0 and stripped ~= "" then
        local key, val = stripped:match("^(%w+):%s*(.+)$")
        if key == "phase" then
          negative.phase = val
        elseif key == "type" then
          negative.type = val
        end
        i = i + 1
      else
        state = "IDLE"
      end
    elseif state == "IDLE" then
      if stripped == "" or stripped:match("^#") then
        i = i + 1
      else
        local key, val = stripped:match("^(%w+):%s*(.*)$")
        if key == "flags" then
          local items = parse_bracket_list(val)
          for _, f in ipairs(items) do
            flag_set[f] = true
          end
          i = i + 1
        elseif key == "features" then
          features = parse_bracket_list(val)
          i = i + 1
        elseif key == "includes" then
          includes = parse_bracket_list(val)
          i = i + 1
        elseif key == "negative" and val == "" then
          negative = {}
          state = "IN_NEGATIVE"
          i = i + 1
        elseif stripped:match("^[a-zA-Z_][a-zA-Z0-9_]*:%s*$") then
          if val == "|" or val == ">" then
            i = i + 1
            while i <= #lines do
              local next_line = lines[i]
              local next_indent = #next_line:match("^(%s*)")
              if next_indent > 0 and next_line:match("%S") then
                i = i + 1
              else
                break
              end
            end
          else
            i = i + 1
          end
        else
          i = i + 1
        end
      end
    end
  end

  return {
    flag_set = flag_set,
    features = features,
    includes = includes,
    negative = negative,
  }
end

return M
