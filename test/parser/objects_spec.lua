local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local assert_parse_ok, assert_parse_fail = P.assert_parse_ok, P.assert_parse_fail

describe("Method shorthand", function()
  it("method shorthand: no params", function()
    assert_parse_ok("let o = { foo() {} };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("foo"), A.method_expr("foo", {}, A.block({}))),
        })
      ),
    })
  end)

  it("method shorthand: one param", function()
    assert_parse_ok("let o = { greet(name) { return name; } };", {
      A.let(
        "o",
        A.obj({
          A.prop(
            A.id("greet"),
            A.method_expr(
              "greet",
              A.ids("name"),
              A.block({
                A.ret(A.id("name")),
              })
            )
          ),
        })
      ),
    })
  end)

  it("method shorthand: multiple params", function()
    assert_parse_ok("let o = { add(a, b) { return a + b; } };", {
      A.let(
        "o",
        A.obj({
          A.prop(
            A.id("add"),
            A.method_expr(
              "add",
              A.ids("a", "b"),
              A.block({
                A.ret(A.bin("+", A.id("a"), A.id("b"))),
              })
            )
          ),
        })
      ),
    })
  end)

  it("method shorthand: complex body", function()
    assert_parse_ok("let o = { calc(n) { let x = n * 2; return x; } };", {
      A.let(
        "o",
        A.obj({
          A.prop(
            A.id("calc"),
            A.method_expr(
              "calc",
              A.ids("n"),
              A.block({
                A.let("x", A.bin("*", A.id("n"), A.num(2))),
                A.ret(A.id("x")),
              })
            )
          ),
        })
      ),
    })
  end)

  it("method shorthand: multiple methods", function()
    assert_parse_ok("let o = { a() {}, b(x) {} };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("a"), A.method_expr("a", {}, A.block({}))),
          A.prop(A.id("b"), A.method_expr("b", A.ids("x"), A.block({}))),
        })
      ),
    })
  end)

  it("method shorthand: mixed with regular properties", function()
    assert_parse_ok("let o = { x: 1, foo() { return 2; }, y: 3 };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("x"), A.num(1)),
          A.prop(
            A.id("foo"),
            A.method_expr(
              "foo",
              {},
              A.block({
                A.ret(A.num(2)),
              })
            )
          ),
          A.prop(A.id("y"), A.num(3)),
        })
      ),
    })
  end)

  it("method shorthand: trailing comma", function()
    assert_parse_ok("let o = { foo() {}, };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("foo"), A.method_expr("foo", {}, A.block({}))),
        })
      ),
    })
  end)

  it("method shorthand: method with arrow function value", function()
    assert_parse_ok("let o = { a: 1, go(x) { return x; } };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("a"), A.num(1)),
          A.prop(
            A.id("go"),
            A.method_expr(
              "go",
              A.ids("x"),
              A.block({
                A.ret(A.id("x")),
              })
            )
          ),
        })
      ),
    })
  end)
end)

describe("Shorthand properties: { x } means { x: x }", function()
  it("shorthand property: single", function()
    assert_parse_ok("let o = { x };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("x"), A.id("x"), true),
        })
      ),
    })
  end)

  it("shorthand property: multiple", function()
    assert_parse_ok("let o = { x, y };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("x"), A.id("x"), true),
          A.prop(A.id("y"), A.id("y"), true),
        })
      ),
    })
  end)

  it("shorthand property: mixed with regular", function()
    assert_parse_ok("let o = { a: 1, b, c: 3 };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("a"), A.num(1)),
          A.prop(A.id("b"), A.id("b"), true),
          A.prop(A.id("c"), A.num(3)),
        })
      ),
    })
  end)

  it("shorthand property: trailing comma", function()
    assert_parse_ok("let o = { x, };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("x"), A.id("x"), true),
        })
      ),
    })
  end)

  it("shorthand property: mixed with method shorthand", function()
    assert_parse_ok("let o = { x, foo() {} };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("x"), A.id("x"), true),
          A.prop(A.id("foo"), A.method_expr("foo", {}, A.block({}))),
        })
      ),
    })
  end)

  it("shorthand property: all three forms combined", function()
    assert_parse_ok("let o = { a: 1, b, c() { return 3; } };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("a"), A.num(1)),
          A.prop(A.id("b"), A.id("b"), true),
          A.prop(
            A.id("c"),
            A.method_expr(
              "c",
              {},
              A.block({
                A.ret(A.num(3)),
              })
            )
          ),
        })
      ),
    })
  end)
end)

