local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

test("Function constructor: body only returns value", function()
  assert_eq(eval_js([[Function("return 1")()]]), 1)
end)

test("Function constructor: single param", function()
  assert_eq(eval_js([[Function("a", "return a + 1")(2)]]), 3)
end)
