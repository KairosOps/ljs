--[[
  test262 frontmatter parser.

  test262 test files begin with a YAML-like metadata block delimited by
  /*--- and ---*/.  This module parses that block into a Lua table.

  Example frontmatter:

      /*---
      description: A test description
      esid: sec-something
      features: [Symbol.iterator, generators]
      flags: [onlyStrict, async]
      includes: [compareArray.js]
      negative:
        phase: parse
        type: SyntaxError
      ---*/

  The parser extracts `flags` (as a set), `features`, `includes` (as
  arrays), and `negative` (as { phase = ..., type = ... } or nil).
  Unknown keys are ignored.

  This is a minimal parser — it does not handle multi-line strings,
  escaped characters, or nested YAML structures beyond the flat
  "negative" block.  It is sufficient for the test262 metadata format.
--]]

local M = {}

---Parse a YAML bracket list like `[foo, "bar", 'baz']` into a Lua array.
---Items may be bare words, double-quoted, or single-quoted.
---@param s string  Raw value string (may be nil).
---@return table  Array of strings (empty if input is nil or empty brackets).
local function parse_bracket_list(s)
  if not s then
    return {}
  end
  local inner = s:match("^%[(.*)%]$")
  if not inner then
    return {}
  end
  if inner:match("^%s*$") then
    return {}
  end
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

---Parse the /*--- ... ---*/ frontmatter block from a test262 test file.
---
---Returns a table with the following fields:
---  flag_set   — table of flag→true (e.g. { onlyStrict = true })
---  features   — array of feature strings
---  includes   — array of harness include filenames
---  negative   — { phase = "...", type = "..." } or nil
---
---If the source has no frontmatter block, returns a table with empty
---defaults.
---@param source string  Full test file contents.
---@return table  Parsed metadata.
function M.parse(source)
  -- Extract the body between /*--- and ---*/
  local body = source:match("/%*%-%-%-\n(.-)\n%-%-%-")
  if not body then
    return { flag_set = {}, features = {}, includes = {}, negative = nil }
  end

  local flag_set = {}
  local features = {}
  local includes = {}
  local negative = nil

  -- Simple state machine: IDLE → IN_NEGATIVE (when parsing a "negative:" block).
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
      -- Inside a "negative:" block — parse indented phase/type lines.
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
      -- Skip empty lines and comments.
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
          -- Enter the negative block — phase and type follow on indented lines.
          negative = {}
          state = "IN_NEGATIVE"
          i = i + 1
        elseif stripped:match("^[a-zA-Z_][a-zA-Z0-9_]*:%s*$") then
          -- Unknown key — skip its value (multi-line blocks starting with | or >,
          -- or single-line values).
          if val == "|" or val == ">" then
            -- Multi-line literal/folded block scalar — consume indented lines.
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
