local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq, assert_table_eq = R.test, R.assert_eq, T.assert_table_eq
local eval_js, exec_js, transpile_js = R.eval_js, R.exec_js, R.transpile_js

-- Ported from rxi/json.lua test/test.lua. Adapted to exercise JSON.parse
-- and JSON.stringify through the JS→Lua transpiler instead of calling the
-- library directly. Some rxi tests that exercise raw-library error paths
-- (sparse arrays, mixed keys) are still included but go through
-- JSON.stringify which has its own handling.

-- ============================================================================
-- JSON.parse — numbers (ported: rxi "numbers")
-- ============================================================================

it("parse number: 123.456", function()
  assert.are.equal(123.456, exec_js("return JSON.parse('123.456');"))
end)

it("parse number: -123", function()
  assert.are.equal(-123, exec_js("return JSON.parse('-123');"))
end)

it("parse number: -567.765", function()
  assert.are.equal(-567.765, exec_js("return JSON.parse('-567.765');"))
end)

it("parse number: 0", function()
  assert.are.equal(0, exec_js("return JSON.parse('0');"))
end)

it("parse number: 12.3", function()
  assert.are.equal(12.3, exec_js("return JSON.parse('12.3');"))
end)

it("parse number: scientific notation 13e2", function()
  assert.are.equal(13e2, exec_js("return JSON.parse('13e2');"))
end)

it("parse number: scientific notation 13E+2", function()
  assert.are.equal(13e2, exec_js("return JSON.parse('13E+2');"))
end)

it("parse number: scientific notation 13e-2", function()
  assert.are.equal(13e-2, exec_js("return JSON.parse('13e-2');"))
end)

-- ============================================================================
-- JSON.parse — literals (ported: rxi "literals")
-- ============================================================================

it("parse literal: true", function()
  assert.are.equal(true, exec_js("return JSON.parse('true');"))
end)

it("parse literal: false", function()
  assert.are.equal(false, exec_js("return JSON.parse('false');"))
end)

it("parse literal: null → JSON.null", function()
  assert.are.equal(true, exec_js("return JSON.parse('null') === JSON['null'];"))
end)

-- ============================================================================
-- JSON.stringify — literals (ported: rxi "literals")
-- ============================================================================

it("stringify true", function()
  assert.are.equal("true", exec_js("return JSON.stringify(true);"))
end)

it("stringify false", function()
  assert.are.equal("false", exec_js("return JSON.stringify(false);"))
end)

it("stringify null", function()
  assert.are.equal("null", exec_js("return JSON.stringify(null);"))
end)

-- ============================================================================
-- JSON.parse + JSON.stringify — string round-trips (ported: rxi "strings")
-- ============================================================================

it("string round-trip: empty string", function()
  assert.are.equal('""', exec_js("return JSON.stringify(JSON.parse('\"\"'));"))
end)

it("string round-trip: backslash", function()
  assert.are.equal([["\\"]], exec_js([[return JSON.stringify(JSON.parse('"\\\\"'));]]))
end)

it("string round-trip: Hello world", function()
  assert.are.equal('"Hello world"', exec_js([[return JSON.stringify(JSON.parse('"Hello world"'));]]))
end)

-- ============================================================================
-- JSON.parse — unicode (ported: rxi "unicode")
-- ============================================================================

it("parse unicode: Japanese", function()
  assert.are.equal("こんにちは世界", exec_js([[return JSON.parse('"\\u3053\\u3093\\u306b\\u3061\\u306f\\u4e16\\u754c"');]]))
end)

-- ============================================================================
-- JSON.parse — escape sequences (ported: rxi "decode escape")
-- ============================================================================

it("parse escape: unicode smiley ☺", function()
  assert.are.equal("☺", exec_js([[return JSON.parse('"\\u263a"');]]))
end)

it("parse escape: surrogate pair 😂", function()
  assert.are.equal("😂", exec_js([[return JSON.parse('"\\ud83d\\ude02"');]]))
end)

it('parse escape: \\r\\n\\t\\\\\\"', function()
  assert.are.equal('\r\n\t\\"', exec_js([[return JSON.parse('"\\r\\n\\t\\\\\\""');]]))
end)

