---@diagnostic disable: need-check-nil
local T = require("test.ljs_test")
local parser = require("ljs.parser")
local test, assert_eq = T.test, T.assert_eq

test("strict: non-strict by default", function()
  local ast = parser.parse("let x = 1;")
  assert_eq(ast.strict, false)
end)

test("strict: directive prologue with double quotes", function()
  local ast = parser.parse('"use strict"; let x = 1;')
  assert_eq(ast.strict, true)
end)

test("strict: directive prologue with single quotes", function()
  local ast = parser.parse("'use strict'; let x = 1;")
  assert_eq(ast.strict, true)
end)

test("strict: directive after non-directive statement is ignored", function()
  local ast = parser.parse('42; "use strict";')
  assert_eq(ast.strict, false)
end)

test("strict: multiple use strict directives", function()
  local ast = parser.parse('"use strict"; "use strict";')
  assert_eq(ast.strict, true)
end)

test("strict: function with use strict directive", function()
  local ast = parser.parse('function f() { "use strict"; }')
  local fn = ast.body[1]
  assert_eq(fn.type, "FunctionDeclaration")
  assert_eq(fn.strict, true)
end)

test("strict: function inherits strict from program", function()
  local ast = parser.parse('"use strict"; function f() {}')
  local fn = ast.body[2]
  assert_eq(fn.type, "FunctionDeclaration")
  assert_eq(fn.strict, true)
end)

test("strict: function in sloppy context is not strict", function()
  local ast = parser.parse("function f() {}")
  local fn = ast.body[1]
  assert_eq(fn.type, "FunctionDeclaration")
  assert_eq(fn.strict, false)
end)

test("strict: nested function inherits strict from parent function", function()
  local ast = parser.parse('function outer() { "use strict"; function inner() {} }')
  local outer = ast.body[1]
  assert_eq(outer.strict, true)
  local inner = outer.body.body[2]
  assert_eq(inner.type, "FunctionDeclaration")
  assert_eq(inner.strict, true)
end)

test("strict: function expression with use strict", function()
  local ast = parser.parse('let f = function() { "use strict"; };')
  local fn = ast.body[1].declarations[1].init
  assert_eq(fn.type, "FunctionExpression")
  assert_eq(fn.strict, true)
end)

test("strict: function expression inherits strict", function()
  local ast = parser.parse('"use strict"; let f = function() {};')
  local fn = ast.body[2].declarations[1].init
  assert_eq(fn.type, "FunctionExpression")
  assert_eq(fn.strict, true)
end)

test("strict: arrow function inherits from program", function()
  local ast = parser.parse('"use strict"; let f = () => 1;')
  local arrow = ast.body[2].declarations[1].init
  assert_eq(arrow.type, "ArrowFunctionExpression")
  assert_eq(arrow.strict, true)
end)

test("strict: arrow function non-strict by default", function()
  local ast = parser.parse("let f = () => 1;")
  local arrow = ast.body[1].declarations[1].init
  assert_eq(arrow.type, "ArrowFunctionExpression")
  assert_eq(arrow.strict, false)
end)

test("strict: class declaration is always strict", function()
  local ast = parser.parse("class A {}")
  local cls = ast.body[1]
  assert_eq(cls.type, "ClassDeclaration")
  assert_eq(cls.strict, true)
end)

test("strict: class expression is always strict", function()
  local ast = parser.parse("let A = class {};")
  local cls = ast.body[1].declarations[1].init
  assert_eq(cls.type, "ClassExpression")
  assert_eq(cls.strict, true)
end)

test("strict: method definition in class inherits strict", function()
  local ast = parser.parse("class A { method() {} }")
  local cls = ast.body[1]
  local method = cls.body[1]
  assert_eq(method.type, "MethodDefinition")
  assert_eq(method.strict, true)
end)

test("strict: method definition in sloppy context is not strict", function()
  local ast = parser.parse("let obj = { m() {} };")
  local obj = ast.body[1].declarations[1].init
  local method = obj.properties[1]
  assert_eq(method.value.type, "FunctionExpression")
  assert_eq(method.value.strict, false)
end)

test("strict: sloppy parent can have strict child", function()
  local ast = parser.parse('function outer() { function inner() { "use strict"; } }')
  local outer = ast.body[1]
  assert_eq(outer.strict, false)
  local inner = outer.body.body[1]
  assert_eq(inner.type, "FunctionDeclaration")
  assert_eq(inner.strict, true)
end)

