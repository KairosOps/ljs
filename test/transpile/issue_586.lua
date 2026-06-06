local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local run_js = H.run_js

it("break inside finally overrides normal completion", function()
  local output = run_js([[
    let result = "";
    for (let i = 0; i < 3; i++) {
      try {
        result += "T" + i;
      } finally {
        result += "F" + i;
        break;
      }
      result += "X";
    }
    console.log(result);
  ]])
  -- Expected: "T0F0"
  -- The break in finally should exit the loop immediately.
  -- "X" should not be added.
  -- Loop should not continue to i=1.
  assert.are.equal("T0F0\n", output)
end)

it("break inside finally overrides throw", function()
  local output = run_js([[
    let result = "";
    for (let i = 0; i < 3; i++) {
      try {
        result += "T" + i;
        throw "error";
      } finally {
        result += "F" + i;
        break;
      }
    }
    console.log(result);
  ]])
  -- Expected: "T0F0"
  -- The break in finally should override the throw and exit the loop normally.
  assert.are.equal("T0F0\n", output)
end)

it("continue inside finally overrides throw", function()
  local output = run_js([[
    let result = "";
    for (let i = 0; i < 2; i++) {
      try {
        result += "T" + i;
        throw "error";
      } finally {
        result += "F" + i;
        continue;
      }
    }
    console.log(result);
  ]])
  -- Expected: "T0F0T1F1"
  assert.are.equal("T0F0T1F1\n", output)
end)

it("nested try-finally with break in inner finally", function()
  local output = run_js([[
    let result = "";
    for (let i = 0; i < 2; i++) {
      try {
        try {
          result += "T" + i;
        } finally {
          result += "F1" + i;
          break;
        }
      } finally {
        result += "F2" + i;
      }
    }
    console.log(result);
  ]])
  -- Expected: "T0F10F20"
  assert.are.equal("T0F10F20\n", output)
end)
