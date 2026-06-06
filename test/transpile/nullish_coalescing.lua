local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, emit_ok, run_js = H.transpile_ok, H.emit_ok, H.run_js

it("null ?? 1 returns 1", function()
  local out = run_js("console.log(null ?? 1);")
  assert_eq(out:gsub("%s+", ""), "1")
end)

it("undefined ?? 1 returns 1", function()
  local out = run_js("console.log(undefined ?? 1);")
  assert_eq(out:gsub("%s+", ""), "1")
end)

it("0 ?? 1 returns 0", function()
  local out = run_js("console.log(0 ?? 1);")
  assert_eq(out:gsub("%s+", ""), "0")
end)

it('"" ?? 1 returns ""', function()
  local out = run_js('console.log("" ?? 1);')
  assert_eq(out:gsub("%s+", ""), "")
end)

it("false ?? 1 returns false", function()
  local out = run_js("console.log(false ?? 1);")
  assert_eq(out:gsub("%s+", ""), "false")
end)

it("null ?? undefined returns undefined", function()
  local out = run_js("console.log(null ?? undefined);")
  assert_eq(out:gsub("%s+", ""), "undefined")
end)

it("1 ?? 2 ?? 3 returns 1 (left-to-right)", function()
  local out = run_js("console.log(1 ?? 2 ?? 3);")
  assert_eq(out:gsub("%s+", ""), "1")
end)

it("null ?? null ?? 3 returns 3", function()
  local out = run_js("console.log(null ?? null ?? 3);")
  assert_eq(out:gsub("%s+", ""), "3")
end)

it('(null || false) ?? "fallback" returns false', function()
  local out = run_js('console.log((null || false) ?? "fallback");')
  assert_eq(out:gsub("%s+", ""), "false")
end)

it("?? emits _ljs_is_nilish IIFE", function()
  local code = emit_ok("x ?? y;")
  assert(code:find("_ljs_is_nilish", 1, true), "expected _ljs_is_nilish in output")
end)