it("parse escape: forward slash", function()
  assert.are.equal("/", exec_js([[return JSON.parse('"\\/"');]]))
end)

-- ============================================================================
-- JSON.stringify — escape sequences (ported: rxi "encode escape")
-- ============================================================================

it("stringify escape: quotes", function()
  assert.are.equal([["\"x\""]], exec_js([[return JSON.stringify("\"x\"");]]))
end)

it("stringify escape: newline", function()
  assert.are.equal([["x\ny"]], exec_js("return JSON.stringify('x\\ny');"))
end)

it("stringify escape: control characters", function()
  assert.are.equal([["x\u0000y"]], exec_js([[return JSON.stringify(JSON.parse('"x\\u0000y"'))]]))
end)

it('stringify escape: \\r\\n\\t\\\\\\"', function()
  assert.are.equal([["\r\n\t\\\""]], exec_js("return JSON.stringify('\\r\\n\\t\\\\\\\"');"))
end)

-- ============================================================================
-- JSON.parse — arrays (ported: rxi "arrays")
-- ============================================================================

it("parse array: simple", function()
  local arr = exec_js('return JSON.parse(\'["cat","dog","owl"]\');')
  assert.are.equal("cat", arr[1])
  assert.are.equal("dog", arr[2])
  assert.are.equal("owl", arr[3])
  assert.are.equal(3, arr.length)
end)

it("parse array: numbers", function()
  local arr = exec_js("return JSON.parse('[1, 2, 3, 4, 5, 6]');")
  assert.are.equal(6, arr.length)
  for i = 1, 6 do
    assert.are.equal(i, arr[i])
  end
end)

it("parse array: mixed", function()
  local arr = exec_js([[return JSON.parse('[1, 2, 3, "hello"]');]])
  assert.are.equal(4, arr.length)
  assert.are.equal("hello", arr[4])
end)

-- ============================================================================
-- JSON.parse — objects (ported: rxi "objects")
-- ============================================================================

it("parse object: simple", function()
  local obj = exec_js([[return JSON.parse('{ "name": "test", "id": 231 }');]])
  assert.are.equal("test", obj.name)
  assert.are.equal(231, obj.id)
end)

it("parse object: nested", function()
  local obj = exec_js([[return JSON.parse('{"x":1,"y":2,"z":[1,2,3]}');]])
  assert.are.equal(1, obj.x)
  assert.are.equal(2, obj.y)
  assert.are.equal(3, obj.z.length)
  assert.are.equal(1, obj.z[1])
  assert.are.equal(2, obj.z[2])
  assert.are.equal(3, obj.z[3])
end)

-- ============================================================================
-- JSON.parse — empty values (ported: rxi "decode empty")
-- ============================================================================

it("parse empty array", function()
  local arr = exec_js("return JSON.parse('[]');")
  assert.are.equal(0, arr.length)
end)

it("parse empty object", function()
  local obj = exec_js("return JSON.parse('{}');")
  assert.are.equal(nil, next(obj))
end)

it("parse empty string", function()
  assert.are.equal("", exec_js([[return JSON.parse('""');]]))
end)

-- ============================================================================
-- JSON.parse — invalid input (ported: rxi "decode invalid")
-- ============================================================================

local invalid_inputs = {
  "",
  " ",
  "{",
  "[",
  '{"x" : ',
  '{"x" : 1',
  '{"x" : z }',
  '{"x" : 123z }',
  "{x : 123 }",
  "{10 : 123 }",
  "{]",
  "[}",
  '"a',
  "10 xx",
  "{}123",
}

for _, input in ipairs(invalid_inputs) do
  it("parse invalid: " .. ("%q"):format(input), function()
    local ok = pcall(exec_js, ("return JSON.parse(%q);"):format(input))
    assert(not ok, "expected parse error for: " .. input)
  end)
end

-- ============================================================================
-- JSON.parse — invalid strings (ported: rxi "decode invalid string")
-- ============================================================================

local invalid_strings = {
  [["\z"]],
  [["\1"]],
  [["\u000z"]],
  [["\ud83d\ude0q"]],
}

