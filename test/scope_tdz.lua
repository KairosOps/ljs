---@diagnostic disable: param-type-mismatch
local parser = require("ljs.parser")
local scope = require("ljs.scope")
local analysis = require("ljs.analysis")
local T = require("test.ljs_test")
local test, assert_eq = T.test, T.assert_eq

local function parse(src)
  return parser.parse(src)
end

local function assert_tdz_error(src, expected_name)
  local ast = parse(src)
  local root = scope.build(ast)
  local ok, err = pcall(analysis.check_tdz, root)
  if ok then
    error("expected TDZ error for: " .. src .. ", but check_tdz succeeded")
  end
  local msg = tostring(err)
  local expected = "Cannot access '" .. expected_name .. "' before initialization"
  assert(
    msg:find(expected, 1, true),
    "expected error containing '" .. expected .. "', got: " .. msg
  )
end

local function assert_tdz_ok(src)
  local ast = parse(src)
  local root = scope.build(ast)
  local ok, err = pcall(analysis.check_tdz, root)
  if not ok then
    error("expected no TDZ error for: " .. src .. ", got: " .. tostring(err))
  end
end

test("block-level: use before let decl errors", function()
  assert_tdz_error("console.log(x); let x = 5;", "x")
end)

test("block-level: let decl before use is fine", function()
  assert_tdz_ok("let x = 5; console.log(x);")
end)

test("block-level: inner block TDZ errors", function()
  assert_tdz_error("{ console.log(x); let x = 2; }", "x")
end)

test("block-level: inner block separate scope is fine", function()
  assert_tdz_ok("let x = 1; { let x = 2; }")
end)

test("cross-declarator: let y = x, x = 1 errors", function()
  assert_tdz_error("let y = x, x = 1;", "x")
end)

test("cross-declarator: let a = b, b = 2 errors", function()
  assert_tdz_error("let a = b, b = 2;", "b")
end)

test("cross-declarator: let x = 1, y = x is fine", function()
  assert_tdz_ok("let x = 1, y = x;")
end)

test("self-reference: let x = x errors", function()
  assert_tdz_error("let x = x;", "x")
end)

test("self-reference: const x = x errors", function()
  assert_tdz_error("const x = x;", "x")
end)

test("self-reference: let x = x + 1 errors", function()
  assert_tdz_error("let x = x + 1;", "x")
end)

test("destructure: let {x = x} = {} errors", function()
  assert_tdz_error("let {x = x} = {};", "x")
end)

test("destructure: let [x = x] = [] errors", function()
  assert_tdz_error("let [x = x] = [];", "x")
end)

test("destructure: let {x = y, y = 1} = {} errors", function()
  assert_tdz_error("let {x = y, y = 1} = {};", "y")
end)

test("destructure: let {y = 1, x = y} = {} is fine", function()
  assert_tdz_ok("let {y = 1, x = y} = {};")
end)

test("destructure: let [y = 1, x = y] = [] is fine", function()
  assert_tdz_ok("let [y = 1, x = y] = [];")
end)

test("destructure: let {x = 1} = {} is fine", function()
  assert_tdz_ok("let {x = 1} = {};")
end)

test("destructure: let {x = y} = {} is fine", function()
  assert_tdz_ok("let {x = y} = {};")
end)

test("destructure: let {y = x} = {}, x = 1 errors", function()
  assert_tdz_error("let {y = x} = {}, x = 1;", "x")
end)

test("destructure: let x = 1, {y = x} = {} is fine", function()
  assert_tdz_ok("let x = 1, {y = x} = {};")
end)

test("destructure: let {a = 1, b = a, c = b} = {} is fine", function()
  assert_tdz_ok("let {a = 1, b = a, c = b} = {};")
end)

test("destructure: let {x: {y = y}} = {x: {}} errors", function()
  assert_tdz_error("let {x: {y = y}} = {x: {}};", "y")
end)

test("destructure: let {c = 1, a: {b = c}} = {a: {}} is fine", function()
  assert_tdz_ok("let {c = 1, a: {b = c}} = {a: {}};")
end)

test("destructure: let {a: {b = c}, c = 1} = {a: {}} errors", function()
  assert_tdz_error("let {a: {b = c}, c = 1} = {a: {}};", "c")
end)

