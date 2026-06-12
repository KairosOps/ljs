_ljs_symbol_prototype.toString = _ljs_fn(function(_ljs_this)
  local sym
  if _ljs_is_symbol(_ljs_this) then
    sym = _ljs_this
  elseif type(_ljs_this) == "table" then
    sym = rawget(_ljs_this, "_ljs_symbol_data")
    if not (sym and _ljs_is_symbol(sym)) then
      _ljs_type_error("this is not a Symbol")
    end
  else
    _ljs_type_error("this is not a Symbol")
  end
  local desc = rawget(sym, "_ljs_symbol_desc") or ""
  return "Symbol(" .. desc .. ")"
end)
_ljs_symbol_prototype.valueOf = _ljs_fn(function(_ljs_this)
  if _ljs_is_symbol(_ljs_this) then
    return _ljs_this
  end
  if type(_ljs_this) == "table" then
    local val = rawget(_ljs_this, "_ljs_symbol_data")
    if val ~= nil and _ljs_is_symbol(val) then
      return val
    end
  end
  _ljs_type_error("this is not a Symbol")
end)

setmetatable(_ljs_symbol_prototype, { __index = _ljs_object_prototype })

Symbol = _ljs_fn(function(_ljs_this, description)
  if _ljs_this ~= nil then
    _ljs_type_error("Symbol is not a constructor")
  end
  local next_id = (rawget(Symbol, "_ljs_next_id") or 0) + 1
  rawset(Symbol, "_ljs_next_id", next_id)
  local desc
  if description ~= nil and not _ljs_is_undef(description) then
    desc = _ljs_tostring(description)
  end
  return setmetatable({
    _ljs_symbol_id = next_id,
    _ljs_symbol_desc = desc,
  }, { __index = _ljs_symbol_prototype })
end)
Symbol.prototype = _ljs_symbol_prototype
_ljs_symbol_prototype.constructor = Symbol

rawset(Symbol, "_ljs_registry", {})
Symbol["for"] = _ljs_fn(function(_ljs_this, key)
  local stringKey = _ljs_tostring(key)
  for _, entry in ipairs(rawget(Symbol, "_ljs_registry")) do
    if entry.key == stringKey then
      return entry.symbol
    end
  end
  local sym = Symbol(nil, stringKey)
  sym._ljs_symbol_registered = true
  local reg = rawget(Symbol, "_ljs_registry")
  reg[#reg + 1] = {
    key = stringKey,
    symbol = sym,
  }
  return sym
end)

Symbol.keyFor = _ljs_fn(function(_ljs_this, sym)
  if not _ljs_is_symbol(sym) then
    _ljs_type_error("Symbol.keyFor requires a symbol")
  end
  for _, entry in ipairs(rawget(Symbol, "_ljs_registry")) do
    if entry.symbol == sym then
      return entry.key
    end
  end
  return _ljs_undefined
end)

Symbol.iterator = Symbol(nil, "Symbol.iterator")
Symbol.toStringTag = Symbol(nil, "Symbol.toStringTag")
Symbol.toPrimitive = Symbol(nil, "Symbol.toPrimitive")
Symbol.hasInstance = Symbol(nil, "Symbol.hasInstance")
Symbol.species = Symbol(nil, "Symbol.species")
Symbol.isConcatSpreadable = Symbol(nil, "Symbol.isConcatSpreadable")
Symbol.match = Symbol(nil, "Symbol.match")
Symbol.matchAll = Symbol(nil, "Symbol.matchAll")
Symbol.replace = Symbol(nil, "Symbol.replace")
Symbol.search = Symbol(nil, "Symbol.search")
Symbol.split = Symbol(nil, "Symbol.split")
Symbol.unscopables = Symbol(nil, "Symbol.unscopables")
Symbol.asyncIterator = Symbol(nil, "Symbol.asyncIterator")
