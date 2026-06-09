-- Error and built-in subclasses (TypeError, RangeError, SyntaxError, ReferenceError).
-- Each subclass gets its own prototype inheriting from Error.prototype via __index.
-- The constructor is built with _ljs_ctor(nil) then has .prototype replaced to point
-- at the subclass prototype (not the default _ljs_object_prototype).
local Error
Error = _ljs_ctor(function(_ljs_this, message)
  if _ljs_this == nil then
    _ljs_this = setmetatable({}, { __index = Error.prototype })
  end
  if not _ljs_is_undef(message) then
    _ljs_this.message = _ljs_tostring(message)
  end
  _ljs_this.stack = _ljs_capture_stack("Error", _ljs_this.message or "")
  return _ljs_this
end, "Error", 1)
Error.prototype.name = "Error"
Error.prototype.message = ""
Error.prototype.toString = _ljs_fn(function(_ljs_this)
  local name = _ljs_this.name
  if _ljs_is_undef(name) then
    name = "Error"
  end
  local msg = _ljs_this.message
  if _ljs_is_undef(msg) then
    msg = ""
  end
  if name == "" then
    return _ljs_tostring(msg)
  end
  if msg == "" then
    return _ljs_tostring(name)
  end
  return _ljs_tostring(name) .. ": " .. _ljs_tostring(msg)
end)

-- Factory for Error subclasses: creates a prototype chain off Error.prototype,
-- sets .name, and wires a _ljs_ctor-wrapped constructor with that prototype.
local function _ljs_error_subclass(name)
  local prototype = setmetatable({}, { __index = Error.prototype })
  prototype.name = name
  prototype.message = ""
  local Ctor = _ljs_ctor(function(_ljs_this, message)
    if _ljs_this == nil then
      _ljs_this = setmetatable({}, { __index = prototype })
    end
    if not _ljs_is_undef(message) then
      _ljs_this.message = _ljs_tostring(message)
    end
    _ljs_this.stack = _ljs_capture_stack(name, _ljs_this.message or "")
    return _ljs_this
  end, name, 1)
  Ctor.prototype = prototype
  prototype.constructor = Ctor
  return Ctor
end

TypeError = _ljs_error_subclass("TypeError")
RangeError = _ljs_error_subclass("RangeError")
SyntaxError = _ljs_error_subclass("SyntaxError")
ReferenceError = _ljs_error_subclass("ReferenceError")
EvalError = _ljs_error_subclass("EvalError")
URIError = _ljs_error_subclass("URIError")