describe("Negative cases — method shorthand", function()
  it("method shorthand fails: string key with parens", function()
    assert_parse_fail('let o = {"foo"() {}};', nil)
  end)

  it("method shorthand fails: missing body", function()
    assert_parse_fail("let o = { foo() };", nil)
  end)

  it("method shorthand fails: missing closing paren", function()
    assert_parse_fail("let o = { foo( { };", nil)
  end)
end)

describe("Negative cases — shorthand properties", function()
  it("shorthand property fails: string key without colon", function()
    assert_parse_fail('let o = {"x"};', nil)
  end)
end)

describe("Negative cases — existing regression", function()
  it("regular key:value still works: identifier keys", function()
    assert_parse_ok("let o = {a: 1, b: 2};", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("a"), A.num(1)),
          A.prop(A.id("b"), A.num(2)),
        })
      ),
    })
  end)

  it("regular key:value still works: string keys", function()
    assert_parse_ok('let o = {"key": 1};', {
      A.let(
        "o",
        A.obj({
          A.prop(A.str("key"), A.num(1)),
        })
      ),
    })
  end)

  it("empty object still works", function()
    assert_parse_ok("let o = {};", {
      A.let("o", A.obj({})),
    })
  end)

  it("key:value with function expression still works", function()
    assert_parse_ok("let o = { a: function(x) { return x; } };", {
      A.let(
        "o",
        A.obj({
          A.prop(
            A.id("a"),
            A.func_expr(
              A.ids("x"),
              A.block({
                A.ret(A.id("x")),
              })
            )
          ),
        })
      ),
    })
  end)
end)

describe("Keywords as object literal keys (IdentifierName vs Identifier)", function()
  it("keyword 'of' as object key", function()
    assert_parse_ok("let o = { of: 1 };", {
      A.let("o", A.obj({ A.prop(A.id("of"), A.num(1)) })),
    })
  end)

  it("keyword 'in' as object key", function()
    assert_parse_ok("let o = { in: 2 };", {
      A.let("o", A.obj({ A.prop(A.id("in"), A.num(2)) })),
    })
  end)

  it("keyword 'return' as object key", function()
    assert_parse_ok("let o = { return: 3 };", {
      A.let("o", A.obj({ A.prop(A.id("return"), A.num(3)) })),
    })
  end)

  it("keyword 'throw' as object key", function()
    assert_parse_ok("let o = { throw: 4 };", {
      A.let("o", A.obj({ A.prop(A.id("throw"), A.num(4)) })),
    })
  end)

  it("keyword 'delete' as object key", function()
    assert_parse_ok("let o = { delete: 5 };", {
      A.let("o", A.obj({ A.prop(A.id("delete"), A.num(5)) })),
    })
  end)

  it("keyword 'typeof' as object key", function()
    assert_parse_ok("let o = { typeof: 6 };", {
      A.let("o", A.obj({ A.prop(A.id("typeof"), A.num(6)) })),
    })
  end)

  it("keyword 'new' as object key", function()
    assert_parse_ok("let o = { new: 7 };", {
      A.let("o", A.obj({ A.prop(A.id("new"), A.num(7)) })),
    })
  end)

  it("keyword 'class' as object key", function()
    assert_parse_ok("let o = { class: 8 };", {
      A.let("o", A.obj({ A.prop(A.id("class"), A.num(8)) })),
    })
  end)

  it("keyword 'function' as object key", function()
    assert_parse_ok("let o = { function: 9 };", {
      A.let("o", A.obj({ A.prop(A.id("function"), A.num(9)) })),
    })
  end)

  it("boolean 'true' as object key (#593)", function()
    assert_parse_ok("let o = { true: 1 };", {
      A.let("o", A.obj({ A.prop(A.id("true"), A.num(1)) })),
    })
  end)

  it("boolean 'false' as object key (#593)", function()
    assert_parse_ok("let o = { false: 0 };", {
      A.let("o", A.obj({ A.prop(A.id("false"), A.num(0)) })),
    })
  end)

  it("both true and false as object keys (#593)", function()
    assert_parse_ok("let o = { true: 1, false: 0 };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("true"), A.num(1)),
          A.prop(A.id("false"), A.num(0)),
        })
      ),
    })
  end)
end)

