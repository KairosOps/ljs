local T = require("test.ljs_test")
local R = require("test.helpers.runtime")
local test, assert_eq, assert_js = T.test, T.assert_eq, R.assert_js
local eval_js, exec_js = R.eval_js, R.exec_js

it("binary op with undeclared RHS throws ReferenceError", function()
  local ok, err = pcall(exec_js, "var z = 1 + y;")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
  assert(err.message:find("y"), "expected 'y' in message: " .. tostring(err.message))
end)

it("undeclared identifier in expression throws ReferenceError", function()
  local ok, err = pcall(eval_js, "foo + 1")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("undeclared identifier in call throws ReferenceError", function()
  local ok, err = pcall(eval_js, "undeclaredFn()")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("typeof undeclared returns undefined (no throw)", function()
  assert_js("typeof undeclaredVar", "undefined")
end)

it("typeof undeclared.prop throws ReferenceError (member access evaluates base)", function()
  local ok, err = pcall(exec_js, "typeof undeclaredVar.prop;")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("declared var does not throw", function()
  assert_js("(function() { var x = 1; return x + 2; })()", 3)
end)

it("known global does not throw", function()
  assert_js("typeof console", "object")
end)

it("typeof with declared var works", function()
  assert_js("(function() { var x = 42; return typeof x; })()", "number")
end)

it("compound assignment with undeclared throws ReferenceError", function()
  local ok, err = pcall(exec_js, "var x = 1; x += y;")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("chained compound assignment a = b += 5 with undeclared b throws ReferenceError", function()
  local ok, err = pcall(exec_js, "var a; a = b += 5;")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
  assert(err.message:find("b"), "expected 'b' in message: " .. tostring(err.message))
end)

it("simple assignment to undeclared creates global (sloppy mode)", function()
  exec_js("globalTestVar = 42;")
  assert_js("globalTestVar", 42)
end)

it("undeclared in return throws ReferenceError", function()
  local ok, err = pcall(exec_js, "function f() { return noSuch; } f();")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("undeclared in comparison throws ReferenceError", function()
  local ok, err = pcall(eval_js, "x === 1")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("delete undeclared returns true (no throw)", function()
  assert_js("delete noSuchVar", true)
end)

it("void with undeclared throws ReferenceError", function()
  local ok, err = pcall(eval_js, "void noSuchVar")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("undeclared in ternary condition throws ReferenceError", function()
  local ok, err = pcall(eval_js, "noSuch ? 1 : 2")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("undeclared in unary minus throws ReferenceError", function()
  local ok, err = pcall(eval_js, "-noSuch")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("undeclared in logical op throws ReferenceError", function()
  local ok, err = pcall(eval_js, "true && noSuch")
  assert(not ok, "expected error")
  assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
end)

it("declared function parameter does not throw", function()
  assert_js("(function(x) { return x + 1; })(10)", 11)
end)

it("declared let does not throw", function()
  assert_js("(function() { let x = 5; return x + 1; })()", 6)
end)
