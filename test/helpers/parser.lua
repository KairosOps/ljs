-- Parser test helpers module
local parser = require("ljs.parser")
local assert = require("luassert")

local function assert_contains(actual, expected, path)
  path = path or "root"
  if type(actual) ~= type(expected) then
    error(string.format("%s: type mismatch, expected %s got %s", path, type(expected), type(actual)))
  end
  if type(expected) == "table" then
    for k, v in pairs(expected) do
      local kstr = type(k) == "number" and ("[" .. k .. "]") or tostring(k)
      assert_contains(actual[k], v, path .. "." .. kstr)
    end
  else
    if actual ~= expected then
      error(string.format("%s: expected %s, got %s", path, tostring(expected), tostring(actual)))
    end
  end
end

local function assert_parse_ok(source, expected_body, msg)
  local ast, err = parser.parse(source)
  if not ast then
    error(string.format("%s: parse failed: %s", msg or source, tostring(err)))
  end
  assert_contains(ast, { type = "Program", body = expected_body }, msg or source)
end

local function assert_parse_fail(source, substr, msg)
  local ast, err = parser.parse(source)
  if ast then
    error(string.format("%s: expected failure but got result", msg or source))
  end
  if substr and not string.find(tostring(err), substr, 1, true) then
    error(
      string.format(
        "%s: expected error containing '%s', got '%s'",
        msg or source,
        substr,
        tostring(err)
      )
    )
  end
end

local function tok(source, idx)
  local tokens, err = parser.tokenize(source)
  if not tokens then
    error("tokenize failed: " .. tostring(err))
  end
  return tokens[idx]
end

local function assert_tok(source, idx, ttype, tvalue, msg)
  local t = tok(source, idx)
  assert.are.equal(ttype, t.type, msg or ("token " .. idx .. " type"))
  if tvalue ~= nil then
    assert.are.equal(tvalue, t.value, msg or ("token " .. idx .. " value"))
  end
end

local function assert_tokenize_fail(source, substr, msg)
  local tokens, err = parser.tokenize(source)
  if tokens then
    error(string.format("%s: expected failure but got tokens", msg or source))
  end
  if substr and not string.find(tostring(err), substr, 1, true) then
    error(
      string.format(
        "%s: expected error containing '%s', got '%s'",
        msg or source,
        substr,
        tostring(err)
      )
    )
  end
end

local function assert_parse_error(source, expected_line, expected_col, msg)
  local ast, err = parser.parse(source)
  if ast then
    error(string.format("%s: expected error but got result", msg or source))
  end
  if not parser.is_parse_error(err) then
    error(string.format("%s: expected ParseError, got %s", msg or source, type(err)))
  end
  ---@diagnostic disable-next-line: undefined-field, need-check-nil
  assert.are.equal(expected_line, err.line, string.format("%s: error line", msg or source))
  ---@diagnostic disable-next-line: undefined-field, need-check-nil
  assert.are.equal(expected_col, err.col, string.format("%s: error col", msg or source))
end

local function assert_tokenize_error(source, expected_line, expected_col, msg)
  local tokens, err = parser.tokenize(source)
  if tokens then
    error(string.format("%s: expected failure but got tokens", msg or source))
  end
  if not parser.is_parse_error(err) then
    error(string.format("%s: expected ParseError, got %s", msg or source, type(err)))
  end
  ---@diagnostic disable-next-line: undefined-field, need-check-nil
  assert.are.equal(expected_line, err.line, string.format("%s: error line", msg or source))
  ---@diagnostic disable-next-line: undefined-field, need-check-nil
  assert.are.equal(expected_col, err.col, string.format("%s: error col", msg or source))
end

return {
  parser = parser,
  assert_contains = assert_contains,
  assert_parse_ok = assert_parse_ok,
  assert_parse_fail = assert_parse_fail,
  tok = tok,
  assert_tok = assert_tok,
  assert_tokenize_fail = assert_tokenize_fail,
  assert_parse_error = assert_parse_error,
  assert_tokenize_error = assert_tokenize_error,
}