describe(
  "UNICODE ESCAPE SEQUENCES IN PROPERTY NAMES ECMA-262: PropertyName uses IdentifierName (not Identifier), so escaped reserved words are valid property names: { \\u0069n: 42 } → obj['in']",
  function()
    it("escaped 'in' as property name: { \\u0069n: 42 }", function()
      assert_parse_ok("let o = { \\u0069n: 42 };", {
        A.let("o", A.obj({ A.prop(A.id("in"), A.num(42)) })),
      })
    end)

    it("escaped 'instanceof' as method name", function()
      assert_parse_ok("let o = { \\u0069nstanceof() { return 42; } };", {
        A.let(
          "o",
          A.obj({
            A.prop(
              A.id("instanceof"),
              A.method_expr("instanceof", {}, A.block({ A.ret(A.num(42)) }))
            ),
          })
        ),
      })
    end)

    it("fully escaped 'in' with \\u{...} syntax as property name", function()
      assert_parse_ok("let o = { \\u{69}\\u{6e}: 42 };", {
        A.let("o", A.obj({ A.prop(A.id("in"), A.num(42)) })),
      })
    end)

    it("object shorthand with escaped \\u0069f is SyntaxError (#757)", function()
      assert_parse_fail("x = {\\u0069f};", "escaped")
    end)

    it("object shorthand with escaped \\u0064ebugger is SyntaxError (#757)", function()
      assert_parse_fail("x = {\\u0064ebugger};", "escaped")
    end)

    it("object shorthand with escaped non-keyword \\u0066oo is ok (#757)", function()
      assert_parse_ok("let foo = 1; let o = {\\u0066oo};", {
        A.let("foo", A.num(1)),
        A.let("o", A.obj({ A.prop(A.id("foo"), A.id("foo"), true) })),
      })
    end)
  end
)

describe("Duplicate __proto__ data property (B.3.1) (#761)", function()
  it("duplicate __proto__ data property is SyntaxError (#761)", function()
    assert_parse_fail("({ __proto__: null, __proto__: null })", "__proto__")
  end)

  it("duplicate __proto__ with string key is SyntaxError (#761)", function()
    assert_parse_fail('({ __proto__: null, "__proto__": null })', "__proto__")
  end)

  it("single __proto__ data property is OK (#761)", function()
    assert_parse_ok("let o = { __proto__: null };", {
      A.let("o", A.obj({ A.prop(A.id("__proto__"), A.null()) })),
    })
  end)

  it("__proto__ data + method is OK (#761)", function()
    assert_parse_ok("let o = { __proto__: null, __proto__() {} };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("__proto__"), A.null()),
          A.prop(A.id("__proto__"), A.method_expr("__proto__", {}, A.block({}))),
        })
      ),
    })
  end)

  it("__proto__ methods only, no data props, is OK (#761)", function()
    assert_parse_ok("let o = { __proto__() {}, __proto__() {} };", {
      A.let(
        "o",
        A.obj({
          A.prop(A.id("__proto__"), A.method_expr("__proto__", {}, A.block({}))),
          A.prop(A.id("__proto__"), A.method_expr("__proto__", {}, A.block({}))),
        })
      ),
    })
  end)

  it("__proto__ data + shorthand is OK (#761)", function()
    assert_parse_ok("var __proto__ = 1; let o = { __proto__: null, __proto__ };", {
      A.var_decl("var", { A.declarator(A.id("__proto__"), A.num(1)) }),
      A.let(
        "o",
        A.obj({
          A.prop(A.id("__proto__"), A.null()),
          A.prop(A.id("__proto__"), A.id("__proto__"), true),
        })
      ),
    })
  end)
end)

describe("Strict-mode reserved word shorthand properties (13.1) (#761)", function()
  it("strict mode: implements shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ implements })', "strict mode reserved word")
  end)

  it("strict mode: interface shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ interface })', "strict mode reserved word")
  end)

  it("strict mode: package shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ package })', "strict mode reserved word")
  end)

  it("strict mode: private shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ private })', "strict mode reserved word")
  end)

  it("strict mode: protected shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ protected })', "strict mode reserved word")
  end)

  it("strict mode: public shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ public })', "strict mode reserved word")
  end)

  it("strict mode: static shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ static })', "strict mode reserved word")
  end)

  it("strict mode: let shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ let })', nil)
  end)

  it("strict mode: yield shorthand is SyntaxError (#761)", function()
    assert_parse_fail('"use strict"; ({ yield })', "strict mode reserved word")
  end)

  it("sloppy mode: implements shorthand is OK (#761)", function()
    assert_parse_ok("let implements = 1; let o = { implements };", {
      A.let("implements", A.num(1)),
      A.let("o", A.obj({ A.prop(A.id("implements"), A.id("implements"), true) })),
    })
  end)

  it("strict mode: implements as key:value is OK (#761)", function()
    assert_parse_ok('"use strict"; let o = { implements: 1 };', {
      A.expr_stmt(A.str("use strict")),
      A.let("o", A.obj({ A.prop(A.id("implements"), A.num(1)) })),
    })
  end)

  it("strict mode: implements as method name is OK (#761)", function()
    assert_parse_ok('"use strict"; let o = { implements() {} };', {
      A.expr_stmt(A.str("use strict")),
      A.let(
        "o",
        A.obj({
          A.prop(A.id("implements"), A.method_expr("implements", {}, A.block({}))),
        })
      ),
    })
  end)

  it("break as shorthand is SyntaxError even in sloppy mode (#761)", function()
    assert_parse_fail("({ break })", nil)
  end)

  it("for as shorthand is SyntaxError even in sloppy mode (#761)", function()
    assert_parse_fail("({ for })", nil)
  end)
end)

