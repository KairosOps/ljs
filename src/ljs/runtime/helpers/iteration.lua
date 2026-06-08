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
          if type(k) == "string" and k ~= "_ljs_string_data" then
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
        if rawget(obj, k) ~= nil then
          local d = descs and descs[k]
          if not (d and d.enumerable == false) then
            keys[#keys + 1] = k
          end
        end
      end
    else
      for k in pairs(obj) do
        if type(k) == "string" then
          local d = descs and descs[k]
          if not (d and d.enumerable == false) then
            keys[#keys + 1] = k
          end
        end
      end
    end
  end
  return keys
end
