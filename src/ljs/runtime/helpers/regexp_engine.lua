-- Pure-Lua regex engine: parser + CPS compiler + backtracking matcher.
-- Implements the ECMA-262 §22.2.2 ~UnicodeMode subset (Annex B §B.1.2 grammar).
--
-- Matcher contract (1-based, per #1198 handoff §5):
--   matcher_fn(input_chars, start_index) -> MatchState | nil
--     input_chars : 1-based Lua array of single-character strings
--     start_index : 1-based cursor in [1, #input_chars+1]
--     MatchState  : { input=, e=<1-based end>, cap={ [i]={s=,e=}|nil } }
-- 0-based conversion happens at the JS boundary (#1202).
--
-- Scope (phase 1): disjunction `|`; concatenation; capturing + non-capturing
-- groups; greedy/lazy quantifiers `* + ? {n} {n,} {n,m}`; anchors `^ $ \b \B`
-- (m-aware); `.` (s-aware); character classes `[...]` with ranges/negation/
-- class escapes; predefined class escapes; backreferences `\1`..`\9`; flags
-- `i` (ASCII case-fold), `m`, `s`.
-- Deferred (separate issues): named groups (#1199), lookahead/lookbehind,
-- Unicode `u`/`v` mode, property escapes.

local M = {}

-- ============================================================================
-- Helpers
-- ============================================================================

local function cp_to_utf8(cp)
  if cp < 0x80 then
    return string.char(cp)
  elseif cp < 0x800 then
    return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + (cp % 0x40))
  elseif cp < 0x10000 then
    return string.char(
      0xE0 + math.floor(cp / 0x1000),
      0x80 + (math.floor(cp / 0x40) % 0x40),
      0x80 + (cp % 0x40)
    )
  else
    return string.char(
      0xF0 + math.floor(cp / 0x40000),
      0x80 + (math.floor(cp / 0x1000) % 0x40),
      0x80 + (math.floor(cp / 0x40) % 0x40),
      0x80 + (cp % 0x40)
    )
  end
end

-- Convert a Lua string into a 1-based array of single-character strings.
-- UTF-8 aware: each element is one codepoint (one UTF-8 byte sequence).
function M.to_chars(s)
  local chars = {}
  local i = 1
  local n = #s
  while i <= n do
    local b = s:byte(i)
    local len = b < 128 and 1 or b < 224 and 2 or b < 240 and 3 or 4
    chars[#chars + 1] = s:sub(i, i + len - 1)
    i = i + len
  end
  return chars
end

local function is_hex_digit(c)
  return c and ((c >= "0" and c <= "9") or (c >= "a" and c <= "f") or (c >= "A" and c <= "F"))
end

local function is_ascii_letter(c)
  if not c or c == "" then
    return false
  end
  local b = string.byte(c)
  return (b >= 65 and b <= 90) or (b >= 97 and b <= 122)
end

-- §22.2.1.11 RegExpIdentifierStart (ASCII-only subset; full Unicode deferred).
-- Allowed start chars: `[$A-Za-z_]` (ljs default per #1199 handoff §6).
local function is_regexp_ident_start(c)
  if not c or c == "" then
    return false
  end
  local b = string.byte(c)
  return (b >= 65 and b <= 90) or (b >= 97 and b <= 122) or b == 95 or b == 36
end

-- §22.2.1.11 RegExpIdentifierPart (ASCII-only subset).
-- Allowed part chars: `[$A-Za-z0-9_]`.
local function is_regexp_ident_part(c)
  if not c or c == "" then
    return false
  end
  local b = string.byte(c)
  return (b >= 65 and b <= 90)
    or (b >= 97 and b <= 122)
    or (b >= 48 and b <= 57)
    or b == 95
    or b == 36
end

-- ============================================================================
-- Parser (recursive descent, ~UnicodeMode / Annex B §B.1.2)
-- ============================================================================
--
-- AST node types:
--   { type="disjunction", alts={Concat,...} }
--   { type="concat",      terms={Term,...} }
--   { type="empty" }
--   { type="group",       child=Disjunction, capture=bool, paren_index=int (0-based),
--                         name=string|nil (set for named captures only) }
--   { type="quant",       child=Atom, min=int, max=int|huge, greedy=bool,
--                         paren_index=int (groups before), paren_count=int (groups within) }
--   { type="char",        c=string }
--   { type="dot" }
--   { type="anchor",      kind="^"|"$"|"\\b"|"\\B" }
--   { type="class",       negated=bool, items={ {kind="char",c=}|{kind="range",from=,to=,from_canon=,to_canon=}|{kind="class",class=}, ... } }
--   { type="class_escape",kind="d"|"D"|"s"|"S"|"w"|"W" }
--   { type="backref",     ns={int,...} }   -- 1-based capture slots (list; first defined wins)
--   { type="backref_pending", digits=string }  -- resolved in post-pass
--   { type="named_backref_pending", name=string }  -- resolved in post-pass

local Parser = {}
Parser.__index = Parser

function Parser.new(pattern)
  return setmetatable({
    s = pattern,
    pos = 1,
    n = #pattern,
    paren_count = 0, -- capturing groups opened so far (source order, 0-based)
  }, Parser)
end

function Parser:err(msg)
  error(
    ("regexp: %s at pos %d (near %q)"):format(
      msg,
      self.pos,
      self.s:sub(math.max(1, self.pos - 5), self.pos + 5)
    ),
    0
  )
end

function Parser:peek(off)
  off = off or 0
  return self.s:sub(self.pos + off, self.pos + off)
end

function Parser:eof()
  return self.pos > self.n
end

function Parser:advance()
  local c = self.s:sub(self.pos, self.pos)
  self.pos = self.pos + 1
  return c
end

function Parser:expect(c)
  if self:peek() ~= c then
    self:err("expected '" .. c .. "'")
  end
  return self:advance()
end

function Parser:is_decimal_digit_at(off)
  local c = self:peek(off)
  return c >= "0" and c <= "9"
end

-- Parse the full pattern. Returns (ast, total_capturing_groups). Throws on error.
function Parser:parse()
  local ast = self:parse_disjunction()
  if not self:eof() then
    self:err("unexpected '" .. self:peek() .. "'")
  end
  -- Build paren_index+1 → name map (and the name→indices list for backrefs).
  local names = {}
  local name_to_indices = {}
  self:collect_names(ast, names, name_to_indices)
  local has_named = next(names) ~= nil
  -- Early error: duplicate GroupName in the same alternative (#1199).
  self:check_duplicate_named_groups(ast)
  -- Resolve backrefs now that name→indices map is known. In ~UnicodeMode
  -- (Annex B B.1.2.9 step 4), \k<name> only resolves to a named backref when
  -- the pattern contains at least one GroupName; otherwise \k is the identity
  -- escape of literal 'k' (handled in resolve_backrefs via demotion).
  ast = self:resolve_backrefs(ast, name_to_indices, has_named)
  return ast, self.paren_count, names, has_named
end

-- Walk the AST collecting every named capturing group into:
--   names[paren_index+1] = name  (1-based capture slot → name)
--   name_to_indices[name] = {idx1, idx2, ...}  (list of all capture slots
--     with that name, in source order; used by \k<name> multi-backref)
function Parser:collect_names(node, names, name_to_indices)
  if type(node) ~= "table" then
    return
  end
  local t = node.type
  if t == "group" then
    if node.name then
      local slot = node.paren_index + 1
      names[slot] = node.name
      local list = name_to_indices[node.name]
      if list == nil then
        list = {}
        name_to_indices[node.name] = list
      end
      list[#list + 1] = slot
    end
    self:collect_names(node.child, names, name_to_indices)
  elseif t == "concat" then
    for _, term in ipairs(node.terms) do
      self:collect_names(term, names, name_to_indices)
    end
  elseif t == "disjunction" then
    for _, alt in ipairs(node.alts) do
      self:collect_names(alt, names, name_to_indices)
    end
  elseif t == "quant" then
    self:collect_names(node.child, names, name_to_indices)
  end
end

-- Collect named-group names within a single alternative, treating nested
-- disjunctions as opaque (those are checked separately via check_dup).
-- Errors on a duplicate name within the visited subtree.
function Parser:collect_alt_names(node, names)
  if type(node) ~= "table" then
    return
  end
  local t = node.type
  if t == "disjunction" then
    return
  end
  if t == "group" then
    if node.name then
      if names[node.name] then
        error("regexp: duplicate named group '" .. node.name .. "' in same alternative", 0)
      end
      names[node.name] = true
    end
    self:collect_alt_names(node.child, names)
  elseif t == "concat" then
    for _, term in ipairs(node.terms) do
      self:collect_alt_names(term, names)
    end
  elseif t == "quant" then
    self:collect_alt_names(node.child, names)
  end
end

-- Walk the AST; for every disjunction encountered (incl. nested), check each
-- alternative for same-alt duplicate named groups. The top-level single
-- alternative (when the AST is not a Disjunction) is also checked.
function Parser:check_duplicate_named_groups(ast)
  if type(ast) ~= "table" then
    return
  end
  if ast.type ~= "disjunction" then
    -- Treat the top level as a single alternative.
    self:collect_alt_names(ast, {})
  end
  self:walk_check_dup(ast)
end

function Parser:walk_check_dup(node)
  if type(node) ~= "table" then
    return
  end
  local t = node.type
  if t == "disjunction" then
    for _, alt in ipairs(node.alts) do
      self:collect_alt_names(alt, {})
      self:walk_check_dup(alt)
    end
  elseif t == "concat" then
    for _, term in ipairs(node.terms) do
      self:walk_check_dup(term)
    end
  elseif t == "group" then
    self:walk_check_dup(node.child)
  elseif t == "quant" then
    self:walk_check_dup(node.child)
  end
end

function Parser:parse_disjunction()
  local alts = { self:parse_alternative() }
  while not self:eof() and self:peek() == "|" do
    self:advance()
    alts[#alts + 1] = self:parse_alternative()
  end
  if #alts == 1 then
    return alts[1]
  end
  return { type = "disjunction", alts = alts }
end

function Parser:parse_alternative()
  local terms = {}
  while not self:eof() do
    local c = self:peek()
    if c == "|" or c == ")" then
      break
    end
    terms[#terms + 1] = self:parse_term()
  end
  if #terms == 0 then
    return { type = "empty" }
  end
  if #terms == 1 then
    return terms[1]
  end
  return { type = "concat", terms = terms }
end

function Parser:parse_term()
  local c = self:peek()

  -- Assertion: ^ $
  if c == "^" or c == "$" then
    self:advance()
    return { type = "anchor", kind = c }
  end

  -- Assertion: \b \B
  if c == "\\" then
    local nxt = self:peek(1)
    if nxt == "b" or nxt == "B" then
      self.pos = self.pos + 2
      return { type = "anchor", kind = "\\" .. nxt }
    end
  end

  -- ExtendedAtom Quantifier? | ExtendedAtom
  local paren_index_before = self.paren_count
  local atom = self:parse_extended_atom()
  local paren_count_after = self.paren_count
  local q = self:try_quantifier()
  if q then
    return {
      type = "quant",
      child = atom,
      min = q.min,
      max = q.max,
      greedy = q.greedy,
      paren_index = paren_index_before,
      paren_count = paren_count_after - paren_index_before,
    }
  end
  return atom
end

-- Try to consume a quantifier prefix. Returns {min=, max=, greedy=} and advances
-- pos, or returns nil and leaves pos unchanged.
function Parser:try_quantifier()
  local c = self:peek()
  local prefix
  if c == "*" then
    self:advance()
    prefix = { min = 0, max = math.huge }
  elseif c == "+" then
    self:advance()
    prefix = { min = 1, max = math.huge }
  elseif c == "?" then
    self:advance()
    prefix = { min = 0, max = 1 }
  elseif c == "{" then
    prefix = self:try_braced_quantifier()
    if not prefix then
      return nil
    end
  else
    return nil
  end
  -- Trailing '?' → lazy
  if self:peek() == "?" then
    self:advance()
    prefix.greedy = false
  else
    prefix.greedy = true
  end
  return prefix
end

-- Try to match {n}, {n,}, {n,m} starting at self.pos (which must be '{').
-- Returns {min=, max=} and advances pos on success; returns nil and leaves pos
-- unchanged on failure (so the '{' is treated as a literal pattern character).
function Parser:try_braced_quantifier()
  local s, n = self.s, self.n
  local pos = self.pos + 1
  -- First digit run
  local first_start = pos
  while pos <= n and s:byte(pos) >= 48 and s:byte(pos) <= 57 do
    pos = pos + 1
  end
  if pos == first_start then
    return nil
  end
  local min_val = tonumber(s:sub(first_start, pos - 1))
  local max_val
  if pos <= n and s:sub(pos, pos) == "}" then
    -- {n}
    max_val = min_val
    self.pos = pos + 1
    return { min = min_val, max = max_val }
  elseif pos <= n and s:sub(pos, pos) == "," then
    pos = pos + 1
    local second_start = pos
    while pos <= n and s:byte(pos) >= 48 and s:byte(pos) <= 57 do
      pos = pos + 1
    end
    if pos <= n and s:sub(pos, pos) == "}" then
      if pos == second_start then
        -- {n,}
        max_val = math.huge
      else
        -- {n,m}
        max_val = tonumber(s:sub(second_start, pos - 1))
        if max_val < min_val then
          return nil
        end
      end
      self.pos = pos + 1
      return { min = min_val, max = max_val }
    end
  end
  return nil
end

function Parser:parse_extended_atom()
  local c = self:peek()

  if c == "" then
    self:err("unexpected end of pattern")
  end

  if c == "." then
    self:advance()
    return { type = "dot" }
  end

  if c == "\\" then
    -- Annex B ExtendedAtom :: `\` [lookahead == `c`] production: when `\c`
    -- is NOT followed by an AsciiLetter, the `\` is a literal backslash
    -- ExtendedAtom and `c` becomes the next atom. This makes /\c/ valid.
    local nxt = self:peek(1)
    local nxt2 = self:peek(2)
    if nxt == "c" and not is_ascii_letter(nxt2) then
      self:advance() -- consume only the `\`
      return { type = "char", c = "\\" }
    end
    return self:parse_atom_escape()
  end

  if c == "[" then
    return self:parse_char_class()
  end

  if c == "(" then
    return self:parse_group()
  end

  if c == "*" or c == "+" or c == "?" then
    self:err("nothing to repeat")
  end

  if c == "{" then
    -- InvalidBracedQuantifier (as literal) OR ExtendedPatternCharacter '{'.
    -- Either way, treat the whole {...} (if it has the invalid-brace shape) or
    -- just the single '{' as literal characters. We just consume '{' here and
    -- let subsequent terms consume the rest.
    self:advance()
    return { type = "char", c = "{" }
  end

  -- ExtendedPatternCharacter: any char except ^ $ \ . * + ? ( ) [ |
  -- (We've already handled the special chars above. '}' and ']' are literals.)
  self:advance()
  return { type = "char", c = c }
end

function Parser:parse_group()
  self:advance() -- consume '('
  if self:peek() == "?" then
    local nxt = self:peek(1)
    if nxt == ":" then
      self.pos = self.pos + 2
      local child = self:parse_disjunction()
      self:expect(")")
      return { type = "group", child = child, capture = false, paren_index = -1, name = nil }
    elseif nxt == "=" or nxt == "!" then
      self:err("lookahead not supported in this phase")
    elseif nxt == "<" then
      -- Disambiguate by the char after '<': `(?<=`/`(?<!` is lookbehind (deferred),
      -- `(?<` RegExpIdentifierStart is a named capture, `(?<>` is an early error.
      local after_lt = self:peek(2)
      if after_lt == "=" or after_lt == "!" then
        self:err("lookbehind not supported in this phase")
      end
      if after_lt == "" or after_lt == ">" or not is_regexp_ident_start(after_lt) then
        -- (?<> empty groupname OR (?<9... digit start → SyntaxError.
        self:err("invalid group name")
      end
      -- Parse GroupName: `<` RegExpIdentifierName `>`.
      self.pos = self.pos + 2 -- consume `?<`
      local name_start = self.pos
      while not self:eof() do
        local c = self:peek()
        if c == ">" then
          break
        end
        if not is_regexp_ident_part(c) then
          self:err("invalid character in group name")
        end
        self:advance()
      end
      if self:peek() ~= ">" then
        self:err("unterminated group name")
      end
      local name = self.s:sub(name_start, self.pos - 1)
      self:advance() -- consume '>'
      local my_paren_index = self.paren_count
      self.paren_count = self.paren_count + 1
      local child = self:parse_disjunction()
      self:expect(")")
      return {
        type = "group",
        child = child,
        capture = true,
        paren_index = my_paren_index,
        name = name,
      }
    else
      self:err("invalid group syntax")
    end
  end
  -- Capturing group: assign paren_index in source order (0-based)
  local my_paren_index = self.paren_count
  self.paren_count = self.paren_count + 1
  local child = self:parse_disjunction()
  self:expect(")")
  return { type = "group", child = child, capture = true, paren_index = my_paren_index, name = nil }
end

-- Parse `\` AtomEscape (in atom position, not in class).
function Parser:parse_atom_escape()
  self:advance() -- consume '\'
  if self:eof() then
    self:err("trailing backslash")
  end
  local c = self:peek()

  -- Named backreference `\k<GroupName>` (AtomEscape :: `k` GroupName).
  -- Recognized only when `<` follows AND a well-formed `<RegExpIdentifierName>`
  -- (closed by `>`) is present. Otherwise `\k` falls through to IdentityEscape
  -- (literal 'k') in ~UnicodeMode. The final demote-when-no-named-groups
  -- decision happens in resolve_backrefs (Annex B B.1.2.9 step 4: if the
  -- pattern contains no GroupName, all \k<name> nodes are demoted further to
  -- literal 'k<name>').
  if c == "k" and self:peek(1) == "<" then
    -- Validate GroupName shape without committing: `<` IdentStart IdentPart* `>`.
    local scan = self.pos + 2 -- index of char after `k<`
    local ch = self.s:sub(scan, scan)
    if ch ~= "" and ch ~= ">" and is_regexp_ident_start(ch) then
      scan = scan + 1
      while true do
        local p = self.s:sub(scan, scan)
        if p == ">" then
          -- Well-formed `\k<GroupName>`: commit and parse it.
          self.pos = self.pos + 2 -- consume `k<`
          local name_start = self.pos
          while not self:eof() do
            local c2 = self:peek()
            if c2 == ">" then
              break
            end
            self:advance()
          end
          local name = self.s:sub(name_start, self.pos - 1)
          self:advance() -- consume '>'
          return { type = "named_backref_pending", name = name }
        elseif p ~= "" and is_regexp_ident_part(p) then
          scan = scan + 1
        else
          break -- malformed (no closing `>` or invalid char) → fall through
        end
      end
    end
    -- Demote: `\k` is IdentityEscape of literal 'k'. The `<...` becomes literals.
    self:advance() -- consume 'k' only
    return { type = "char", c = "k" }
  end

  -- DecimalEscape: \N where N starts with NonZeroDigit 1-9.
  -- Greedily parse digits; resolved to backref-vs-octal in post-pass.
  -- At entry, self.pos is at the first digit (the '\' was already consumed).
  if c >= "1" and c <= "9" then
    local digits_start = self.pos
    while not self:eof() and self:is_decimal_digit_at(0) do
      self:advance()
    end
    local digits = self.s:sub(digits_start, self.pos - 1)
    return { type = "backref_pending", digits = digits }
  end

  -- CharacterClassEscape: \d \D \s \S \w \W
  if c == "d" or c == "D" or c == "s" or c == "S" or c == "w" or c == "W" then
    self:advance()
    return { type = "class_escape", kind = c }
  end

  -- CharacterEscape
  return { type = "char", c = self:parse_char_escape_char() }
end

-- Parse a CharacterEscape (after the '\'), returning the literal char value.
-- Handles: \f \n \r \t \v, \cX, \0, \xHH, \uHHHH, and IdentityEscape (\X).
function Parser:parse_char_escape_char()
  if self:eof() then
    self:err("trailing backslash")
  end
  local c = self:peek()
  if c == "f" then
    self:advance()
    return "\f"
  end
  if c == "n" then
    self:advance()
    return "\n"
  end
  if c == "r" then
    self:advance()
    return "\r"
  end
  if c == "t" then
    self:advance()
    return "\t"
  end
  if c == "v" then
    self:advance()
    return "\v"
  end
  if c == "c" then
    self:advance()
    if self:eof() then
      self:err("trailing \\c")
    end
    local ctrl = self:peek()
    local b = string.byte(ctrl)
    if (b >= 65 and b <= 90) or (b >= 97 and b <= 122) then
      self:advance()
      return string.char(b % 32)
    end
    -- ~UnicodeMode ClassAtomNoDash `\c` not-after-letter → literal backslash.
    -- In atom position the base grammar requires \c AsciiLetter; web reality is
    -- to treat as identity escape of 'c'. Fall through to identity handling by
    -- restoring: return 'c' (already consumed).
    return "c"
  end
  if c == "0" then
    -- \0 (null) only when not followed by a decimal digit (else LegacyOctal)
    self:advance()
    return "\0"
  end
  if c == "x" then
    self:advance()
    local h = self.s:sub(self.pos, self.pos + 1)
    if #h == 2 and is_hex_digit(h:sub(1, 1)) and is_hex_digit(h:sub(2, 2)) then
      self.pos = self.pos + 2
      return string.char(tonumber(h, 16))
    end
    -- Annex B: invalid `\x` falls through to IdentityEscape of `x`.
    return "x"
  end
  if c == "u" then
    self:advance()
    if self:peek() == "{" then
      self:err("\\u{...} escapes require Unicode mode (deferred)")
    end
    local h = self.s:sub(self.pos, self.pos + 3)
    local ok = #h == 4
    if ok then
      for i = 1, 4 do
        if not is_hex_digit(h:sub(i, i)) then
          ok = false
          break
        end
      end
    end
    if ok then
      self.pos = self.pos + 4
      return cp_to_utf8(tonumber(h, 16))
    end
    -- Annex B: invalid `\u` falls through to IdentityEscape of `u`.
    return "u"
  end
  -- IdentityEscape: any SourceCharacter (in ~UnicodeMode)
  self:advance()
  return c
end

function Parser:parse_char_class()
  self:advance() -- consume '['
  local negated = false
  if self:peek() == "^" then
    negated = true
    self:advance()
  end
  local items = {}
  -- Per Annex B §B.1.2, ']' is excluded from ClassAtomNoDash, so a ']'
  -- immediately after '[' or '[^' terminates an EMPTY class: `[]` never
  -- matches and `[^]` matches any character (incl. line terminators).
  while not self:eof() and self:peek() ~= "]" do
    local atom1 = self:parse_class_atom()
    if self:peek() == "-" and self:peek(1) ~= "" and self:peek(1) ~= "]" then
      self:advance() -- consume '-'
      local atom2 = self:parse_class_atom()
      if atom1.kind == "char" and atom2.kind == "char" then
        items[#items + 1] = { kind = "range", from = atom1.c, to = atom2.c }
      else
        -- ClassEscape in range position: web-reality treats '-' as literal.
        items[#items + 1] = atom1
        items[#items + 1] = { kind = "char", c = "-" }
        items[#items + 1] = atom2
      end
    else
      items[#items + 1] = atom1
    end
  end
  self:expect("]")
  return { type = "class", negated = negated, items = items }
end

-- Parse one ClassAtom (inside `[...]`). Returns {kind="char",c=} or {kind="class",class=}.
function Parser:parse_class_atom()
  local c = self:peek()
  if c == "\\" then
    self:advance()
    if self:eof() then
      self:err("trailing backslash in class")
    end
    local e = self:peek()
    -- \b in class = backspace (U+0008)
    if e == "b" then
      self:advance()
      return { kind = "char", c = "\8" }
    end
    -- Class escapes
    if e == "d" or e == "D" or e == "s" or e == "S" or e == "w" or e == "W" then
      self:advance()
      return { kind = "class", class = e }
    end
    -- \cX or \c<control> inside class
    if e == "c" then
      -- Annex B ClassEscape `c ClassControlLetter` (digit/_) or
      -- CharacterEscape `c AsciiLetter` (letter): consume `\c<next>` and
      -- produce a control char (b % 32). Otherwise (eof or non-letter/digit/_),
      -- Annex B ClassAtomNoDash `\` [lookahead == 'c'] produces a literal
      -- backslash and leaves `c` for the next ClassAtom.
      local ctrl = self:peek(1) -- char after 'c'
      local b = ctrl ~= "" and string.byte(ctrl) or nil
      if
        b and ((b >= 65 and b <= 90) or (b >= 97 and b <= 122) or (b >= 48 and b <= 57) or b == 95)
      then
        self.pos = self.pos + 2 -- consume 'c' and ctrl
        return { kind = "char", c = string.char(b % 32) }
      end
      -- Literal backslash; do NOT consume 'c' (it becomes the next ClassAtom).
      return { kind = "char", c = "\\" }
    end
    -- Other escapes: parse via parse_char_escape_char (handles \f \n \r \t \v
    -- \0 \xHH \uHHHH and identity). Octal digits in class: LegacyOctalEscapeSequence.
    if e >= "0" and e <= "9" then
      -- LegacyOctalEscapeSequence — parse up to 3 octal digits (defer full correctness).
      return { kind = "char", c = self:parse_octal_escape_in_class() }
    end
    return { kind = "char", c = self:parse_char_escape_char() }
  end
  self:advance()
  return { kind = "char", c = c }
end

-- Parse a LegacyOctalEscapeSequence inside a character class. Best-effort;
-- takes longest valid octal run (1-3 digits) per Annex B §B.1.2.
function Parser:parse_octal_escape_in_class()
  self:advance() -- consume first digit
  local digits = { self.s:sub(self.pos - 1, self.pos - 1) }
  local first = tonumber(digits[1])
  local max_len
  if first >= 0 and first <= 3 then
    max_len = 3
  elseif first >= 4 and first <= 7 then
    max_len = 2
  else -- 8 or 9: not octal, single digit (decimal value)
    return string.char(first)
  end
  while #digits < max_len and not self:eof() do
    local c = self:peek()
    if c >= "0" and c <= "7" then
      self:advance()
      digits[#digits + 1] = c
    else
      break
    end
  end
  local val = tonumber(table.concat(digits), 8)
  if val and val <= 255 then
    return string.char(val)
  end
  return string.char(first)
end

-- Post-pass: resolve backref_pending nodes now that we know total paren count,
-- and named_backref_pending nodes against the name→indices map.
-- has_named: whether the pattern contains any GroupName. Under Annex B
-- ~UnicodeMode, \k<name> with no GroupName anywhere is demoted to the identity
-- escape `\k` (literal 'k') followed by the literal chars `<name>`.
function Parser:resolve_backrefs(node, name_to_indices, has_named)
  if type(node) ~= "table" then
    return node
  end
  local t = node.type
  if t == "backref_pending" then
    local n_val = tonumber(node.digits)
    if n_val and n_val <= self.paren_count then
      return { type = "backref", ns = { n_val } }
    end
    -- Not a backref: octal/decimal fallback. Split into literal chars (best-effort).
    return self:octal_fallback(node.digits)
  end
  if t == "named_backref_pending" then
    if not has_named then
      -- Annex B: demote \k to identity escape; <, name, > stay literal.
      return self:named_backref_demote(node.name)
    end
    local indices = name_to_indices and name_to_indices[node.name]
    if not indices or #indices == 0 then
      self:err("named backreference '" .. node.name .. "' has no matching group")
    end
    return { type = "backref", ns = indices }
  end
  -- Recurse into known child fields
  if t == "disjunction" then
    for i, alt in ipairs(node.alts) do
      node.alts[i] = self:resolve_backrefs(alt, name_to_indices, has_named)
    end
  elseif t == "concat" then
    for i, term in ipairs(node.terms) do
      node.terms[i] = self:resolve_backrefs(term, name_to_indices, has_named)
    end
  elseif t == "group" then
    node.child = self:resolve_backrefs(node.child, name_to_indices, has_named)
  elseif t == "quant" then
    node.child = self:resolve_backrefs(node.child, name_to_indices, has_named)
  end
  return node
end

-- Demote `\k<name>` (no GroupName in pattern) to a Concat of literal chars:
-- 'k', '<', name chars, '>'.
function Parser:named_backref_demote(name)
  local terms = {
    { type = "char", c = "k" },
    { type = "char", c = "<" },
  }
  for i = 1, #name do
    terms[#terms + 1] = { type = "char", c = name:sub(i, i) }
  end
  terms[#terms + 1] = { type = "char", c = ">" }
  return { type = "concat", terms = terms }
end

-- Best-effort LegacyOctalEscapeSequence fallback for `\d+` that wasn't a backref.
-- Returns a Char node or a Concat of Char nodes.
function Parser:octal_fallback(digits)
  local first = tonumber(digits:sub(1, 1))
  local prefix_len
  if first >= 1 and first <= 3 then
    prefix_len = math.min(3, #digits)
  elseif first >= 4 and first <= 7 then
    prefix_len = math.min(2, #digits)
  else -- 8 or 9
    prefix_len = 1
  end
  local prefix = digits:sub(1, prefix_len)
  local val = tonumber(prefix, 8)
  if not val or val > 255 then
    val = first
    prefix_len = 1
  end
  local terms = { { type = "char", c = string.char(val) } }
  for i = prefix_len + 1, #digits do
    terms[#terms + 1] = { type = "char", c = digits:sub(i, i) }
  end
  if #terms == 1 then
    return terms[1]
  end
  return { type = "concat", terms = terms }
end

-- Public parse entry: returns (ast, total_capturing_groups, names, has_named)
-- where names[paren_index+1] = name for named groups (1-based capture slot →
-- name), and has_named is true iff any capturing group has a name.
function M.parse(pattern)
  return Parser.new(pattern):parse()
end

-- ============================================================================
-- Compiler: AST → CPS matcher closures (§22.2.2)
-- ============================================================================
--
-- A Matcher is `function(x, c) -> MatchState | nil` where x is the current
-- MatchState and c is a continuation `function(y) -> MatchState | nil`.
-- MatchState = { input=, e=<1-based cursor>, cap={ [i]={s=,e=}|nil } }.
--
-- Closures mirror the spec's Matcher/MatcherContinuation structure 1:1.
-- Tail calls (`return m(...)`) bound stack depth for the common case;
-- pathological `()*` chains may hit Lua's ~200-deep call limit — mitigation
-- is explicitly deferred (see docs/ARCHITECTURE.md).

-- §22.2.2.7.3 Canonicalize (BMP / ~UnicodeMode): ASCII-only case folding.
-- For ASCII a-z under IgnoreCase: fold to A-Z. All other chars unchanged.
-- This matches step 9 (ch≥128 ∧ cu<128 → return ch) implicitly because we
-- never fold non-ASCII to ASCII.
local function canonicalize(ch, record)
  if not record.ignore_case then
    return ch
  end
  local b = string.byte(ch)
  if b >= 97 and b <= 122 then
    return string.char(b - 32)
  end
  return ch
end

-- §22.2.2.4.1 IsWordChar (1-based): e=0 or e=#input+1 → false; else ASCII word char.
local function is_word_char(input, e)
  if e < 1 or e > #input then
    return false
  end
  local b = string.byte(input[e])
  return (b >= 65 and b <= 90) or (b >= 97 and b <= 122) or (b >= 48 and b <= 57) or b == 95
end

local LINE_TERMINATORS = { ["\n"] = true, ["\r"] = true, ["\u{2028}"] = true, ["\u{2029}"] = true }
local function is_line_terminator(ch)
  return LINE_TERMINATORS[ch] == true
end

-- §22.2.2.9 WordCharacters (~UnicodeMode): [A-Za-z0-9_]
local function matches_class_escape(kind, ch)
  local b = string.byte(ch)
  if kind == "d" then
    return b >= 48 and b <= 57
  elseif kind == "D" then
    return not (b >= 48 and b <= 57)
  elseif kind == "w" then
    return (b >= 65 and b <= 90) or (b >= 97 and b <= 122) or (b >= 48 and b <= 57) or b == 95
  elseif kind == "W" then
    return not ((b >= 65 and b <= 90) or (b >= 97 and b <= 122) or (b >= 48 and b <= 57) or b == 95)
  elseif kind == "s" then
    return ch == " " or ch == "\t" or ch == "\n" or ch == "\v" or ch == "\f" or ch == "\r"
  elseif kind == "S" then
    return not (ch == " " or ch == "\t" or ch == "\n" or ch == "\v" or ch == "\f" or ch == "\r")
  end
  return false
end

-- Copy a captures list up to record.capturing_groups_count (entries may be nil).
local function copy_captures(cap, record)
  local out = {}
  for i = 1, record.capturing_groups_count do
    out[i] = cap[i]
  end
  return out
end

-- §22.2.2.7.1 CharacterSetMatcher (forward only; backward deferred with lookbehind).
-- Returns a Matcher that tests the input char at x.e against a predicate.
-- The predicate receives the canonicalized input char.
local function character_set_matcher(record, char_pred, invert)
  return function(x, c)
    local input = x.input
    local e = x.e
    if e > #input then
      return nil
    end
    local ch = input[e]
    local cc = canonicalize(ch, record)
    local found = char_pred(cc, ch)
    if invert then
      found = not found
    end
    if not found then
      return nil
    end
    local y = { input = input, e = e + 1, cap = x.cap }
    return c(y)
  end
end

local compile_node

-- §22.2.2.3.4 MatchSequence (forward).
local function compile_concat(terms, record)
  if #terms == 0 then
    return function(x, c)
      return c(x)
    end
  end
  local matchers = {}
  for i, t in ipairs(terms) do
    matchers[i] = compile_node(t, record)
  end
  local function run(idx, x, c)
    if idx > #matchers then
      return c(x)
    end
    local function d(y)
      return run(idx + 1, y, c)
    end
    return matchers[idx](x, d)
  end
  return function(x, c)
    return run(1, x, c)
  end
end

-- §22.2.2.3.3 MatchTwoAlternatives.
local function compile_disjunction(alts, record)
  if #alts == 1 then
    return compile_node(alts[1], record)
  end
  local matchers = {}
  for i, alt in ipairs(alts) do
    matchers[i] = compile_node(alt, record)
  end
  return function(x, c)
    for _, m in ipairs(matchers) do
      local r = m(x, c)
      if r then
        return r
      end
    end
    return nil
  end
end

-- §22.2.2.7 Atom :: `(` GroupSpecifier? Disjunction `)` (forward direction).
local function compile_group(node, record)
  local m = compile_node(node.child, record)
  if not node.capture then
    return m
  end
  local paren_index = node.paren_index -- 0-based; cap slot = paren_index + 1
  return function(x, c)
    local function d(y)
      local cap = copy_captures(y.cap, record)
      cap[paren_index + 1] = { s = x.e, e = y.e }
      local z = { input = y.input, e = y.e, cap = cap }
      return c(z)
    end
    return m(x, d)
  end
end

-- §22.2.2.3.1 RepeatMatcher — greedy + lazy. Implements step
-- "repeatmatcher-done" (empty-match guard) and "repeatmatcher-clear-captures".
local function compile_quant(node, record)
  local m = compile_node(node.child, record)
  local min = node.min
  local max = node.max
  local greedy = node.greedy
  local paren_index = node.paren_index
  local paren_count = node.paren_count

  local function repeat_matcher(min_, max_, match_state, continue_)
    if max_ == 0 then
      return continue_(match_state)
    end
    -- Continuation d: recurse with one fewer repetition remaining.
    local function d(y)
      -- step "repeatmatcher-done": prevent infinite loop on empty repetitions.
      if min_ == 0 and y.e == match_state.e then
        return nil
      end
      local min2 = (min_ == 0) and 0 or (min_ - 1)
      local max2 = (max_ == math.huge) and math.huge or (max_ - 1)
      return repeat_matcher(min2, max2, y, continue_)
    end
    -- step "repeatmatcher-clear-captures"
    local cap = copy_captures(match_state.cap, record)
    for k = paren_index + 1, paren_index + paren_count do
      cap[k] = nil
    end
    local xr = { input = match_state.input, e = match_state.e, cap = cap }
    if min_ ~= 0 then
      return m(xr, d)
    end
    if not greedy then
      local z = continue_(match_state)
      if z then
        return z
      end
      return m(xr, d)
    end
    -- greedy
    local z = m(xr, d)
    if z then
      return z
    end
    return continue_(match_state)
  end

  return function(x, c)
    return repeat_matcher(min, max, x, c)
  end
end

-- §22.2.2.4 CompileAssertion.
local function compile_anchor(kind, record)
  if kind == "^" then
    return function(x, c)
      local e = x.e
      if e == 1 then
        return c(x)
      end
      if record.multiline and is_line_terminator(x.input[e - 1]) then
        return c(x)
      end
      return nil
    end
  elseif kind == "$" then
    return function(x, c)
      local e = x.e
      if e == #x.input + 1 then
        return c(x)
      end
      if record.multiline and is_line_terminator(x.input[e]) then
        return c(x)
      end
      return nil
    end
  elseif kind == "\\b" then
    return function(x, c)
      local a = is_word_char(x.input, x.e - 1)
      local b = is_word_char(x.input, x.e)
      if a ~= b then
        return c(x)
      end
      return nil
    end
  elseif kind == "\\B" then
    return function(x, c)
      local a = is_word_char(x.input, x.e - 1)
      local b = is_word_char(x.input, x.e)
      if a == b then
        return c(x)
      end
      return nil
    end
  end
  error("regexp: unknown anchor " .. kind, 0)
end

-- §22.2.2.7 Atom :: `.` (DotAll-aware).
local function compile_dot(record)
  return function(x, c)
    local input = x.input
    local e = x.e
    if e > #input then
      return nil
    end
    local ch = input[e]
    if not record.dot_all and is_line_terminator(ch) then
      return nil
    end
    local y = { input = input, e = e + 1, cap = x.cap }
    return c(y)
  end
end

-- §22.2.2.7.2 BackreferenceMatcher (forward only).
-- `ns` is a list of capture slots (1-based); at runtime, the FIRST defined
-- capture wins (per CompileAtom for `k` GroupName: iterate GroupSpecifiersThatMatch
-- and use the first non-undefined capture). If all are undefined → succeed
-- without consuming (matches spec BackreferenceMatcher step "if r is undefined").
local function compile_backref(ns, record)
  return function(x, c)
    local cap = x.cap
    local r
    for i = 1, #ns do
      local cand = cap[ns[i]]
      if cand ~= nil then
        r = cand
        break
      end
    end
    if r == nil then
      return c(x) -- no defined capture → succeed without consuming
    end
    local input = x.input
    local e = x.e
    local rs, re = r.s, r.e
    local len = re - rs
    local f = e + len
    if f > #input + 1 then
      return nil
    end
    for i = 0, len - 1 do
      local a = input[rs + i]
      local b = input[e + i]
      if canonicalize(a, record) ~= canonicalize(b, record) then
        return nil
      end
    end
    local y = { input = input, e = f, cap = cap }
    return c(y)
  end
end

-- Build a per-item predicate for a CharacterClass node, applied to the
-- canonicalized input char. Returns (predicate, negated).
local function compile_class_items(node, record)
  local items = node.items
  local negated = node.negated
  -- Pre-canonicalize range endpoints once.
  local compiled = {}
  for _, item in ipairs(items) do
    if item.kind == "char" then
      compiled[#compiled + 1] = { kind = "char", c = canonicalize(item.c, record) }
    elseif item.kind == "range" then
      compiled[#compiled + 1] = {
        kind = "range",
        from_b = string.byte(item.from),
        to_b = string.byte(item.to),
        from_canon_b = string.byte(canonicalize(item.from, record)),
        to_canon_b = string.byte(canonicalize(item.to, record)),
      }
    elseif item.kind == "class" then
      compiled[#compiled + 1] = { kind = "class", class = item.class }
    end
  end
  local function pred(cc)
    local cc_b = string.byte(cc)
    for _, item in ipairs(compiled) do
      if item.kind == "char" then
        if item.c == cc then
          return true
        end
      elseif item.kind == "range" then
        -- Char is in the original range OR in the canonicalized range.
        if cc_b >= item.from_b and cc_b <= item.to_b then
          return true
        end
        if cc_b >= item.from_canon_b and cc_b <= item.to_canon_b then
          return true
        end
      elseif item.kind == "class" then
        if matches_class_escape(item.class, cc) then
          return true
        end
      end
    end
    return false
  end
  return pred, negated
end

local function compile_class_node(node, record)
  local pred, negated = compile_class_items(node, record)
  return character_set_matcher(record, pred, negated)
end

local function compile_class_escape_node(node, record)
  local kind = node.kind
  local function pred(cc)
    return matches_class_escape(kind, cc)
  end
  return character_set_matcher(record, pred, false)
end

compile_node = function(node, record)
  local t = node.type
  if t == "char" then
    local c_canon = canonicalize(node.c, record)
    local function pred(cc)
      return cc == c_canon
    end
    return character_set_matcher(record, pred, false)
  elseif t == "dot" then
    return compile_dot(record)
  elseif t == "concat" then
    return compile_concat(node.terms, record)
  elseif t == "disjunction" then
    return compile_disjunction(node.alts, record)
  elseif t == "group" then
    return compile_group(node, record)
  elseif t == "quant" then
    return compile_quant(node, record)
  elseif t == "anchor" then
    return compile_anchor(node.kind, record)
  elseif t == "class" then
    return compile_class_node(node, record)
  elseif t == "class_escape" then
    return compile_class_escape_node(node, record)
  elseif t == "backref" then
    return compile_backref(node.ns, record)
  elseif t == "empty" then
    return function(x, c)
      return c(x)
    end
  end
  error("regexp: unknown node type " .. t, 0)
end

-- §22.2.2.2 CompilePattern: returns a top-level matcher closure.
-- Signature: matcher(input_chars, start_index) → MatchState | nil.
-- On success, the returned MatchState has `.s` set to start_index (1-based).
-- The returned matcher is a callable table carrying:
--   .n_caps     : total capturing groups
--   .names      : names[paren_index+1] = name for named groups (1-based)
--   .has_named  : true iff any capturing group has a name
-- so consumers (e.g. exec building result.groups) can do duplicate resolution.
local function compile_pattern(ast, record, total_parens, names, has_named)
  local m = compile_node(ast, record)
  local function run(input_chars, start_index)
    local cap = {}
    local x = { input = input_chars, e = start_index, cap = cap }
    local function c(y)
      return y
    end
    local result = m(x, c)
    if result then
      result.s = start_index
    end
    return result
  end
  return setmetatable({
    n_caps = total_parens,
    names = names or {},
    has_named = has_named or false,
  }, {
    __call = function(_, ...)
      return run(...)
    end,
  })
end

local function make_record(flags, total_parens)
  flags = flags or ""
  return {
    ignore_case = flags:find("i", 1, true) ~= nil,
    multiline = flags:find("m", 1, true) ~= nil,
    dot_all = flags:find("s", 1, true) ~= nil,
    capturing_groups_count = total_parens,
  }
end

-- Public compile entry. Returns matcher_fn or (nil, err_msg).
function M.compile(pattern, flags)
  local ok, result = pcall(function()
    local ast, total_parens, names, has_named = Parser.new(pattern):parse()
    local record = make_record(flags, total_parens)
    return compile_pattern(ast, record, total_parens, names, has_named)
  end)
  if ok then
    return result
  end
  return nil, result
end

-- Convenience: run a compiled matcher on a Lua string.
-- Returns MatchState | nil. start_index defaults to 1.
function M.run(matcher_fn, input_str, start_index)
  local chars = M.to_chars(input_str)
  return matcher_fn(chars, start_index or 1)
end

-- Helper: extract the matched substring from a MatchState.
function M.matched_substring(state)
  if not state then
    return nil
  end
  local parts = {}
  for i = state.s, state.e - 1 do
    parts[#parts + 1] = state.input[i]
  end
  return table.concat(parts)
end

-- Helper: extract a captured substring (1-based capture index).
-- Returns the substring or nil (for undefined captures).
function M.capture_substring(state, n)
  if not state then
    return nil
  end
  local r = state.cap[n]
  if r == nil then
    return nil
  end
  local parts = {}
  for i = r.s, r.e - 1 do
    parts[#parts + 1] = state.input[i]
  end
  return table.concat(parts)
end

return M