describe("Computed property keys (#866)", function()
  it("computed key with string expression in object literal", function()
    assert_parse_ok('let o = { ["x"]: 1 };', {
      A.let("o", A.obj({ A.prop_c(A.str("x"), A.num(1)) })),
    })
  end)

  it("computed key with binary expression in object literal", function()
    assert_parse_ok('let o = { ["x" + "y"]: 99 };', {
      A.let("o", A.obj({ A.prop_c(A.bin("+", A.str("x"), A.str("y")), A.num(99)) })),
    })
  end)

  it("computed key with number expression in object literal", function()
    assert_parse_ok("let o = { [1 + 2]: 10 };", {
      A.let("o", A.obj({ A.prop_c(A.bin("+", A.num(1), A.num(2)), A.num(10)) })),
    })
  end)

  it("computed key with identifier expression in object literal", function()
    assert_parse_ok("let key = 'k'; let o = { [key]: 42 };", {
      A.let("key", A.str("k")),
      A.let("o", A.obj({ A.prop_c(A.id("key"), A.num(42)) })),
    })
  end)

  it("multiple computed keys in object literal", function()
    assert_parse_ok('let o = { ["a"]: 1, ["b"]: 2 };', {
      A.let("o", A.obj({ A.prop_c(A.str("a"), A.num(1)), A.prop_c(A.str("b"), A.num(2)) })),
    })
  end)

  it("mixed computed and regular keys in object literal", function()
    assert_parse_ok('let o = { x: 1, ["y"]: 2 };', {
      A.let("o", A.obj({ A.prop(A.id("x"), A.num(1)), A.prop_c(A.str("y"), A.num(2)) })),
    })
  end)

  it("computed shorthand without colon is parse error", function()
    assert_parse_fail("({ ['x'] })", "Expected ':', '(', ',', or '}' after property key")
  end)

  it("computed key with expression shorthand without colon is parse error", function()
    assert_parse_fail("({ [a + b] })", "Expected ':', '(', ',', or '}' after property key")
  end)
end)

describe("Numeric literal property keys", function()
  it("object literal with numeric key {1: 'one'}", function()
    assert_parse_ok('var o = {1: "one"};', {
      A.var_decl("var", {
        A.declarator(
          A.id("o"),
          A.obj({
            A.prop(A.id("1"), A.str("one")),
          })
        ),
      }),
    })
  end)

  it("object literal with numeric key 0", function()
    assert_parse_ok("var o = {0: false};", {
      A.var_decl("var", {
        A.declarator(
          A.id("o"),
          A.obj({
            A.prop(A.id("0"), A.bool(false)),
          })
        ),
      }),
    })
  end)

  it("object literal with multiple numeric keys", function()
    assert_parse_ok('var o = {0: "a", 1: "b", 2: "c"};', {
      A.var_decl("var", {
        A.declarator(
          A.id("o"),
          A.obj({
            A.prop(A.id("0"), A.str("a")),
            A.prop(A.id("1"), A.str("b")),
            A.prop(A.id("2"), A.str("c")),
          })
        ),
      }),
    })
  end)

  it("object literal with numeric method shorthand", function()
    assert_parse_ok("let o = {1() { return 'x'; }};", {
      A.let(
        "o",
        A.obj({
          A.prop(
            A.id("1"),
            A.method_expr(
              "1",
              {},
              A.block({
                A.ret(A.str("x")),
              })
            )
          ),
        })
      ),
    })
  end)

  it("numeric shorthand property without colon is parse error", function()
    assert_parse_fail("var o = {1};", "Expected ':'")
  end)

  it("dot access with number is parse error", function()
    assert_parse_fail("obj.1", "Expected property name")
  end)
end)
