local function _ljs_super_call(proto, key, this_val, ...)
  local method = proto[key]
  if type(method) == "table" then
    local raw = rawget(method, "_ljs_raw")
    if raw then
      return raw(this_val, ...)
    end
  end
  return method(this_val, ...)
end
