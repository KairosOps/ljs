local T = require("test.ljs_test")
local fm = require("test.test262.frontmatter")
local test, assert_eq, assert_table_eq = T.test, T.assert_eq, T.assert_table_eq

local function deep_eq(actual, expected)
  assert_table_eq(actual, expected)
end

test("no frontmatter returns all defaults", function()
  local r = fm.parse("var x = 1;")
  deep_eq(r.flag_set, {})
  deep_eq(r.features, {})
  deep_eq(r.includes, {})
  assert_eq(r.negative, nil)
end)

test("only ignored keys returns all defaults", function()
  local src =
    "/*---\ninfo: Operator x + y\nes5id: 11.6.1_A2.1_T1\ndescription: Either Type is not Reference\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  deep_eq(r.flag_set, {})
  deep_eq(r.features, {})
  deep_eq(r.includes, {})
  assert_eq(r.negative, nil)
end)

test("parses single flag into flag_set", function()
  local src = "/*---\nflags: [onlyStrict]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(r.flag_set["onlyStrict"], true)
end)

test("parses multiple flags into flag_set", function()
  local src = "/*---\nflags: [module, async]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(r.flag_set["module"], true)
  assert_eq(r.flag_set["async"], true)
  assert_eq(r.flag_set["onlyStrict"], nil)
end)

test("parses features array", function()
  local src = "/*---\nfeatures: [Symbol, BigInt]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(#r.features, 2)
  assert_eq(r.features[1], "Symbol")
  assert_eq(r.features[2], "BigInt")
end)

test("parses includes array", function()
  local src = "/*---\nincludes: [assert.js, sta.js]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(#r.includes, 2)
  assert_eq(r.includes[1], "assert.js")
  assert_eq(r.includes[2], "sta.js")
end)

test("parses negative block", function()
  local src = "/*---\nnegative:\n  phase: parse\n  type: SyntaxError\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(r.negative ~= nil, true)
  assert_eq(r.negative.phase, "parse")
  assert_eq(r.negative.type, "SyntaxError")
end)

test("parses negative block with runtime phase", function()
  local src = "/*---\nnegative:\n  phase: runtime\n  type: ReferenceError\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(r.negative.phase, "runtime")
  assert_eq(r.negative.type, "ReferenceError")
end)

test("parses combined frontmatter with all fields", function()
  local src =
    "/*---\nesid: sec-iteration-statements\ndescription: Some test\nflags: [module]\nfeatures: [Symbol]\nincludes: [assert.js]\nnegative:\n  phase: resolution\n  type: TypeError\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(r.flag_set["module"], true)
  assert_eq(#r.features, 1)
  assert_eq(r.features[1], "Symbol")
  assert_eq(#r.includes, 1)
  assert_eq(r.includes[1], "assert.js")
  assert_eq(r.negative.phase, "resolution")
  assert_eq(r.negative.type, "TypeError")
end)

test("skips multiline description with pipe syntax", function()
  local src =
    "/*---\ndescription: |\n  This is a multiline\n  description value\nflags: [noStrict]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(r.flag_set["noStrict"], true)
end)

test("skips multiline description with fold syntax", function()
  local src =
    "/*---\ndescription: >\n  This is a folded\n  description value\nflags: [raw]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(r.flag_set["raw"], true)
end)

test("handles empty bracket arrays", function()
  local src = "/*---\nflags: []\nfeatures: []\nincludes: []\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  deep_eq(r.flag_set, {})
  deep_eq(r.features, {})
  deep_eq(r.includes, {})
end)

test("handles quoted values in bracket lists", function()
  local src = "/*---\nfeatures: [\"Symbol\", 'BigInt']\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert_eq(r.features[1], "Symbol")
  assert_eq(r.features[2], "BigInt")
end)
