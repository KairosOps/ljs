local function _ljs_type_error(msg)
  local e = setmetatable({ message = msg }, { __index = TypeError.prototype })
  e.stack = _ljs_capture_stack("TypeError", msg)
  error(e, 0)
end

local function _ljs_range_error(msg)
  local e = setmetatable({ message = msg }, { __index = RangeError.prototype })
  e.stack = _ljs_capture_stack("RangeError", msg)
  error(e, 0)
end

local function _ljs_ref_error(msg)
  local e = setmetatable({ message = msg }, { __index = ReferenceError.prototype })
  e.stack = _ljs_capture_stack("ReferenceError", msg)
  error(e, 0)
end