test("for-of: const self-reference errors", function()
  assert_tdz_error("for (const a of a) {}", "a")
end)

test("for-of: let self-reference errors", function()
  assert_tdz_error("for (let a of a) {}", "a")
end)

test("for-in: const self-reference errors", function()
  assert_tdz_error("for (const a in a) {}", "a")
end)

test("for-in: let self-reference errors", function()
  assert_tdz_error("for (let a in a) {}", "a")
end)

test("for-loop: let init self-reference errors", function()
  assert_tdz_error("for (let i = i; ;) {}", "i")
end)

test("for-loop: const init self-reference errors", function()
  assert_tdz_error("for (const i = i; ;) {}", "i")
end)

test("for-of: different names is fine", function()
  assert_tdz_ok("const a = [1]; for (const x of a) {}")
end)

test("for-in: different names is fine", function()
  assert_tdz_ok("const obj = {a:1}; for (const k in obj) {}")
end)

test("for-loop: normal init is fine", function()
  assert_tdz_ok("for (let i = 0; i < 3; i = i + 1) {}")
end)

test("for-of: self-reference shadows outer", function()
  assert_tdz_error("const a = [1]; for (const a of a) {}", "a")
end)

test("for-loop: let init self-reference in expression errors", function()
  assert_tdz_error("for (let i = i + 1; ;) {}", "i")
end)

test("boundary: function body is lazy, no TDZ", function()
  assert_tdz_ok("function foo() { console.log(x); } let x = 1;")
end)

test("boundary: arrow function body is lazy, no TDZ", function()
  assert_tdz_ok("let x = () => x;")
end)

test("boundary: function expression is lazy, no TDZ", function()
  assert_tdz_ok("let x = function() { return x; };")
end)

test("typeof: does not bypass TDZ in block-level", function()
  assert_tdz_error("typeof x; let x;", "x")
end)

test("typeof: does not bypass TDZ in self-reference", function()
  assert_tdz_error("let x = typeof x;", "x")
end)

test("var: no TDZ for var declarations", function()
  assert_tdz_ok("console.log(x); var x = 5;")
end)

test("var: var self-reference is fine", function()
  assert_tdz_ok("var x = x;")
end)

test("function: hoisting is fine", function()
  assert_tdz_ok("foo(); function foo() {}")
end)

test("inner shadows outer: OK", function()
  assert_tdz_ok("{ let x = 2; console.log(x); } let x = 1;")
end)

test("inner refs outer, no inner let: OK", function()
  assert_tdz_ok("let x = 1; { console.log(x); }")
end)

test("class: self-reference in extends errors", function()
  assert_tdz_error("class Foo extends Foo {}", "Foo")
end)

test("class: extends different name is fine", function()
  assert_tdz_ok("class Base {} class Foo extends Base {}")
end)

test("for-of: nested self-reference errors", function()
  assert_tdz_error("for (let i of [1]) { for (let i of i) {} }", "i")
end)

test("for-in: let self-reference shadows outer", function()
  assert_tdz_error("let a = {x:1}; for (let a in a) {}", "a")
end)

test("for-in: const self-reference shadows outer", function()
  assert_tdz_error("const a = {x:1}; for (const a in a) {}", "a")
end)

test("for-loop: var init self-reference is fine", function()
  assert_tdz_ok("for (var i = i; i < 3; i = i + 1) {}")
end)

test("const: block-level use before decl errors", function()
  assert_tdz_error("console.log(x); const x = 5;", "x")
end)

test("destructure: let {x} = x errors (init refs binding)", function()
  assert_tdz_error("let {x} = x;", "x")
end)

test("destructure: let [a] = a errors (init refs binding)", function()
  assert_tdz_error("let [a] = a;", "a")
end)

test("block-level: bare ref before decl errors", function()
  assert_tdz_error("x; let x = 5;", "x")
end)

test("block-level: arg before decl errors", function()
  assert_tdz_error("f(x); let x;", "x")
end)

test("block-level: condition before decl errors", function()
  assert_tdz_error("if (x) {} let x;", "x")
end)

test("block-level: assignment before decl errors", function()
  assert_tdz_error("x = 3; let x;", "x")
end)

test("multi-decl: let x = 1, {y = x} = {} is fine", function()
  assert_tdz_ok("let x = 1, {y = x} = {};")
end)

