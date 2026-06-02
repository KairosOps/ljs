local T = require("test.ljs_test")
local M = require("test.test262.triage")
local test, assert_eq = T.test, T.assert_eq

test("compute_prefix strips _T<number> suffix", function()
  assert_eq(M.compute_prefix("addition_T1.js"), "addition_T")
end)

test("compute_prefix strips -<number> suffix", function()
  assert_eq(M.compute_prefix("addition-1.js"), "addition-")
end)

test("compute_prefix strips bare <number> suffix", function()
  assert_eq(M.compute_prefix("addition1.js"), "addition")
end)

test("compute_prefix with no numeric suffix", function()
  assert_eq(M.compute_prefix("addition.js"), "addition")
end)

test("compute_prefix strips .js extension", function()
  assert_eq(M.compute_prefix("foo.js"), "foo")
end)

test("compute_prefix with multiple numeric patterns applies first match", function()
  assert_eq(M.compute_prefix("addition_T12.js"), "addition_T")
end)

test("parse_csv_line happy path with detail", function()
  local status, path, detail = M.parse_csv_line("FAIL,test/language/expressions/addition/S11.6.1_A1.js,expected true got false")
  assert_eq(status, "FAIL")
  assert_eq(path, "test/language/expressions/addition/S11.6.1_A1.js")
  assert_eq(detail, "expected true got false")
end)

test("parse_csv_line no detail", function()
  local status, path, detail = M.parse_csv_line("SKIP,test/language/expressions/addition/S11.6.1_A2.js")
  assert_eq(status, "SKIP")
  assert_eq(path, "test/language/expressions/addition/S11.6.1_A2.js")
  assert_eq(detail, "")
end)

test("parse_csv_line malformed line returns nil", function()
  local result = M.parse_csv_line("not a csv line")
  assert_eq(result, nil)
end)

test("compute_group_key with directory", function()
  assert_eq(M.compute_group_key("test/language/foo/bar1.js"), "test/language/foo/bar")
end)

test("compute_group_key without directory", function()
  assert_eq(M.compute_group_key("bar1.js"), "bar")
end)
