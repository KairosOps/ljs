local function _ljs_type_error(msg)
  error(setmetatable({ message = msg }, { __index = TypeError.prototype }), 0)
end

local function _ljs_range_error(msg)
  error(setmetatable({ message = msg }, { __index = RangeError.prototype }), 0)
end
