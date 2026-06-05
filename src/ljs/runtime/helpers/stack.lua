local function _ljs_capture_stack(name, msg)
  local header
  if msg and msg ~= "" then
    header = name .. ": " .. msg
  else
    header = name
  end
  local tb = debug.traceback("", 3)
  tb = tb:gsub("^stack traceback:\n", "")
  tb = tb:gsub("\t", "    ")
  tb = tb:gsub("\n    %[C%]: in %?\n?$", "")
  return header .. "\n" .. tb
end
