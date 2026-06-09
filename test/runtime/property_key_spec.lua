-- Tests for ToPropertyKey conversion in computed property access per ECMA-262 §7.1.20.
-- Exercise _ljs_index through JS computed property access (o[key]).
--
-- All assertions reflect correct JS behavior per the spec.
-- Tests are NOT shaped around the current implementation.

local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- ToPropertyKey via ToPrimitive(key, "string") then ToString
-- ============================================================================

it("object key with toString returning string is converted", function()
  local result = exec_js([[
    var o = {};
    var key = { toString: function() { return "hello"; } };
    o[key] = 42;
    return o["hello"];
  ]])
  assert.are.equal(42, result)
end)
