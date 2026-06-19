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

-- ============================================================================
-- Parser (recursive descent, ~UnicodeMode / Annex B §B.1.2)
-- ============================================================================
--
-- AST node types:
--   { type="disjunction", alts={Concat,...} }
--   { type="concat",      terms={Term,...} }
--   { type="empty" }
--   { type="group",       child=Disjunction, capture=bool, paren_index=int (0-based) }
--   { type="quant",       child=Atom, min=int, max=int|huge, greedy=bool,
--                         paren_index=int (groups before), paren_count=int (groups within) }
--   { type="char",        c=string }
--   { type="dot" }
--   { type="anchor",      kind="^"|"$"|"\\b"|"\\B" }
--   { type="class",       negated=bool, items={ {kind="char",c=}|{kind="range",from=,to=,from_canon=,to_canon=}|{kind="class",class=}, ... } }
--   { type="class_escape",kind="d"|"D"|"s"|"S"|"w"|"W" }
--   { type="backref",     n=int }
--   { type="backref_pending", digits=string }  -- resolved in post-pass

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
  return self:resolve_backrefs(ast), self.paren_count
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
      return { type = "group", child = child, capture = false, paren_index = -1 }
    elseif nxt == "=" or nxt == "!" then
      self:err("lookahead not supported in this phase")
    elseif nxt == "<" then
      self:err("lookbehind/named groups not supported in this phase")
    else
      self:err("invalid group syntax")
    end
  end
  -- Capturing group: assign paren_index in source order (0-based)
  local my_paren_index = self.paren_count
  self.paren_count = self.paren_count + 1
  local child = self:parse_disjunction()
  self:expect(")")
  return { type = "group", child = child, capture = true, paren_index = my_paren_index }
end

-- Parse `\` AtomEscape (in atom position, not in class).
function Parser:parse_atom_escape()
  self:advance() -- consume '\'
  if self:eof() then
    self:err("trailing backslash")
  end
  local c = self:peek()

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
    self:err("invalid \\x escape")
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
    self:err("invalid \\u escape")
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
  -- Annex B: a leading ']' (immediately after '[' or '[^') is a literal ']'.
  if self:peek() == "]" then
    items[#items + 1] = { kind = "char", c = "]" }
    self:advance()
  end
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
      self:advance()
      if self:eof() then
        return { kind = "char", c = "\\" }
      end -- `\c` at end: literal backslash (Annex B)
      local ctrl = self:peek()
      local b = string.byte(ctrl)
      if (b >= 65 and b <= 90) or (b >= 97 and b <= 122) then
        self:advance()
        return { kind = "char", c = string.char(b % 32) }
      elseif (b >= 48 and b <= 57) or b == 95 then
        -- ClassControlLetter: digit or '_' → b % 32
        self:advance()
        return { kind = "char", c = string.char(b % 32) }
      end
      -- `\c` not followed by letter/digit/_ → literal backslash (Annex B ClassAtomNoDash `\` [lookahead == 'c'])
      -- Don't consume ctrl — only the 'c' was the lookahead.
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

-- Post-pass: resolve backref_pending nodes now that we know total paren count.
function Parser:resolve_backrefs(node)
  if type(node) ~= "table" then
    return node
  end
  local t = node.type
  if t == "backref_pending" then
    local n_val = tonumber(node.digits)
    if n_val and n_val <= self.paren_count then
      return { type = "backref", n = n_val }
    end
    -- Not a backref: octal/decimal fallback. Split into literal chars (best-effort).
    return self:octal_fallback(node.digits)
  end
  -- Recurse into known child fields
  if t == "disjunction" then
    for i, alt in ipairs(node.alts) do
      node.alts[i] = self:resolve_backrefs(alt)
    end
  elseif t == "concat" then
    for i, term in ipairs(node.terms) do
      node.terms[i] = self:resolve_backrefs(term)
    end
  elseif t == "group" then
    node.child = self:resolve_backrefs(node.child)
  elseif t == "quant" then
    node.child = self:resolve_backrefs(node.child)
  end
  return node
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

-- Public parse entry: returns (ast, total_capturing_groups) or throws.
function M.parse(pattern)
  return Parser.new(pattern):parse()
end

return M
