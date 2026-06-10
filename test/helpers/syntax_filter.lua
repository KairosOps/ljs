local M = {}

--- Detect unsupported JS syntax patterns in test source.
--- Returns (true, reason) if the source uses syntax ljs cannot parse,
--- or (false, nil) if it passes the syntax check.
---@param source string  Raw test file source
---@return boolean skip
---@return string? reason
function M.should_skip_by_syntax(source)
  if source:match("function%s*%*") then
    return true, "generator syntax (function*)"
  end
  if source:match("async[%s\n]+function") then
    return true, "async function syntax"
  end
  return false, nil
end

return M