for _, input in ipairs(invalid_strings) do
  it("parse invalid string: " .. input, function()
    local ok = pcall(exec_js, ("return JSON.parse('%s');"):format(input))
    assert(not ok, "expected parse error for: " .. input)
  end)
end

-- ============================================================================
-- JSON.stringify — arrays (ported: rxi "arrays")
-- ============================================================================

it("stringify array", function()
  assert.are.equal("[1,2,3]", exec_js("return JSON.stringify([1, 2, 3]);"))
end)

it("stringify empty array", function()
  assert.are.equal("[]", exec_js("return JSON.stringify([]);"))
end)

-- ============================================================================
-- JSON.stringify — objects (ported: rxi "objects")
-- ============================================================================

it("stringify object", function()
  local result = exec_js([[return JSON.stringify({a:1, b:2});]])
  assert(result:find('"a":1'), "expected a:1 in " .. result)
  assert(result:find('"b":2'), "expected b:2 in " .. result)
end)

it("stringify empty object", function()
  assert.are.equal("{}", exec_js("return JSON.stringify({});"))
end)

it("stringify nested", function()
  assert.are.equal('{"x":[1]}', exec_js("return JSON.stringify({x:[1]});"))
end)

it("stringify object with numeric .length is serialized as object", function()
  local result = exec_js([[return JSON.stringify({a:1, length:2});]])
  assert(result:find('"a":1'), "expected a:1 in " .. result)
  assert(result:find('"length":2'), "expected length:2 in " .. result)
  assert(not result:find("^%["), "should not start with [ got: " .. result)
end)

-- ============================================================================
-- JSON.stringify — numbers (ported: rxi "numbers")
-- ============================================================================

it("stringify number: 123.456", function()
  assert.are.equal("123.456", exec_js("return JSON.stringify(123.456);"))
end)

it("stringify number: 0", function()
  assert.are.equal("0", exec_js("return JSON.stringify(0);"))
end)

-- ============================================================================
-- JSON.stringify — NaN/Infinity → null
--
-- JS spec: JSON.stringify(NaN) → "null", JSON.stringify(Infinity) → "null".
-- Unlike the raw rxi library which errors, our stringify silently returns
-- "null" to match JS behaviour.
-- ============================================================================

it("stringify NaN → null", function()
  assert.are.equal("null", exec_js("return JSON.stringify(0/0);"))
end)

it("stringify Infinity → null", function()
  assert.are.equal("null", exec_js("return JSON.stringify(1/0);"))
end)

it("stringify -Infinity → null", function()
  assert.are.equal("null", exec_js("return JSON.stringify(-1/0);"))
end)

-- ============================================================================
-- Round-trip (ported: rxi round-trip patterns)
-- ============================================================================

it("round-trip array", function()
  assert.are.equal("[10,20]", exec_js("return JSON.stringify(JSON.parse('[10,20]'));"))
end)

it("round-trip object", function()
  assert.are.equal('{"k":"v"}', exec_js([[return JSON.stringify(JSON.parse('{"k":"v"}'));]]))
end)

-- ============================================================================
-- ljs-specific: JSON.parse wraps arrays with .length
--
-- The _ljs_arr marker set by our modified parse_array in json_lib.lua lets
-- _ljs_json_wrap distinguish parsed arrays from parsed objects.  After
-- wrapping, arrays get a .length property matching JS Array semantics.
-- ============================================================================

it("parse array gets .length", function()
  local arr = exec_js("return JSON.parse('[10, 20, 30]');")
  assert.are.equal(3, arr.length)
  assert.are.equal(10, arr[1])
  assert.are.equal(30, arr[3])
end)

it("parse empty array gets .length = 0", function()
  local arr = exec_js("return JSON.parse('[]');")
  assert.are.equal(0, arr.length)
end)

it("parse nested arrays get .length", function()
  local obj = exec_js("return JSON.parse('{\"a\":[[1]]}');")
  assert.are.equal(1, obj.a.length)
  assert.are.equal(1, obj.a[1].length)
  assert.are.equal(1, obj.a[1][1])
end)

