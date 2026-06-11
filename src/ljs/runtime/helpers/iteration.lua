local _ljs_iter_internal_keys = {
  _ljs_raw = true,
  _ljs_data = true,
  _ljs_number_data = true,
  _ljs_string_data = true,
  _ljs_boolean_data = true,
  _ljs_date_data = true,
  _ljs_param_map = true,
}

local function _ljs_for_in_keys(obj)
  local keys = {}
  if type(obj) == "string" then
    local len = #obj
    for i = 1, len do
      keys[i] = tostring(i - 1)
    end
    return keys
  end
  if type(obj) ~= "table" then
    return keys
  end
  if _ljs_instanceof(obj, Array) then
    local len = obj.length or 0
    for i = 1, len do
      if rawget(obj, i) ~= nil then
        keys[#keys + 1] = tostring(i - 1)
      end
    end
  else
    local data = rawget(obj, "_ljs_string_data")
    if type(data) == "string" then
      local mt = getmetatable(obj)
      if mt and (mt.__index == _ljs_string_box_index or mt.__index == _ljs_string_prototype) then
        local len = #data
        for i = 1, len do
          keys[#keys + 1] = tostring(i - 1)
        end
        local descs = _ljs_prop_descs[obj]
        for k in pairs(obj) do
          if type(k) == "string" and not _ljs_iter_internal_keys[k] then
            local d = descs and descs[k]
            if not (d and d.enumerable == false) then
              keys[#keys + 1] = k
            end
          end
        end
        return keys
      end
    end
    local descs = _ljs_prop_descs[obj]
    local mt = getmetatable(obj)
    local ordered = mt and mt.__ljs_keys
    if ordered then
      for _, k in ipairs(ordered) do
        -- Numeric string keys are stored at 1-based integer Lua keys,
        -- matching array convention.  Convert before rawget so iteration
        -- finds values created by object literals with numeric keys.
        local lk = _ljs_index(k)
        if rawget(obj, lk) ~= nil then
          local d = descs and descs[lk]
          if not (d and d.enumerable == false) then
            keys[#keys + 1] = k
          end
        end
      end
    else
      local num_keys = {}
      local str_keys = {}
      local seen = {}
      for k in pairs(obj) do
        if not seen[k] then
          seen[k] = true
          local d = descs and descs[k]
          if not (d and d.enumerable == false) then
            if type(k) == "number" and k >= 1 then
              num_keys[#num_keys + 1] = k
            elseif type(k) == "string" and not _ljs_iter_internal_keys[k] then
              str_keys[#str_keys + 1] = k
            end
          end
        end
      end
      if descs then
        for k, d in pairs(descs) do
          if not seen[k] then
            seen[k] = true
            if not (d and d.enumerable == false) then
              if type(k) == "number" and k >= 1 then
                num_keys[#num_keys + 1] = k
              elseif type(k) == "string" and not _ljs_iter_internal_keys[k] then
                str_keys[#str_keys + 1] = k
              end
            end
          end
        end
      end
      table.sort(num_keys)
      for i = 1, #num_keys do
        local k = num_keys[i]
        keys[#keys + 1] = tostring(k - 1)
      end
      for i = 1, #str_keys do
        keys[#keys + 1] = str_keys[i]
      end
    end
  end
  return keys
end
