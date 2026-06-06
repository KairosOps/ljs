local T = require("test.ljs_test")
local H = require("test.helpers.transpile")
local test, assert_eq = T.test, T.assert_eq
local transpile_ok, run_js, emit_ok = H.transpile_ok, H.run_js, H.emit_ok

-- ============================================================================
-- Unit tests — update expressions (++/--)
-- ============================================================================

it("i++ expression form transpiles to IIFE", function()
  local code = transpile_ok("let x = i++;")
  assert(code:find("local _t = _ljs_to_number%(i%)"), "expected _t = _ljs_to_number(i)")
  assert(code:find("return _t"), "expected return of old value")
  assert(code:find("i = _ljs_to_number%(i%) %+ 1"), "expected numeric increment")
end)

it("++i expression form transpiles to IIFE", function()
  local code = transpile_ok("let x = ++i;")
  local ecode = emit_ok("let x = ++i;")
  assert(not ecode:find("local _t"), "no temp for prefix")
  assert(code:find("i = _ljs_to_number%(i%) %+ 1"), "expected numeric increment")
  assert(code:find("return i"), "expected return of new value")
end)

it("i-- expression form transpiles to IIFE", function()
  local code = transpile_ok("let x = i--;")
  assert(code:find("local _t = _ljs_to_number%(i%)"), "expected save of old value")
  assert(code:find("i = _ljs_sub%(i, 1%)"), "expected decrement via _ljs_sub")
  assert(code:find("return _t"), "expected return of old value")
end)

it("--i expression form transpiles to IIFE", function()
  local code = transpile_ok("let x = --i;")
  local ecode = emit_ok("let x = --i;")
  assert(not ecode:find("local _t"), "no temp for prefix")
  assert(code:find("i = _ljs_sub%(i, 1%)"), "expected decrement via _ljs_sub")
  assert(code:find("return i"), "expected return of new value")
end)

it("i++ as statement emits plain assignment", function()
  local code = transpile_ok("i++;")
  assert(code:find("i = _ljs_to_number%(i%) %+ 1"), "expected numeric assignment")
end)

it("--i as statement emits plain assignment", function()
  local code = transpile_ok("--i;")
  assert(code:find("i = _ljs_sub%(i, 1%)"), "expected _ljs_sub assignment")
end)

it("i++ uses numeric addition (not _ljs_add)", function()
  local code = transpile_ok("i++;")
  assert(code:find("_ljs_to_number%(i%) %+ 1"), "expected _ljs_to_number(i) + 1")
  assert(not code:find("i = _ljs_add"), "should not use _ljs_add for ++")
end)

it("--i still has _ljs_add in preamble", function()
  local code = transpile_ok("--i;")
  assert(code:find("_ljs_add"), "_ljs_add always in preamble")
end)

it("for with i++ update uses numeric addition", function()
  local code = transpile_ok("for (let i = 0; i < 10; i++) { x; }")
  assert(code:find("_ljs_to_number%(i%) %+ 1"), "expected numeric increment")
  assert(code:find("while _ljs_to_boolean%(_ljs_lt%(i, 10%)%) do"), "expected while condition")
end)

it("for with --i update still has _ljs_add in preamble", function()
  local code = transpile_ok("for (let i = 10; i > 0; --i) { x; }")
  assert(code:find("_ljs_add"), "_ljs_add always in preamble")
end)

-- ============================================================================
-- Integration tests — update expressions (++/--)
-- ============================================================================

it("i++ in for loop produces correct count", function()
  local output = run_js([[
    let result = "";
    for (let i = 0; i < 3; i++) {
      result = result + i;
    }
    console.log(result);
  ]])
  assert.are.equal("012", output:gsub("%s+", ""))
end)

it("i-- decrements correctly", function()
  local output = run_js([[
    let x = 5;
    x--;
    console.log(x);
  ]])
  assert.are.equal("4", output:gsub("%s+", ""))
end)

it("postfix i++ returns old value", function()
  local output = run_js([[
    let x = 5;
    console.log(x++);
  ]])
  assert.are.equal("5", output:gsub("%s+", ""))
end)

it("prefix ++i returns new value", function()
  local output = run_js([[
    let x = 5;
    console.log(++x);
  ]])
  assert.are.equal("6", output:gsub("%s+", ""))
end)

it("--i as statement emits _ljs_add (not raw subtraction)", function()
  local code = transpile_ok("--i;")
  assert(not code:find("i = i %- 1"), "should not use raw subtraction")
  assert(code:find("_ljs_add"), "should use _ljs_add for ToNumber coercion")
end)

it("--string operand coerces via ToNumber", function()
  local output = run_js([[
    let x = "5";
    x--;
    console.log(x);
  ]])
  assert.are.equal("4", output:gsub("%s+", ""))
end)