it("parse array has Array.prototype methods", function()
  local arr = exec_js([[var a = JSON.parse('[1,2]'); a.push(3); return a;]])
  assert.are.equal(3, arr.length)
  assert.are.equal(3, arr[3])
end)

-- ============================================================================
-- ljs-specific: JSON.parse wraps objects as _ljs_object instances
--
-- Parsed objects are wrapped with _ljs_object so they support JS-style
-- property access (including prototype methods like hasOwnProperty).
-- ============================================================================

it("parse object is _ljs_object (has prototype methods)", function()
  assert.are.equal(true, exec_js([[return JSON.parse('{"a":1}').hasOwnProperty('a');]]))
  assert.are.equal(false, exec_js([[return JSON.parse('{"a":1}').hasOwnProperty('b');]]))
end)

it("parse nested object values are wrapped", function()
  assert.are.equal(true, exec_js([[return JSON.parse('{"inner":{"x":42}}').inner.hasOwnProperty('x');]]))
  assert.are.equal(42, exec_js([[return JSON.parse('{"inner":{"x":42}}').inner.x;]]))
end)

-- ============================================================================
-- ljs-specific: JSON.stringify with JS arrays
--
-- JS arrays created via literals have .length.  Our stringify detects
-- arrays by checking for a numeric .length property and serialises
-- elements 1..length.
-- ============================================================================

it("stringify JS array literal", function()
  assert.are.equal("[10,20,30]", exec_js("return JSON.stringify([10, 20, 30]);"))
end)

it("stringify JS array with null element → null", function()
  assert.are.equal("[null]", exec_js("return JSON.stringify([null]);"))
end)

-- ============================================================================
-- ljs-specific: JSON.stringify with null values
--
-- JSON null is represented as JSON.null (a sentinel value) so that null-valued
-- object keys are preserved in Lua tables.  This fixes round-trip fidelity:
-- JSON.stringify(JSON.parse('{"a":null}')) → '{"a":null}'.
--
-- Note: undefined values (Lua nil) are still skipped, which matches JS:
-- JSON.stringify({a: undefined}) → "{}".
-- ============================================================================

it("stringify skips nil/undefined values in objects", function()
  assert.are.equal("{}", exec_js("return JSON.stringify({a: undefined});"))
end)

it("parse object with null value preserves key", function()
  assert.are.equal(true, exec_js([[return JSON.parse('{"a":null}').hasOwnProperty('a');]]))
end)

it("parse object with null value round-trips", function()
  assert.are.equal('{"a":null}', exec_js([[return JSON.stringify(JSON.parse('{"a":null}'));]]))
end)

it("parse array with null element round-trips", function()
  assert.are.equal("[1,null,3]", exec_js("return JSON.stringify(JSON.parse('[1,null,3]'));"))
end)

it("parse nested object with null round-trips", function()
  assert.are.equal('{"a":{"b":null},"c":null}', exec_js([[return JSON.stringify(JSON.parse('{"a":{"b":null},"c":null}'));]]))
end)

it("JSON.null round-trips through stringify", function()
  assert.are.equal("null", exec_js("return JSON.stringify(JSON['null']);"))
end)

-- ============================================================================
-- ljs-specific: JSON.stringify ignores functions
--
-- JS spec: JSON.stringify(function(){}) → undefined.  In ljs, functions
-- are tables with __call metamethods.  Our stringify detects them and
-- returns nil, which means they're omitted from object properties.
-- ============================================================================

it("stringify skips function values in objects", function()
  assert.are.equal("{}", exec_js("return JSON.stringify({a: function(){}});"))
end)

-- ============================================================================
-- Code generation checks
-- ============================================================================

it("JSON.parse emits _ljs_call_member", function()
  local code = transpile_js("JSON.parse('1');")
  assert(code:find("_ljs_call_member"), "expected _ljs_call_member in output")
end)

it("JSON.stringify emits _ljs_call_member", function()
  local code = transpile_js("JSON.stringify(1);")
  assert(code:find("_ljs_call_member"), "expected _ljs_call_member in output")
end)