test("strict: arrow function with use strict in block body", function()
  local ast = parser.parse('let f = () => { "use strict"; };')
  local arrow = ast.body[1].declarations[1].init
  assert_eq(arrow.type, "ArrowFunctionExpression")
  assert_eq(arrow.strict, true)
end)

test("strict: arrow function block body inherits from program", function()
  local ast = parser.parse('"use strict"; let f = () => {};')
  local arrow = ast.body[2].declarations[1].init
  assert_eq(arrow.type, "ArrowFunctionExpression")
  assert_eq(arrow.strict, true)
end)

test("strict: arrow function with use strict does not leak to parent", function()
  local ast = parser.parse('let f = () => { "use strict"; }; function g() {}')
  local arrow = ast.body[1].declarations[1].init
  assert_eq(arrow.strict, true)
  local fn = ast.body[2]
  assert_eq(fn.type, "FunctionDeclaration")
  assert_eq(fn.strict, false)
end)

test("strict: object method shorthand with use strict in body", function()
  local ast = parser.parse('let obj = { m() { "use strict"; } };')
  local obj = ast.body[1].declarations[1].init
  local method = obj.properties[1]
  assert_eq(method.value.type, "FunctionExpression")
  assert_eq(method.value.strict, true)
end)

test("strict: object method shorthand inherits from program", function()
  local ast = parser.parse('"use strict"; let obj = { m() {} };')
  local obj = ast.body[2].declarations[1].init
  local method = obj.properties[1]
  assert_eq(method.value.strict, true)
end)

test("strict: object method shorthand use strict does not leak", function()
  local ast = parser.parse('let obj = { m() { "use strict"; } }; function g() {}')
  local obj = ast.body[1].declarations[1].init
  local method = obj.properties[1]
  assert_eq(method.value.strict, true)
  local fn = ast.body[2]
  assert_eq(fn.type, "FunctionDeclaration")
  assert_eq(fn.strict, false)
end)

test("strict: propagation through strict arrow to nested function", function()
  local ast = parser.parse('let f = () => { "use strict"; function g() {} };')
  local arrow = ast.body[1].declarations[1].init
  assert_eq(arrow.strict, true)
  local fn = arrow.body.body[2]
  assert_eq(fn.type, "FunctionDeclaration")
  assert_eq(fn.strict, true)
end)

test("strict: single quote use strict inside function body", function()
  local ast = parser.parse("function f() { 'use strict'; }")
  local fn = ast.body[1]
  assert_eq(fn.type, "FunctionDeclaration")
  assert_eq(fn.strict, true)
end)

test("strict: single quote use strict in arrow block body", function()
  local ast = parser.parse("let f = () => { 'use strict'; };")
  local arrow = ast.body[1].declarations[1].init
  assert_eq(arrow.type, "ArrowFunctionExpression")
  assert_eq(arrow.strict, true)
end)

test("strict: single quote use strict in method shorthand body", function()
  local ast = parser.parse("let obj = { m() { 'use strict'; } };")
  local obj = ast.body[1].declarations[1].init
  local method = obj.properties[1]
  assert_eq(method.value.type, "FunctionExpression")
  assert_eq(method.value.strict, true)
end)

-- #718: "use strict" with non-simple parameters is SyntaxError

test("strict: destructuring param + use strict in arrow is SyntaxError", function()
  local ast, err = parser.parse("({ x }) => { 'use strict'; }")
  assert(ast == nil, "expected parse failure for destructuring + use strict")
  assert(
    tostring(err):find("Illegal 'use strict'"),
    "expected Illegal 'use strict' error, got: " .. tostring(err)
  )
end)

test("strict: default param + use strict in arrow is SyntaxError", function()
  local ast, err = parser.parse("(a = 1) => { 'use strict'; }")
  assert(ast == nil, "expected parse failure for default param + use strict")
  assert(
    tostring(err):find("Illegal 'use strict'"),
    "expected Illegal 'use strict' error, got: " .. tostring(err)
  )
end)

test("strict: rest param + use strict in arrow is SyntaxError", function()
  local ast, err = parser.parse("(...a) => { 'use strict'; }")
  assert(ast == nil, "expected parse failure for rest param + use strict")
  assert(
    tostring(err):find("Illegal 'use strict'"),
    "expected Illegal 'use strict' error, got: " .. tostring(err)
  )
end)