it("--null operand coerces to -1", function()
  local output = run_js([[
    let x = null;
    x--;
    console.log(x);
  ]])
  assert.are.equal("-1", output:gsub("%s+", ""))
end)

it("--boolean true operand coerces to 0", function()
  local output = run_js([[
    let x = true;
    x--;
    console.log(x);
  ]])
  assert.are.equal("0", output:gsub("%s+", ""))
end)

it("--boolean false operand coerces to -1", function()
  local output = run_js([[
    let x = false;
    x--;
    console.log(x);
  ]])
  assert.are.equal("-1", output:gsub("%s+", ""))
end)

it("--undefined operand produces NaN", function()
  local output = run_js([[
    let x = undefined;
    x--;
    console.log(x);
  ]])
  assert.are.equal("NaN", output:gsub("%s+", ""))
end)

it("prefix --x with string coerces via ToNumber", function()
  local output = run_js([[
    let x = "10";
    console.log(--x);
  ]])
  assert.are.equal("9", output:gsub("%s+", ""))
end)

it("postfix i++ unit: _t holds _ljs_to_number(arg)", function()
  local code = transpile_ok("let x = i++;")
  assert(code:find("local _t = _ljs_to_number%(i%)"), "expected _t = _ljs_to_number(i)")
end)

it("postfix x++ with null returns 0", function()
  local output = run_js([[
    let x = null;
    console.log(x++);
  ]])
  assert.are.equal("0", output:gsub("%s+", ""))
end)

it("postfix x-- with null returns 0", function()
  local output = run_js([[
    let x = null;
    console.log(x--);
  ]])
  assert.are.equal("0", output:gsub("%s+", ""))
end)

it("postfix x++ with true returns 1", function()
  local output = run_js([[
    let x = true;
    console.log(x++);
  ]])
  assert.are.equal("1", output:gsub("%s+", ""))
end)

it("postfix x-- with true returns 1", function()
  local output = run_js([[
    let x = true;
    console.log(x--);
  ]])
  assert.are.equal("1", output:gsub("%s+", ""))
end)

it("postfix x++ with false returns 0", function()
  local output = run_js([[
    let x = false;
    console.log(x++);
  ]])
  assert.are.equal("0", output:gsub("%s+", ""))
end)

it("postfix x-- with false returns 0", function()
  local output = run_js([[
    let x = false;
    console.log(x--);
  ]])
  assert.are.equal("0", output:gsub("%s+", ""))
end)

it("postfix x++ with string returns ToNumber", function()
  local output = run_js([[
    let x = "7";
    console.log(x++);
  ]])
  assert.are.equal("7", output:gsub("%s+", ""))
end)

it("postfix x-- with string returns ToNumber", function()
  local output = run_js([[
    let x = "5";
    console.log(x--);
  ]])
  assert.are.equal("5", output:gsub("%s+", ""))
end)

it("postfix x-- with undefined returns NaN", function()
  local output = run_js([[
    let x = undefined;
    console.log(x--);
  ]])
  assert.are.equal("NaN", output:gsub("%s+", ""))
end)

it("postfix x++ with undefined returns NaN", function()
  local output = run_js([[
    let x = undefined;
    console.log(x++);
  ]])
  assert.are.equal("NaN", output:gsub("%s+", ""))
end)

it("++string operand coerces to number", function()
  local output = run_js([[
    let x = "5";
    x++;
    console.log(x);
  ]])
  assert.are.equal("6", output:gsub("%s+", ""))
end)

it("++null operand coerces to 1", function()
  local output = run_js([[
    let x = null;
    x++;
    console.log(x);
  ]])
  assert.are.equal("1", output:gsub("%s+", ""))
end)

it("++true operand coerces to 2", function()
  local output = run_js([[
    let x = true;
    x++;
    console.log(x);
  ]])
  assert.are.equal("2", output:gsub("%s+", ""))
end)

it("++false operand coerces to 1", function()
  local output = run_js([[
    let x = false;
    x++;
    console.log(x);
  ]])
  assert.are.equal("1", output:gsub("%s+", ""))
end)

it("++undefined operand produces NaN", function()
  local output = run_js([[
    let x = undefined;
    x++;
    console.log(x);
  ]])
  assert.are.equal("NaN", output:gsub("%s+", ""))
end)

it("++member expression coerces to number", function()
  local output = run_js([[
    let obj = {a: "3"};
    obj.a++;
    console.log(obj.a);
  ]])
  assert.are.equal("4", output:gsub("%s+", ""))
end)

it("prefix ++x with string coerces to number", function()
  local output = run_js([[
    let x = "10";
    console.log(++x);
  ]])
  assert.are.equal("11", output:gsub("%s+", ""))
end)
