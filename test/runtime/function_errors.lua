local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq = T.test, T.assert_eq
local eval_js, exec_js = R.eval_js, R.exec_js

-- ============================================================================
-- Direct call errors (#215)
-- ============================================================================

it("direct call on number throws TypeError", function()
  local ok, err = pcall(eval_js, "(5)()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a function"),
    "expected 'is not a function' in error: " .. tostring(err.message)
  )
end)

it("direct call on null throws TypeError", function()
  local ok, err = pcall(eval_js, "(null)()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a function"),
    "expected 'is not a function' in error: " .. tostring(err.message)
  )
end)

it("direct call on undefined throws TypeError", function()
  local ok, err = pcall(eval_js, "(undefined)()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a function"),
    "expected 'is not a function' in error: " .. tostring(err.message)
  )
end)

it("direct call on string throws TypeError", function()
  local ok, err = pcall(eval_js, "('hello')()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a function"),
    "expected 'is not a function' in error: " .. tostring(err.message)
  )
end)

-- ============================================================================
-- Member call errors (#213, #217)
-- ============================================================================

it("member call on null property throws TypeError", function()
  local ok, err = pcall(eval_js, "({foo: null}).foo()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a function"),
    "expected 'is not a function' in error: " .. tostring(err.message)
  )
end)

it("member call on number property throws TypeError", function()
  local ok, err = pcall(eval_js, "({foo: 42}).foo()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a function"),
    "expected 'is not a function' in error: " .. tostring(err.message)
  )
end)

it("member call on undefined property throws TypeError", function()
  local ok, err = pcall(eval_js, "({}).foo()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a function"),
    "expected 'is not a function' in error: " .. tostring(err.message)
  )
end)

-- ============================================================================
-- Constructor errors (#216)
-- ============================================================================

it("new on number throws TypeError", function()
  local ok, err = pcall(exec_js, "var x = 5; new x()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

it("new on null throws TypeError", function()
  local ok, err = pcall(exec_js, "var x = null; new x()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

it("new on string throws TypeError", function()
  local ok, err = pcall(exec_js, "var x = 'string'; new x()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

-- ============================================================================
-- Explicit this binding (#217)
-- ============================================================================

it("call non-function throws TypeError", function()
  local ok, err = pcall(eval_js, "(42).constructor.call(null, 5)()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a function") or err.message:find("is not a constructor"),
    "expected error about not being function/constructor: " .. tostring(err.message)
  )
end)

-- ============================================================================
-- instanceof checks on caught errors (#302)
-- ============================================================================

it("caught non-callable error is instanceof TypeError", function()
  assert.are.equal(true, exec_js([[try { (5)() } catch(e) { return e instanceof TypeError; }]]))
end)

it("caught member-call-on-null error is instanceof TypeError", function()
  assert.are.equal(true, exec_js([[try { null.foo() } catch(e) { return e instanceof TypeError; }]]))
end)

it("caught not-a-constructor error is instanceof TypeError", function()
  assert.are.equal(true, exec_js([[try { var x = 5; new x(); } catch(e) { return e instanceof TypeError; }]]))
end)

it("caught error is instanceof Error", function()
  assert.are.equal(true, exec_js([[try { (5)() } catch(e) { return e instanceof Error; }]]))
end)

it("caught error is not instanceof RangeError", function()
  assert.are.equal(false, exec_js([[try { (5)() } catch(e) { return e instanceof RangeError; }]]))
end)

it("caught error has message property", function()
  assert.are.equal(true, exec_js([[try { (5)() } catch(e) { return e.message; }]]):find("is not a function") ~= nil)
end)

it("caught error has name property", function()
  assert.are.equal("TypeError", exec_js([[try { (5)() } catch(e) { return e.name; }]]))
end)

-- ============================================================================
-- Arrow / method / bound non-constructors (#521)
-- ============================================================================

it("new on stored arrow function throws TypeError", function()
  local ok, err = pcall(exec_js, "var f = () => 1; new f()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

it("new on method shorthand throws TypeError", function()
  local ok, err = pcall(exec_js, "var obj = { m() {} }; new obj.m()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

it("new on regular function succeeds (#521 regression guard)", function()
  assert.are.equal(42, exec_js([[function F() { this.x = 42; }; return (new F()).x;]]))
end)

it("new on bound arrow function throws TypeError", function()
  local ok, err = pcall(exec_js, "var f = (() => 1).bind(null); new f()")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

-- ============================================================================
-- new on literal non-constructors (#597)
-- ============================================================================

it("new on number literal throws TypeError", function()
  local ok, err = pcall(eval_js, "new 42")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

it("new on boolean literal throws TypeError", function()
  local ok, err = pcall(eval_js, "new true")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

it("new on null literal throws TypeError", function()
  local ok, err = pcall(eval_js, "new null")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

it("new on string literal throws TypeError", function()
  local ok, err = pcall(eval_js, "new 'hello'")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)

it("new on undefined literal throws TypeError", function()
  local ok, err = pcall(eval_js, "new undefined")
  assert(not ok, "expected error")
  assert(err.name == "TypeError", "expected TypeError, got: " .. tostring(err.name))
  assert(
    err.message:find("is not a constructor"),
    "expected 'is not a constructor' in error: " .. tostring(err.message)
  )
end)
