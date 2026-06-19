-- Unit tests for the pure-Lua regex engine: parser (S1).
-- Tests the AST shape directly, no JS transpile.

local engine = require("ljs.runtime.helpers.regexp_engine")

local function parse_ok(pat)
  local ast, n = engine.parse(pat)
  return ast, n
end

local function node_type(ast)
  return type(ast) == "table" and ast.type or nil
end

-- Walk helper: pretty-print AST (for debugging failures)
local function ast_to_string(node, depth)
  depth = depth or 0
  local indent = string.rep("  ", depth)
  if type(node) ~= "table" then
    return indent .. tostring(node)
  end
  local parts = { indent .. node.type }
  if node.type == "char" then
    parts[#parts + 1] = " c=" .. string.format("%q", node.c)
  elseif node.type == "anchor" then
    parts[#parts + 1] = " kind=" .. node.kind
  elseif node.type == "class" then
    parts[#parts + 1] = " negated=" .. tostring(node.negated)
    parts[#parts + 1] = " items=#" .. #node.items
  elseif node.type == "quant" then
    parts[#parts + 1] = (" min=%s max=%s greedy=%s"):format(node.min, node.max, node.greedy)
  elseif node.type == "group" then
    parts[#parts + 1] = (" capture=%s paren_index=%s"):format(node.capture, node.paren_index)
  elseif node.type == "backref" then
    parts[#parts + 1] = " n=" .. node.n
  elseif node.type == "class_escape" then
    parts[#parts + 1] = " kind=" .. node.kind
  end
  local s = table.concat(parts)
  for k, v in pairs(node) do
    if k == "child" then
      s = s .. "\n" .. ast_to_string(v, depth + 1)
    elseif k == "alts" or k == "terms" or k == "items" then
      for _, item in ipairs(v) do
        s = s .. "\n" .. ast_to_string(item, depth + 1)
      end
    end
  end
  return s
end

local function assert_ast_eq(pat, expected_type, extra_check)
  local ast, n = parse_ok(pat)
  assert.are.equal(
    expected_type,
    node_type(ast),
    ("pattern %q: expected %s, got:\n%s"):format(pat, expected_type, ast_to_string(ast))
  )
  if extra_check then
    extra_check(ast, n)
  end
end

-- ============================================================================
-- Basic literals & concatenation
-- ============================================================================

it("parser: single char → Char", function()
  assert_ast_eq("a", "char", function(ast)
    assert.are.equal("a", ast.c)
  end)
end)

it("parser: multi char → Concat", function()
  assert_ast_eq("abc", "concat", function(ast)
    assert.are.equal(3, #ast.terms)
    assert.are.equal("char", ast.terms[1].type)
    assert.are.equal("a", ast.terms[1].c)
  end)
end)

-- ============================================================================
-- Disjunction
-- ============================================================================

it("parser: a|b → Disjunction with 2 alts", function()
  assert_ast_eq("a|b", "disjunction", function(ast)
    assert.are.equal(2, #ast.alts)
    assert.are.equal("char", ast.alts[1].type)
    assert.are.equal("char", ast.alts[2].type)
  end)
end)

it("parser: a|b|c → 3 alts", function()
  assert_ast_eq("a|b|c", "disjunction", function(ast)
    assert.are.equal(3, #ast.alts)
  end)
end)

-- ============================================================================
-- Groups
-- ============================================================================

it("parser: (ab) → capturing group paren_index=0", function()
  assert_ast_eq("(ab)", "group", function(ast, n)
    assert.is_true(ast.capture)
    assert.are.equal(0, ast.paren_index)
    assert.are.equal("concat", ast.child.type)
    assert.are.equal(1, n)
  end)
end)

it("parser: (?:ab) → non-capturing group", function()
  assert_ast_eq("(?:ab)", "group", function(ast, n)
    assert.is_false(ast.capture)
    assert.are.equal("concat", ast.child.type)
    assert.are.equal(0, n)
  end)
end)

it("parser: (a)(b)(?:c) → 2 capturing groups in source order", function()
  assert_ast_eq("(a)(b)(?:c)", "concat", function(ast, n)
    assert.are.equal(3, #ast.terms)
    assert.are.equal(2, n)
    assert.are.equal(0, ast.terms[1].paren_index)
    assert.are.equal(1, ast.terms[2].paren_index)
    assert.is_false(ast.terms[3].capture)
  end)
end)

it("parser: nested groups ((a)(b)) → paren_index increments correctly", function()
  assert_ast_eq("((a)(b))", "group", function(ast, n)
    assert.are.equal(3, n)
    assert.are.equal(0, ast.paren_index)
    -- child should be concat of (a) and (b)
    assert.are.equal("concat", ast.child.type)
    assert.are.equal(2, #ast.child.terms)
    assert.are.equal(1, ast.child.terms[1].paren_index)
    assert.are.equal(2, ast.child.terms[2].paren_index)
  end)
end)

-- ============================================================================
-- Quantifiers
-- ============================================================================

it("parser: a* → greedy * quant", function()
  assert_ast_eq("a*", "quant", function(ast)
    assert.are.equal(0, ast.min)
    assert.are.equal(math.huge, ast.max)
    assert.is_true(ast.greedy)
    assert.are.equal("char", ast.child.type)
  end)
end)

it("parser: a+ → greedy + quant", function()
  assert_ast_eq("a+", "quant", function(ast)
    assert.are.equal(1, ast.min)
    assert.are.equal(math.huge, ast.max)
  end)
end)

it("parser: a? → greedy ? quant", function()
  assert_ast_eq("a?", "quant", function(ast)
    assert.are.equal(0, ast.min)
    assert.are.equal(1, ast.max)
  end)
end)

it("parser: a+? → lazy + quant", function()
  assert_ast_eq("a+?", "quant", function(ast)
    assert.is_false(ast.greedy)
  end)
end)

it("parser: a*? → lazy * quant", function()
  assert_ast_eq("a*?", "quant", function(ast)
    assert.is_false(ast.greedy)
  end)
end)

it("parser: a{2} → exact quant", function()
  assert_ast_eq("a{2}", "quant", function(ast)
    assert.are.equal(2, ast.min)
    assert.are.equal(2, ast.max)
    assert.is_true(ast.greedy)
  end)
end)

it("parser: a{2,} → at-least quant", function()
  assert_ast_eq("a{2,}", "quant", function(ast)
    assert.are.equal(2, ast.min)
    assert.are.equal(math.huge, ast.max)
  end)
end)

it("parser: a{2,3} → range quant", function()
  assert_ast_eq("a{2,3}", "quant", function(ast)
    assert.are.equal(2, ast.min)
    assert.are.equal(3, ast.max)
  end)
end)

it("parser: a{2,3}? → lazy range quant", function()
  assert_ast_eq("a{2,3}?", "quant", function(ast)
    assert.is_false(ast.greedy)
  end)
end)

-- ============================================================================
-- Annex B: InvalidBracedQuantifier / bare { } as literals
-- ============================================================================

it("parser: a{} → literal braces (Annex B)", function()
  local ast = parse_ok("a{}")
  assert.are.equal("concat", ast.type)
  -- terms: 'a', '{', '}'
  assert.are.equal(3, #ast.terms, "expected 3 terms for a{}")
  assert.are.equal("a", ast.terms[1].c)
  assert.are.equal("{", ast.terms[2].c)
  assert.are.equal("}", ast.terms[3].c)
end)

it("parser: a{x} → literal '{x}' (Annex B)", function()
  local ast = parse_ok("a{x}")
  assert.are.equal("concat", ast.type)
  -- 'a', '{', 'x', '}'
  assert.are.equal(4, #ast.terms)
end)

it("parser: a{2,1} → literal (invalid min>max)", function()
  local ast = parse_ok("a{2,1}")
  assert.are.equal("concat", ast.type)
end)

it("parser: bare '{' '}' ']' outside class are literal", function()
  local ast = parse_ok("a}b")
  assert.are.equal("concat", ast.type)
  assert.are.equal(3, #ast.terms)
end)

-- ============================================================================
-- Identity escapes
-- ============================================================================

it("parser: \\: → literal ':' (Annex B identity)", function()
  local ast = parse_ok("\\:")
  assert.are.equal("char", ast.type)
  assert.are.equal(":", ast.c)
end)

it("parser: \\. → literal '.'", function()
  local ast = parse_ok("\\.")
  assert.are.equal("char", ast.type)
  assert.are.equal(".", ast.c)
end)

it("parser: \\\\ → literal backslash", function()
  local ast = parse_ok("\\\\")
  assert.are.equal("char", ast.type)
  assert.are.equal("\\", ast.c)
end)

it("parser: \\n \\t \\r \\f \\v → control escapes", function()
  for _, esc in ipairs({
    { "\\n", "\n" },
    { "\\t", "\t" },
    { "\\r", "\r" },
    { "\\f", "\f" },
    { "\\v", "\v" },
  }) do
    local ast = parse_ok(esc[1])
    assert.are.equal("char", ast.type, esc[1])
    assert.are.equal(esc[2], ast.c, esc[1])
  end
end)

it("parser: \\xHH → byte", function()
  local ast = parse_ok("\\x41")
  assert.are.equal("char", ast.type)
  assert.are.equal("A", ast.c)
end)

it("parser: \\uHHHH → utf8 char", function()
  local ast = parse_ok("\\u0041")
  assert.are.equal("char", ast.type)
  assert.are.equal("A", ast.c)
end)

it("parser: \\cX → control char", function()
  local ast = parse_ok("\\cM")
  assert.are.equal("char", ast.type)
  assert.are.equal(string.char(13), ast.c) -- M (77) % 32 = 13
end)

-- ============================================================================
-- Anchors
-- ============================================================================

it("parser: ^ → anchor", function()
  local ast = parse_ok("^")
  assert.are.equal("anchor", ast.type)
  assert.are.equal("^", ast.kind)
end)

it("parser: $ → anchor", function()
  local ast = parse_ok("$")
  assert.are.equal("anchor", ast.type)
  assert.are.equal("$", ast.kind)
end)

it("parser: \\b → anchor (not backspace)", function()
  local ast = parse_ok("\\b")
  assert.are.equal("anchor", ast.type)
  assert.are.equal("\\b", ast.kind)
end)

it("parser: \\B → anchor", function()
  local ast = parse_ok("\\B")
  assert.are.equal("anchor", ast.type)
  assert.are.equal("\\B", ast.kind)
end)

-- ============================================================================
-- Dot
-- ============================================================================

it("parser: . → dot node", function()
  local ast = parse_ok(".")
  assert.are.equal("dot", ast.type)
end)

-- ============================================================================
-- Character classes
-- ============================================================================

it("parser: [a-z] → class with range", function()
  local ast = parse_ok("[a-z]")
  assert.are.equal("class", ast.type)
  assert.is_false(ast.negated)
  assert.are.equal(1, #ast.items)
  assert.are.equal("range", ast.items[1].kind)
  assert.are.equal("a", ast.items[1].from)
  assert.are.equal("z", ast.items[1].to)
end)

it("parser: [^a-z] → negated class", function()
  local ast = parse_ok("[^a-z]")
  assert.are.equal("class", ast.type)
  assert.is_true(ast.negated)
end)

it("parser: [abc] → class with chars", function()
  local ast = parse_ok("[abc]")
  assert.are.equal("class", ast.type)
  assert.are.equal(3, #ast.items)
  assert.are.equal("char", ast.items[1].kind)
  assert.are.equal("a", ast.items[1].c)
end)

it("parser: [\\d\\w] → class with class escapes", function()
  local ast = parse_ok("[\\d\\w]")
  assert.are.equal("class", ast.type)
  assert.are.equal(2, #ast.items)
  assert.are.equal("class", ast.items[1].kind)
  assert.are.equal("d", ast.items[1].class)
  assert.are.equal("class", ast.items[2].kind)
  assert.are.equal("w", ast.items[2].class)
end)

it("parser: [a-] → dangling dash as literal", function()
  local ast = parse_ok("[a-]")
  assert.are.equal("class", ast.type)
  -- 'a' and '-' as separate chars (since '-' is followed by ']')
  assert.are.equal(2, #ast.items)
end)

it("parser: [-a] → leading dash as literal", function()
  local ast = parse_ok("[-a]")
  assert.are.equal("class", ast.type)
  assert.are.equal(2, #ast.items)
end)

it("parser: []a] → leading ] as literal", function()
  local ast = parse_ok("[]a]")
  assert.are.equal("class", ast.type)
  -- ']' and 'a' as chars (leading ] is literal in Annex B)
  assert.are.equal(2, #ast.items)
end)

it("parser: [\\b] → backspace in class", function()
  local ast = parse_ok("[\\b]")
  assert.are.equal("class", ast.type)
  assert.are.equal(1, #ast.items)
  assert.are.equal("char", ast.items[1].kind)
  assert.are.equal("\8", ast.items[1].c)
end)

-- ============================================================================
-- Class escapes outside classes
-- ============================================================================

it("parser: \\d → class_escape node", function()
  local ast = parse_ok("\\d")
  assert.are.equal("class_escape", ast.type)
  assert.are.equal("d", ast.kind)
end)

it("parser: \\W \\s \\S → class_escape nodes", function()
  for _, k in ipairs({ "W", "s", "S" }) do
    local ast = parse_ok("\\" .. k)
    assert.are.equal("class_escape", ast.type, k)
    assert.are.equal(k, ast.kind)
  end
end)

-- ============================================================================
-- Backreferences
-- ============================================================================

it("parser: (a)\\1 → backref", function()
  local ast = parse_ok("(a)\\1")
  assert.are.equal("concat", ast.type)
  assert.are.equal(2, #ast.terms)
  assert.are.equal("backref", ast.terms[2].type)
  assert.are.equal(1, ast.terms[2].n)
end)

it("parser: \\1 with no groups → octal fallback (no backref)", function()
  local ast = parse_ok("\\1")
  -- Should NOT be a backref. Just a char (codepoint 1).
  assert.are_not.equals("backref", ast.type)
end)

it("parser: (a)(b)\\2 → backref to group 2", function()
  local ast = parse_ok("(a)(b)\\2")
  assert.are.equal("concat", ast.type)
  local last = ast.terms[3]
  assert.are.equal("backref", last.type)
  assert.are.equal(2, last.n)
end)

it("parser: CapturingGroupsCount for various patterns", function()
  local cases = {
    { "abc", 0 },
    { "(a)", 1 },
    { "(a)(b)", 2 },
    { "((a)(b))", 3 },
    { "(?:a)", 0 },
    { "(a(?:b)(c))", 2 },
    { "(a)|(b)", 2 },
  }
  for _, c in ipairs(cases) do
    local _, n = parse_ok(c[1])
    assert.are.equal(c[2], n, ("pattern %q"):format(c[1]))
  end
end)

-- ============================================================================
-- Parse errors (sanity)
-- ============================================================================

it("parser: unbalanced group throws", function()
  assert.has_error(function()
    engine.parse("(abc")
  end)
end)

it("parser: nothing to repeat throws", function()
  assert.has_error(function()
    engine.parse("*abc")
  end)
end)

it("parser: nothing to repeat ? throws", function()
  assert.has_error(function()
    engine.parse("?abc")
  end)
end)

-- ============================================================================
-- Complex shapes
-- ============================================================================

it("parser: (ab)+ → quant of group", function()
  local ast = parse_ok("(ab)+")
  assert.are.equal("quant", ast.type)
  assert.are.equal("group", ast.child.type)
  assert.is_true(ast.child.capture)
  assert.are.equal(1, ast.min)
  assert.are.equal(0, ast.paren_index)
  assert.are.equal(1, ast.paren_count)
end)

it("parser: (?:ab)*? → lazy quant of non-capturing group", function()
  local ast = parse_ok("(?:ab)*?")
  assert.are.equal("quant", ast.type)
  assert.are.equal("group", ast.child.type)
  assert.is_false(ast.child.capture)
  assert.are.equal(0, ast.min)
  assert.are.equal(math.huge, ast.max)
  assert.is_false(ast.greedy)
  assert.are.equal(0, ast.paren_count)
end)

it("parser: a|b inside group preserves disjunction", function()
  local ast = parse_ok("(a|b)")
  assert.are.equal("group", ast.type)
  assert.are.equal("disjunction", ast.child.type)
  assert.are.equal(2, #ast.child.alts)
end)

-- ============================================================================
-- S2: CPS compiler — literals, concat, alternation, char classes
-- ============================================================================

local function match_at(pat, input, start, flags)
  local m = engine.compile(pat, flags)
  assert.is_not_nil(m, ("compile %q failed"):format(pat))
  return engine.run(m, input, start)
end

-- Find the first match by scanning start positions 1..#input+1 (mirrors exec).
local function match_first(pat, input, flags)
  local m = engine.compile(pat, flags)
  assert.is_not_nil(m, ("compile %q failed"):format(pat))
  for start = 1, #input + 1 do
    local state = engine.run(m, input, start)
    if state then return state end
  end
  return nil
end

local function matched(pat, input, flags)
  local state = match_first(pat, input, flags)
  return state and engine.matched_substring(state) or nil
end

local function cap_at(pat, input, n, flags)
  local state = match_first(pat, input, flags)
  return state and engine.capture_substring(state, n) or nil
end

it("compile: /abc/ matches 'abc'", function()
  assert.are.equal("abc", matched("abc", "abc"))
end)

it("compile: /abc/ matches inside 'xabcy'", function()
  assert.are.equal("abc", matched("abc", "xabcy"))
end)

it("compile: /abc/ no match in 'xyz'", function()
  assert.is_nil(match_first("abc", "xyz"))
end)

it("compile: /a|b/ on 'xb' matches 'b'", function()
  assert.are.equal("b", matched("a|b", "xb"))
end)

it("compile: /a|b/ on 'ab' matches 'a' (left alternative first)", function()
  assert.are.equal("a", matched("a|b", "ab"))
end)

it("compile: /(ab)/ captures 'ab'", function()
  assert.are.equal("ab", cap_at("(ab)", "ab", 1))
  assert.are.equal("ab", matched("(ab)", "ab"))
end)

it("compile: /(a)(b)/ captures two groups", function()
  assert.are.equal("a", cap_at("(a)(b)", "ab", 1))
  assert.are.equal("b", cap_at("(a)(b)", "ab", 2))
end)

it("compile: /(?:ab)/ does not capture", function()
  -- Non-capturing group; cap[1] should be nil
  local state = match_first("(?:ab)", "ab")
  assert.is_not_nil(state)
  assert.are.equal("ab", engine.matched_substring(state))
  assert.is_nil(engine.capture_substring(state, 1))
end)

it("compile: /[a-z]/ on 'A0b' matches 'b' (first lowercase)", function()
  -- Scanning should skip 'A' and '0', matching 'b' at index 3.
  assert.are.equal("b", matched("[a-z]", "A0b"))
end)

it("compile: /[a-z]/ matches 'a' at start", function()
  assert.are.equal("a", matched("[a-z]", "a"))
end)

it("compile: /[^0-9]/ matches non-digit", function()
  assert.are.equal("a", matched("[^0-9]", "a"))
  assert.is_nil(match_first("[^0-9]", "5"))
end)

it("compile: /.x/ on '\\nx' fails (default dot excludes LineTerminator)", function()
  assert.is_nil(match_first(".x", "\nx"))
end)

it("compile: /.x/ on 'ax' matches", function()
  assert.are.equal("ax", matched(".x", "ax"))
end)

it("compile: /ab/i on 'AB' matches (ignoreCase, ASCII fold)", function()
  assert.are.equal("AB", matched("ab", "AB", "i"))
end)

it("compile: /[a-z]/i matches uppercase with i flag", function()
  assert.are.equal("A", matched("[a-z]", "A", "i"))
end)

it("compile: empty pattern matches empty string", function()
  assert.are.equal("", matched("", ""))
end)

it("compile: /(?:)/ matches empty", function()
  assert.are.equal("", matched("(?:)", "abc"))
end)

it("compile: compile returns nil + error on bad pattern", function()
  local m, err = engine.compile("(unclosed")
  assert.is_nil(m)
  assert.is_string(err)
end)

it("compile: /\\d/ matches digit", function()
  assert.are.equal("5", matched("\\d", "5"))
end)

it("compile: /\\w/ matches word char", function()
  assert.are.equal("_", matched("\\w", "_"))
end)

it("compile: /\\s/ matches space", function()
  assert.are.equal(" ", matched("\\s", " "))
end)