test("strict: simple params + use strict in arrow is OK", function()
  local ast = parser.parse("let f = (a, b) => { 'use strict'; return a + b; };")
  local arrow = ast.body[1].declarations[1].init
  assert_eq(arrow.type, "ArrowFunctionExpression")
  assert_eq(arrow.strict, true)
end)

test("strict: destructuring param + use strict in function expression is SyntaxError", function()
  local ast, err = parser.parse("let f = function({ x }) { 'use strict'; };")
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("Illegal 'use strict'"),
    "expected Illegal 'use strict' error, got: " .. tostring(err)
  )
end)

test("strict: default param + use strict in function declaration is SyntaxError", function()
  local ast, err = parser.parse("function f(a = 1) { 'use strict'; }")
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("Illegal 'use strict'"),
    "expected Illegal 'use strict' error, got: " .. tostring(err)
  )
end)

test("strict: rest param + use strict in function declaration is SyntaxError", function()
  local ast, err = parser.parse("function f(...a) { 'use strict'; }")
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("Illegal 'use strict'"),
    "expected Illegal 'use strict' error, got: " .. tostring(err)
  )
end)

test("strict: simple params + use strict in function declaration is OK", function()
  local ast = parser.parse("function f(a, b) { 'use strict'; }")
  local fn = ast.body[1]
  assert_eq(fn.type, "FunctionDeclaration")
  assert_eq(fn.strict, true)
end)

test("strict: array destructuring param + use strict in arrow is SyntaxError", function()
  local ast, err = parser.parse("([a]) => { 'use strict'; }")
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("Illegal 'use strict'"),
    "expected Illegal 'use strict' error, got: " .. tostring(err)
  )
end)

test("strict: escaped \\u0069mplements in var destructuring is SyntaxError (#757)", function()
  local ast, err = parser.parse('"use strict"; var {\\u0069mplements} = {};')
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("escaped"),
    "expected escaped error, got: " .. tostring(err)
  )
end)

test("strict: escaped \\u0069nterface in expression is SyntaxError (#757)", function()
  local ast, err = parser.parse('"use strict"; \\u0069nterface;')
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("escaped"),
    "expected escaped error, got: " .. tostring(err)
  )
end)

test("strict: escaped \\u0070ackage in function param is SyntaxError (#757)", function()
  local ast, err = parser.parse('"use strict"; function f({\\u0070ackage}) {}')
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("escaped"),
    "expected escaped error, got: " .. tostring(err)
  )
end)

test("sloppy: escaped \\u0069mplements in var destructuring is OK (#757)", function()
  local ast = parser.parse("var {\\u0069mplements} = {};")
  assert_eq(ast ~= nil, true)
end)

test("sloppy: escaped \\u0069nterface in expression is OK (#757)", function()
  local ast = parser.parse("\\u0069nterface;")
  assert_eq(ast ~= nil, true)
end)

test("strict: escaped \\u0073tatic in class method body is SyntaxError (#757)", function()
  local ast, err = parser.parse('"use strict"; function f() { var {\\u0073tatic} = {}; }')
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("escaped"),
    "expected escaped error, got: " .. tostring(err)
  )
end)

test("strict: escaped \\u0070rivate in object shorthand is SyntaxError (#757)", function()
  local ast, err = parser.parse('"use strict"; x = {\\u0070rivate};')
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("escaped"),
    "expected escaped error, got: " .. tostring(err)
  )
end)

test("strict: escaped \\u0069mplements as var name is SyntaxError (#757)", function()
  local ast, err = parser.parse('"use strict"; var \\u0069mplements = 1;')
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("escaped"),
    "expected escaped error, got: " .. tostring(err)
  )
end)

test("strict: escaped \\u0070ackage as function name is SyntaxError (#757)", function()
  local ast, err = parser.parse('"use strict"; function \\u0070ackage() {}')
  assert(ast == nil, "expected parse failure")
  assert(
    tostring(err):find("escaped"),
    "expected escaped error, got: " .. tostring(err)
  )
end)

test("sloppy: escaped \\u0069mplements as var name is OK (#757)", function()
  local ast = parser.parse("var \\u0069mplements = 1;")
  assert_eq(ast ~= nil, true)
end)