test("for-loop: i referenced after init is fine", function()
  assert_tdz_ok("for (let i = 0; i < i + 3; i = i + 1) {}")
end)

test("for-of: destructure self-reference errors", function()
  assert_tdz_error("for (const {x = x} of [{}]) {}", "x")
end)

test("for-of: destructure cross-reference errors", function()
  assert_tdz_error("for (const {a = b, b = 1} of [{}]) {}", "b")
end)

test("for-of: destructure valid reference is fine", function()
  assert_tdz_ok("for (const {a = 1, b = a} of [{}]) {}")
end)

test("for-of: let destructure self-reference errors", function()
  assert_tdz_error("for (let {x = x} of [{}]) {}", "x")
end)

test("for-in: destructure self-reference errors", function()
  assert_tdz_error("for (const {x = x} in {a:1}) {}", "x")
end)

test("for-of: array destructure self-reference errors", function()
  assert_tdz_error("for (const [x = x] of [[1]]) {}", "x")
end)

test("switch: use before let decl in case body errors", function()
  assert_tdz_error("switch(1) { case 1: console.log(y); let y = 5; }", "y")
end)

test("switch: let decl before use in case body is fine", function()
  assert_tdz_ok("switch(1) { case 1: let y = 5; console.log(y); }")
end)

test("switch: use before let decl across cases errors", function()
  assert_tdz_error("switch(1) { case 1: f(y); case 2: let y; }", "y")
end)

test("switch: default clause use before let errors", function()
  assert_tdz_error("switch(1) { default: console.log(y); let y; }", "y")
end)

test("switch: var decl has no TDZ", function()
  assert_tdz_ok("switch(1) { case 1: console.log(y); var y; }")
end)

test("switch: class TDZ errors", function()
  assert_tdz_error("switch(1) { case 1: new Foo(); class Foo {} }", "Foo")
end)

test("switch: destructuring self-reference errors", function()
  assert_tdz_error("switch(1) { case 1: let {x = x} = {}; }", "x")
end)

test("switch: const use before decl errors", function()
  assert_tdz_error("switch(1) { case 1: f(w); const w = 1; }", "w")
end)

test("block-nested: ref inside block before outer let errors", function()
  assert_tdz_error("{ f(x); } let x;", "x")
end)

test("block-nested: switch case block ref before let errors", function()
  assert_tdz_error("switch(1) { case 1: { f(y); } case 2: let y; }", "y")
end)

test("block-nested: separate scopes inner shadows OK", function()
  assert_tdz_ok("{ let y = 1; } let y = 2;")
end)

test("block-nested: deeply nested ref before outer let errors", function()
  assert_tdz_error("{ { f(x); } } let x;", "x")
end)

test("block-nested: switch if-body block ref before let errors", function()
  assert_tdz_error("switch(1) { case 1: if (true) { f(y); } case 2: let y; }", "y")
end)

test("block-nested: inner block own TDZ errors", function()
  assert_tdz_error("{ console.log(x); let x = 2; } let x;", "x")
end)

test("block-nested: function decl shadows outer OK", function()
  assert_tdz_ok("{ function x() {} console.log(x); } let x;")
end)

test("catch: catch param shadows outer let", function()
  assert_tdz_ok("try {} catch(x) { console.log(x); } let x = 1;")
end)

test("catch: different param name does not shadow", function()
  assert_tdz_error("try {} catch(e) { console.log(x); } let x;", "x")
end)

-- #708: Default parameter self/forward-reference TDZ
test("param: self-reference (a = a) errors", function()
  assert_tdz_error("function f(a = a) {}", "a")
end)

test("param: forward-reference (a = b, b = 2) errors", function()
  assert_tdz_error("function f(a = b, b = 2) {}", "b")
end)

test("param: forward-ref past plain param (a = c, b, c) errors", function()
  assert_tdz_error("function f(a = c, b, c) {}", "c")
end)

test("param: backward-ref (a, b = a) is fine", function()
  assert_tdz_ok("function f(a, b = a) {}")
end)

test("param: sequential forward (a = 1, b = a) is fine", function()
  assert_tdz_ok("function f(a = 1, b = a) {}")
end)

test("param: default refs outer var is fine", function()
  assert_tdz_ok("var x = 1; function f(a = x) {}")
end)
