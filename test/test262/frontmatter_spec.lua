local T = require("test.ljs_test")
local fm = require("test.test262.frontmatter")
local test, assert_eq, assert_table_eq = T.test, T.assert_eq, T.assert_table_eq

local function deep_eq(actual, expected)
  assert.are.same(expected, actual)
end

it("no frontmatter returns all defaults", function()
  local r = fm.parse("var x = 1;")
  deep_eq(r.flag_set, {})
  deep_eq(r.features, {})
  deep_eq(r.includes, {})
  assert.are.equal(nil, r.negative)
end)

it("only ignored keys returns all defaults", function()
  local src =
    "/*---\ninfo: Operator x + y\nes5id: 11.6.1_A2.1_T1\ndescription: Either Type is not Reference\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  deep_eq(r.flag_set, {})
  deep_eq(r.features, {})
  deep_eq(r.includes, {})
  assert.are.equal(nil, r.negative)
end)

it("parses single flag into flag_set", function()
  local src = "/*---\nflags: [onlyStrict]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal(true, r.flag_set["onlyStrict"])
end)

it("parses multiple flags into flag_set", function()
  local src = "/*---\nflags: [module, async]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal(true, r.flag_set["module"])
  assert.are.equal(true, r.flag_set["async"])
  assert.are.equal(nil, r.flag_set["onlyStrict"])
end)

it("parses features array", function()
  local src = "/*---\nfeatures: [Symbol, BigInt]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal(2, #r.features)
  assert.are.equal("Symbol", r.features[1])
  assert.are.equal("BigInt", r.features[2])
end)

it("parses includes array", function()
  local src = "/*---\nincludes: [assert.js, sta.js]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal(2, #r.includes)
  assert.are.equal("assert.js", r.includes[1])
  assert.are.equal("sta.js", r.includes[2])
end)

it("parses negative block", function()
  local src = "/*---\nnegative:\n  phase: parse\n  type: SyntaxError\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal(true, r.negative ~= nil)
  assert.are.equal("parse", r.negative.phase)
  assert.are.equal("SyntaxError", r.negative.type)
end)

it("parses negative block with runtime phase", function()
  local src = "/*---\nnegative:\n  phase: runtime\n  type: ReferenceError\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal("runtime", r.negative.phase)
  assert.are.equal("ReferenceError", r.negative.type)
end)

it("parses combined frontmatter with all fields", function()
  local src =
    "/*---\nesid: sec-iteration-statements\ndescription: Some test\nflags: [module]\nfeatures: [Symbol]\nincludes: [assert.js]\nnegative:\n  phase: resolution\n  type: TypeError\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal(true, r.flag_set["module"])
  assert.are.equal(1, #r.features)
  assert.are.equal("Symbol", r.features[1])
  assert.are.equal(1, #r.includes)
  assert.are.equal("assert.js", r.includes[1])
  assert.are.equal("resolution", r.negative.phase)
  assert.are.equal("TypeError", r.negative.type)
end)

it("skips multiline description with pipe syntax", function()
  local src =
    "/*---\ndescription: |\n  This is a multiline\n  description value\nflags: [noStrict]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal(true, r.flag_set["noStrict"])
end)

it("skips multiline description with fold syntax", function()
  local src =
    "/*---\ndescription: >\n  This is a folded\n  description value\nflags: [raw]\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal(true, r.flag_set["raw"])
end)

it("handles empty bracket arrays", function()
  local src = "/*---\nflags: []\nfeatures: []\nincludes: []\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  deep_eq(r.flag_set, {})
  deep_eq(r.features, {})
  deep_eq(r.includes, {})
end)

it("handles quoted values in bracket lists", function()
  local src = "/*---\nfeatures: [\"Symbol\", 'BigInt']\n---*/\nvar x = 1;"
  local r = fm.parse(src)
  assert.are.equal("Symbol", r.features[1])
  assert.are.equal("BigInt", r.features[2])
end)
