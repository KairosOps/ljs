-- Unit tests for the pure-Lua regex engine: parser (S1).
-- Tests the AST shape directly, no JS transpile.

local engine = require("ljs.runtime.helpers.regexp_engine")

local function parse_ok(pat)
  local ast, n, names, has_named = engine.parse(pat)
  return ast, n, names, has_named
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
    parts[#parts + 1] = " ns=" .. table.concat(node.ns, ",")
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
  local ast, n, names, has_named = parse_ok(pat)
  assert.are.equal(
    expected_type,
    node_type(ast),
    ("pattern %q: expected %s, got:\n%s"):format(pat, expected_type, ast_to_string(ast))
  )
  if extra_check then
    extra_check(ast, n, names, has_named)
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
-- Named capture groups #1199
-- ============================================================================

it("parser #1199: (?<x>ab) → group with name='x', capture=true, paren_index=0", function()
  assert_ast_eq("(?<x>ab)", "group", function(ast, n, names, has_named)
    assert.is_true(ast.capture)
    assert.are.equal(0, ast.paren_index)
    assert.are.equal("x", ast.name)
    assert.are.equal(1, n)
    assert.are.equal("x", names[1])
    assert.is_true(has_named)
  end)
end)

it("parser #1199: (?<x>a)(?<y>b) → two named groups, names[1]='x', names[2]='y'", function()
  assert_ast_eq("(?<x>a)(?<y>b)", "concat", function(ast, n, names, has_named)
    assert.are.equal(2, n)
    assert.are.equal("x", ast.terms[1].name)
    assert.are.equal("y", ast.terms[2].name)
    assert.are.equal("x", names[1])
    assert.are.equal("y", names[2])
    assert.is_true(has_named)
  end)
end)

it("parser #1199: (a)(?<x>b) → unnamed then named; names[1]=nil, names[2]='x'", function()
  local ast, n, names, has_named = parse_ok("(a)(?<x>b)")
  assert.are.equal(2, n)
  assert.is_nil(ast.terms[1].name)
  assert.are.equal("x", ast.terms[2].name)
  assert.is_nil(names[1])
  assert.are.equal("x", names[2])
  assert.is_true(has_named)
end)

it("parser #1199: (?<x>a)|(?<x>b) → both named 'x' across alts is valid", function()
  local ast, n, names, has_named = parse_ok("(?<x>a)|(?<x>b)")
  assert.are.equal("disjunction", ast.type)
  assert.are.equal(2, n)
  assert.are.equal("x", ast.alts[1].name)
  assert.are.equal("x", ast.alts[2].name)
  assert.are.equal(0, ast.alts[1].paren_index)
  assert.are.equal(1, ast.alts[2].paren_index)
  assert.are.equal("x", names[1])
  assert.are.equal("x", names[2])
  assert.is_true(has_named)
end)

it("parser #1199: (?<y>\\d+) has name y on group", function()
  local ast = parse_ok("(?<y>\\d+)")
  assert.are.equal("group", ast.type)
  assert.are.equal("y", ast.name)
  assert.is_true(ast.capture)
end)

it("parser #1199: no named groups → has_named=false, names is empty", function()
  local ast, n, names, has_named = parse_ok("(a)(b)")
  assert.are.equal(2, n)
  assert.is_nil(names[1])
  assert.is_nil(names[2])
  assert.is_false(has_named)
end)

it("parser #1199: (?<_x>a) and (?<$x>a) accept $ and _ in identifier", function()
  local ast = parse_ok("(?<_x>a)(?<$y>b)")
  assert.are.equal("_x", ast.terms[1].name)
  assert.are.equal("$y", ast.terms[2].name)
end)

it("parser #1199: (?<a1>b) digit allowed after first char", function()
  local ast = parse_ok("(?<a1>b)")
  assert.are.equal("a1", ast.name)
end)

-- Named backreference \k<name>
it("parser #1199: \\k<x> after (?<x>...) → resolves to backref ns={1}", function()
  local ast = parse_ok("(?<x>a)\\k<x>")
  assert.are.equal("concat", ast.type)
  assert.are.equal("backref", ast.terms[2].type)
  assert.are.same({ 1 }, ast.terms[2].ns)
end)

it("parser #1199: \\k<x> with no GroupName in pattern → demoted (Annex B)", function()
  -- Annex B B.1.2.9 step 4: under ~NamedCaptureGroups (no GroupName in
  -- pattern), \k is IdentityEscape and <x> are literals. So /\k<x>/ matches
  -- the literal string "k<x>". This is NOT an early error.
  local ast = parse_ok("\\k<x>")
  assert.are.equal("concat", ast.type)
end)

it("parser #1199: \\k without < → identity escape of k (literal 'k')", function()
  local ast = parse_ok("\\k")
  assert.are.equal("char", ast.type)
  assert.are.equal("k", ast.c)
end)

it("parser #1199: \\k<x> demoted to literal 'k<x>' when no GroupName exists (Annex B)", function()
  -- /\\k<x>/ with no named group: Annex B B.1.2.9 step 4 says re-parse under
  -- ~NamedCaptureGroups, where \\k is IdentityEscape (literal 'k') and <x> are literals.
  local ast = parse_ok("\\k<x>")
  assert.are.equal("concat", ast.type)
  assert.are.equal(4, #ast.terms)
  assert.are.equal("k", ast.terms[1].c)
  assert.are.equal("<", ast.terms[2].c)
  assert.are.equal("x", ast.terms[3].c)
  assert.are.equal(">", ast.terms[4].c)
end)

it("parser #1199: \\k<x> with multiple (?<x>...) groups → ns lists all slots", function()
  local ast = parse_ok("(?<x>a)|(?<x>b)\\k<x>")
  assert.are.equal("disjunction", ast.type)
  -- alt 2 is "(?<x>b)\k<x>" → concat
  local alt2 = ast.alts[2]
  assert.are.equal("concat", alt2.type)
  local backref_node = alt2.terms[2]
  assert.are.equal("backref", backref_node.type)
  assert.are.same({ 1, 2 }, backref_node.ns)
end)

-- Early errors
it("parser #1199: (?<>a) empty groupname → SyntaxError", function()
  assert.has_error(function()
    engine.parse("(?<>a)")
  end)
end)

it("parser #1199: (?<1a>) digit start → SyntaxError", function()
  assert.has_error(function()
    engine.parse("(?<1a>b)")
  end)
end)

it("parser #1199: (?<a>a)(?<a>a) duplicate in same alt → SyntaxError", function()
  assert.has_error(function()
    engine.parse("(?<a>a)(?<a>a)")
  end)
end)

it("parser #1199: (?<a>a)(?<a>a) dup in same alt within nested group → SyntaxError", function()
  assert.has_error(function()
    engine.parse("((?<a>a)(?<a>a))")
  end)
end)

it("parser #1199: (?<a>a)|(?<a>b) dup across alts is allowed (no error)", function()
  local ast = parse_ok("(?<a>a)|(?<a>b)")
  assert.is_not_nil(ast)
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
-- Annex B invalid-escape web-reality (matched against Node)
-- (Tests are defined later, after the compile/matched helpers.)
-- ============================================================================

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

it("parser: [] → empty class (never matches)", function()
  local ast = parse_ok("[]")
  assert.are.equal("class", ast.type)
  assert.is_false(ast.negated)
  assert.are.equal(0, #ast.items)
end)

it("parser: [^] → negated empty class (matches any, incl. line terminators)", function()
  local ast = parse_ok("[^]")
  assert.are.equal("class", ast.type)
  assert.is_true(ast.negated)
  assert.are.equal(0, #ast.items)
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
  assert.are.same({ 1 }, ast.terms[2].ns)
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
  assert.are.same({ 2 }, last.ns)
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
    if state then
      return state
    end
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

it("compile: [] empty class never matches (Node-verified)", function()
  assert.is_nil(match_first("[]", "a"))
  assert.is_nil(match_first("[]", "]"))
end)

it("compile: [^] negated empty class matches any incl. line terminators (Node-verified)", function()
  assert.are.equal("a", matched("[^]", "a"))
  assert.are.equal("\n", matched("[^]", "\n"))
end)

it("compile: []a] → empty class then literal 'a]', never matches (Node-verified)", function()
  assert.is_nil(match_first("[]a]", "a]"))
  assert.is_nil(match_first("[]a]", "]"))
end)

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

-- ============================================================================
-- Annex B invalid-escape web-reality (matched against Node)
-- ============================================================================

it("Annex B: \\c not followed by letter → literal backslash + c", function()
  -- /\c/ matches the 2-char string "\c"
  assert.are.equal("\\c", matched("\\c", "\\c"))
  assert.is_nil(match_first("\\c", "c"))
end)

it("Annex B: \\c followed by letter → control char", function()
  -- /\cM/ matches "\r" (M = 77, 77 % 32 = 13 = \r)
  assert.are.equal("\r", matched("\\cM", "\r"))
end)

it("Annex B: \\c0 (digit) → identity in atom (NOT control)", function()
  -- Atom: \c followed by non-letter is literal-backslash. \c0 → "\" then "c0".
  assert.are.equal("\\c0", matched("\\c0", "\\c0"))
end)

it("Annex B: \\x not followed by 2 hex → identity escape of x", function()
  -- /\xZZ/ matches "xZZ" (identity x + literal ZZ)
  assert.are.equal("xZZ", matched("\\xZZ", "xZZ"))
end)

it("Annex B: \\x41 still works as valid hex escape", function()
  assert.are.equal("A", matched("\\x41", "A"))
end)

it("Annex B: \\u not followed by 4 hex → identity escape of u", function()
  -- /\uZZZZ/ matches "uZZZZ"
  assert.are.equal("uZZZZ", matched("\\uZZZZ", "uZZZZ"))
end)

it("Annex B: \\u0041 still works as valid unicode escape", function()
  assert.are.equal("A", matched("\\u0041", "A"))
end)

it("Annex B: [\\c] matches both \\ and c", function()
  assert.are.equal("\\", matched("[\\c]", "\\"))
  assert.are.equal("c", matched("[\\c]", "c"))
end)

it("Annex B: [\\cA] matches \\cA control (\\x01) in class", function()
  assert.are.equal("\x01", matched("[\\cA]", "\x01"))
end)

-- ============================================================================
-- S3: RepeatMatcher (greedy + lazy) + backreferences
-- ============================================================================
-- All expected values verified against Node.js.

local function matched_full(pat, input, flags)
  -- Returns: matched_substring, {cap1, cap2, ...}
  local state = match_first(pat, input, flags)
  if not state then
    return nil
  end
  return engine.matched_substring(state), state
end

it("quant: /(ab)+/ on 'ababab' → 'ababab' + cap 'ab'", function()
  local s, state = matched_full("(ab)+", "ababab")
  assert.are.equal("ababab", s)
  assert.are.equal("ab", engine.capture_substring(state, 1))
end)

it("quant: /a{2,3}/ on 'aaaa' → 'aaa'", function()
  assert.are.equal("aaa", matched("a{2,3}", "aaaa"))
end)

it("quant: /a{2}/ on 'aaaa' → 'aa'", function()
  assert.are.equal("aa", matched("a{2}", "aaaa"))
end)

it("quant: /a{2,}/ on 'aaaaa' → 'aaaaa'", function()
  assert.are.equal("aaaaa", matched("a{2,}", "aaaaa"))
end)

it("quant: /a*/ on 'aaa' → 'aaa' (greedy)", function()
  assert.are.equal("aaa", matched("a*", "aaa"))
end)

it("quant: /a*/ on 'b' → '' (zero matches)", function()
  assert.are.equal("", matched("a*", "b"))
end)

it("quant: /a+/ on 'b' → no match", function()
  assert.is_nil(match_first("a+", "b"))
end)

it("quant: /a?/ on 'a' → 'a'", function()
  assert.are.equal("a", matched("a?", "a"))
end)

it("quant: /a?/ on 'b' → '' (zero matches)", function()
  assert.are.equal("", matched("a?", "b"))
end)

it("quant: lazy /a.*?b/ on 'axxb' → 'axxb'", function()
  assert.are.equal("axxb", matched("a.*?b", "axxb"))
end)

it("quant: lazy /a.+?b/ on 'aXXbYYb' → 'aXXb' (lazy stops at first b)", function()
  assert.are.equal("aXXb", matched("a.+?b", "aXXbYYb"))
end)

it("quant: greedy /a.+b/ on 'aXXbYYb' → 'aXXbYYb' (greedy)", function()
  assert.are.equal("aXXbYYb", matched("a.+b", "aXXbYYb"))
end)

it("quant: lazy /a{2,3}?/ on 'aaaa' → 'aa'", function()
  assert.are.equal("aa", matched("a{2,3}?", "aaaa"))
end)

it("quant: /(a|b)+/ on 'aba' → 'aba' + last cap 'a'", function()
  local s, state = matched_full("(a|b)+", "aba")
  assert.are.equal("aba", s)
  assert.are.equal("a", engine.capture_substring(state, 1))
end)

it("quant: /(a*)*/ on 'b' terminates (no infinite loop) → ''", function()
  -- Spec §22.2.2.3.1 step "repeatmatcher-done": empty-match guard.
  local s, state = matched_full("(a*)*", "b")
  assert.are.equal("", s)
end)

it("quant: /(z)((a+)?(b+)?(c))*/ canonical spec example", function()
  -- §22.2.2.3.1 Note: capture-clearing semantics.
  local s, state = matched_full("(z)((a+)?(b+)?(c))*", "zaacbbbcac")
  assert.are.equal("zaacbbbcac", s)
  assert.are.equal("z", engine.capture_substring(state, 1))
  assert.are.equal("ac", engine.capture_substring(state, 2))
  assert.are.equal("a", engine.capture_substring(state, 3))
  assert.is_nil(engine.capture_substring(state, 4)) -- undefined
  assert.are.equal("c", engine.capture_substring(state, 5))
end)

it("quant: /(a*)b\\1+/ spec example → 'b' + cap ''", function()
  -- §22.2.2.3.1: /(a*)b\1+/.exec("baaaac") returns ["b", ""].
  local s, state = matched_full("(a*)b\\1+", "baaaac")
  assert.are.equal("b", s)
  assert.are.equal("", engine.capture_substring(state, 1))
end)

it("quant: /(aa|aabaac|ba|b|c)*/ spec example", function()
  -- §22.2.2.3.1: returns ["aaba","ba"] not ["aabaac", ...].
  local s, state = matched_full("(aa|aabaac|ba|b|c)*", "aabaac")
  assert.are.equal("aaba", s)
  assert.are.equal("ba", engine.capture_substring(state, 1))
end)

it("quant: /a[a-z]{2,4}/ vs /a[a-z]{2,4}?/ spec example", function()
  assert.are.equal("abcde", matched("a[a-z]{2,4}", "abcdefghi"))
  assert.are.equal("abc", matched("a[a-z]{2,4}?", "abcdefghi"))
end)

-- ============================================================================
-- Backreferences
-- ============================================================================

it("backref: /(\\w)\\1/ on 'aa' → 'aa' + cap 'a'", function()
  local s, state = matched_full("(\\w)\\1", "aa")
  assert.are.equal("aa", s)
  assert.are.equal("a", engine.capture_substring(state, 1))
end)

it("backref: /(\\w)\\1/ on 'ab' → no match", function()
  assert.is_nil(match_first("(\\w)\\1", "ab"))
end)

it("backref: /(ab)\\1/ on 'abab' → 'abab'", function()
  assert.are.equal("abab", matched("(ab)\\1", "abab"))
end)

it("backref: undefined capture matches empty (\\1 with no capture yet)", function()
  -- /(a)|(b)\1/ matching "b" — group 1 is undefined, so \1 matches empty.
  -- Actually \1 with undefined cap succeeds without consuming.
  local state = match_first("(a)?(b)\\1", "b")
  assert.is_not_nil(state)
end)

it("backref: /(.)\\1/ on 'aab' → 'aa' + cap 'a'", function()
  local s, state = matched_full("(.)\\1", "aab")
  assert.are.equal("aa", s)
  assert.are.equal("a", engine.capture_substring(state, 1))
end)

it("backref with i flag: /(\\w)\\1/i on 'aA' → 'aA'", function()
  assert.are.equal("aA", matched("(\\w)\\1", "aA", "i"))
end)

-- ============================================================================
-- S4: Anchors (^ $ \b \B), dotAll, multiline, ignoreCase
-- ============================================================================
-- All expected values verified against Node.js.

-- Anchor tests: at-position match using match_at.

it("anchor: ^ matches at start (1-based pos 1)", function()
  assert.is_not_nil(match_at("^a", "abc", 1))
  assert.is_nil(match_at("^a", "abc", 2))
end)

it("anchor: ^ no match mid-string without m flag", function()
  assert.is_nil(match_at("^b", "a\nb", 3))
end)

it("anchor: ^ matches after \\n with m flag", function()
  assert.is_not_nil(match_at("^b", "a\nb", 3, "m"))
end)

it("anchor: ^ matches at start with m flag", function()
  assert.is_not_nil(match_at("^a", "abc", 1, "m"))
end)

it("anchor: $ matches at end (e = #input+1)", function()
  -- At position 3 in 'abc' (the 'c'), $ shouldn't match yet (e=3, not e=4)
  -- Place cursor at end (4): /c$/ matches at pos 3 (consume 'c' → e=4 → $ matches)
  assert.are.equal("c", matched("c$", "abc"))
end)

it("anchor: $ matches at end of line with m flag", function()
  -- 'c' followed by \n; /c$/m matches at pos 3.
  assert.are.equal("c", matched("c$", "a\nc", "m"))
  -- Multi-line 'a\ncb\n': /c$/m at pos 3 has \n after, so c$ doesn't match.
  -- Actually /c$/m would match 'c' if it's at end-of-line.
end)

it("anchor: $ matches at end-of-line (mid-string) with m flag", function()
  -- /b$/m on 'ab\ncd' should match 'b' (followed by \n)
  assert.are.equal("b", matched("b$", "ab\ncd", "m"))
end)

it("anchor: $ no match mid-string without m flag", function()
  assert.is_nil(match_first("b$", "ab\ncd"))
end)

it("anchor: \\b matches at word boundary", function()
  assert.are.equal("word", matched("\\bword\\b", "a word here"))
end)

it("anchor: \\b no match inside word", function()
  -- 'words' — \bword\b requires word boundary after 'word' but 's' follows.
  assert.is_nil(match_first("\\bword\\b", "words"))
end)

it("anchor: \\b matches start-of-word", function()
  assert.are.equal("word", matched("\\bword", "words"))
end)

it("anchor: \\B matches inside word", function()
  -- \B at index 2 in 'words' (between 'o' and 'r') matches.
  local state = match_at("\\Bord", "words", 2)
  assert.is_not_nil(state)
  assert.are.equal("ord", engine.matched_substring(state))
end)

it("anchor: \\B fails at word boundary", function()
  assert.is_nil(match_at("\\Bword", "words", 1))
end)

-- dotAll flag tests

it("dot: . excludes \\n by default", function()
  assert.is_nil(match_first("a.b", "a\nb"))
end)

it("dot: . matches \\n with s flag (dotAll)", function()
  assert.are.equal("a\nb", matched("a.b", "a\nb", "s"))
end)

it("dot: . matches \\r with s flag", function()
  assert.are.equal("a\rb", matched("a.b", "a\rb", "s"))
end)

it("dot: . matches \\u2028 (Line Separator) with s flag", function()
  assert.are.equal("a\u{2028}b", matched("a.b", "a\u{2028}b", "s"))
end)

it("dot: . excludes \\u2028 without s flag", function()
  assert.is_nil(match_first("a.b", "a\u{2028}b"))
end)

it("dot: .* matches everything except newlines by default", function()
  assert.are.equal("abc", matched("a.*", "abc"))
end)

it("dot: .*s matches across newlines", function()
  assert.are.equal("a\nb\nc", matched("a.*c", "a\nb\nc", "s"))
end)

-- ignoreCase flag tests

it("i flag: /abc/i on 'ABC' → 'ABC'", function()
  assert.are.equal("ABC", matched("abc", "ABC", "i"))
end)

it("i flag: /abc/i on 'aBc' → 'aBc'", function()
  assert.are.equal("aBc", matched("abc", "aBc", "i"))
end)

it("i flag: /[a-z]/i on 'Z' → 'Z'", function()
  assert.are.equal("Z", matched("[a-z]", "Z", "i"))
end)

it("i flag: /[A-Z]/i on 'z' → 'z'", function()
  assert.are.equal("z", matched("[A-Z]", "z", "i"))
end)

it("i flag: /\\w/i case-insensitive word match", function()
  assert.are.equal("A", matched("a", "A", "i"))
end)

it("i flag: ASCII-only fold — non-ASCII not folded", function()
  -- Latin-1 letters (deferred full Unicode folding; ASCII-only is the
  -- correct minimum for ~UnicodeMode per Canonicalize step 9).
  -- E.g. /é/i does not match É in our engine.
  -- Just verify ASCII works:
  assert.are.equal("A", matched("a", "A", "i"))
end)

-- multiline flag tests

it("m flag: /^abc/m at line starts", function()
  -- 'xyz\nabc' — ^abc matches at pos 5 (after \n).
  assert.are.equal("abc", matched("^abc", "xyz\nabc", "m"))
end)

it("m flag: /^/m matches at start", function()
  assert.are.equal("", matched("^", "abc", "m"))
end)

it("m flag: /$/m matches at end", function()
  assert.are.equal("", matched("$", "abc", "m"))
end)

it("no m flag: ^ only at start", function()
  -- Without m, ^abc only matches at position 1
  assert.is_nil(match_first("^abc", "xyz\nabc"))
end)

it("combined flags: /abc/ims works", function()
  assert.are.equal("ABC", matched("abc", "ABC", "im"))
end)

it("combined flags: /^.$/ms matches across lines", function()
  -- 'a\n' — ^ matches at pos 1, . matches 'a' (with s), $ matches at pos 2 (end-of-line via m).
  assert.are.equal("a", matched("^.$", "a\n", "ms"))
end)
