local T = require("test.ljs_test")
local M = require("test.test262.triage")
local test, assert_eq = T.test, T.assert_eq

it("compute_prefix strips _T<number> suffix", function()
  assert.are.equal("addition_T", M.compute_prefix("addition_T1.js"))
end)

it("compute_prefix strips -<number> suffix", function()
  assert.are.equal("addition-", M.compute_prefix("addition-1.js"))
end)

it("compute_prefix strips bare <number> suffix", function()
  assert.are.equal("addition", M.compute_prefix("addition1.js"))
end)

it("compute_prefix with no numeric suffix", function()
  assert.are.equal("addition", M.compute_prefix("addition.js"))
end)

it("compute_prefix strips .js extension", function()
  assert.are.equal("foo", M.compute_prefix("foo.js"))
end)

it("compute_prefix with multiple numeric patterns applies first match", function()
  assert.are.equal("addition_T", M.compute_prefix("addition_T12.js"))
end)

it("parse_csv_line happy path with detail", function()
  local status, path, detail = M.parse_csv_line(
    "FAIL,test/language/expressions/addition/S11.6.1_A1.js,expected true got false"
  )
  assert.are.equal("FAIL", status)
  assert.are.equal("test/language/expressions/addition/S11.6.1_A1.js", path)
  assert.are.equal("expected true got false", detail)
end)

it("parse_csv_line no detail", function()
  local status, path, detail =
    M.parse_csv_line("SKIP,test/language/expressions/addition/S11.6.1_A2.js")
  assert.are.equal("SKIP", status)
  assert.are.equal("test/language/expressions/addition/S11.6.1_A2.js", path)
  assert.are.equal("", detail)
end)

it("parse_csv_line malformed line returns nil", function()
  local result = M.parse_csv_line("not a csv line")
  assert.are.equal(nil, result)
end)

it("compute_group_key with directory", function()
  assert.are.equal("test/language/foo/bar", M.compute_group_key("test/language/foo/bar1.js"))
end)

it("compute_group_key without directory", function()
  assert.are.equal("bar", M.compute_group_key("bar1.js"))
end)

it("require does not invoke main when arg[1] is non-empty", function()
  local cmd = 'LUA_PATH="src/?.lua;;" lua -e '
    .. "'"
    .. 'arg = { [0] = "some_other_script.lua", [1] = "-v" };'
    .. 'local ok, err = pcall(require, "test.test262.triage");'
    .. "io.write(tostring(ok));"
    .. "io.flush()"
    .. "'"
  local handle = io.popen(cmd .. " 2>&1")
  local result = handle:read("*a")
  handle:close()
  assert.are.equal("true", result, "require triage with arg[1]='-v' should not error: " .. tostring(result))
end)

it("main still runs when executed directly", function()
  local tmp = os.tmpname()
  local f = io.open(tmp, "w")
  f:write("PASS,test/foo.js,detail\n")
  f:close()
  local cmd = 'LUA_PATH="src/?.lua;;" lua test/test262/triage.lua ' .. tmp .. " 2>&1"
  local handle = io.popen(cmd)
  local result = handle:read("*a")
  handle:close()
  os.remove(tmp)
  assert.are.equal(true, result:find("no failures") ~= nil, "triage CLI should report no failures: " .. tostring(result))
end)
