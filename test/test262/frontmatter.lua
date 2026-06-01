local M = {}

function M.parse(source)
  return {
    flag_set = {},
    features = {},
    includes = {},
    negative = nil,
  }
end

return M
