local P = require("test.helpers.parser")
local A = require("test.helpers.ast")
local ast = require("ljs.ast")
local assert_parse_ok = P.assert_parse_ok
local assert_parse_fail = P.assert_parse_fail

local function obj_pattern(props)
  return { type = ast.TYPE_OBJECT_PATTERN, properties = props }
end

local function arr_pattern(elements)
  return { type = ast.TYPE_ARRAY_PATTERN, elements = elements }
end

local function rest(arg)
  return { type = ast.TYPE_REST_ELEMENT, argument = arg }
end

local function assign_pat(left, right)
  return { type = ast.TYPE_ASSIGNMENT_PATTERN, left = left, right = right }
end

local function prop(key, value, shorthand, computed)
  return {
    type = ast.TYPE_PROPERTY,
    key = key,
    value = value,
    computed = computed or false,
    shorthand = shorthand or false,
  }
end

it("parse array destructuring: let [a, b] = [1, 2]", function()
  assert_parse_ok("let [a, b] = [1, 2];", {
    A.var_decl("let", {
      A.declarator(arr_pattern({ A.id("a"), A.id("b") }), A.arr({ A.num(1), A.num(2) })),
    }),
  })
end)

it("parse object destructuring: let {x, y} = obj", function()
  assert_parse_ok("let {x, y} = obj;", {
    A.var_decl("let", {
      A.declarator(
        obj_pattern({
          prop(A.id("x"), A.id("x"), true),
          prop(A.id("y"), A.id("y"), true),
        }),
        A.id("obj")
      ),
    }),
  })
end)

it("parse object rename: let {x: y} = obj", function()
  assert_parse_ok("let {x: y} = obj;", {
    A.var_decl("let", {
      A.declarator(
        obj_pattern({
          prop(A.id("x"), A.id("y"), false),
        }),
        A.id("obj")
      ),
    }),
  })
end)

it("parse default value in object pattern: let {x = 10} = obj", function()
  assert_parse_ok("let {x = 10} = obj;", {
    A.var_decl("let", {
      A.declarator(
        obj_pattern({
          prop(A.id("x"), assign_pat(A.id("x"), A.num(10)), true),
        }),
        A.id("obj")
      ),
    }),
  })
end)

it("parse default value in array pattern: let [a = 5] = arr", function()
  assert_parse_ok("let [a = 5] = arr;", {
    A.var_decl("let", {
      A.declarator(
        arr_pattern({
          assign_pat(A.id("a"), A.num(5)),
        }),
        A.id("arr")
      ),
    }),
  })
end)

it("parse rest in array pattern: let [a, ...rest] = arr", function()
  assert_parse_ok("let [a, ...rest] = arr;", {
    A.var_decl("let", {
      A.declarator(
        arr_pattern({
          A.id("a"),
          rest(A.id("rest")),
        }),
        A.id("arr")
      ),
    }),
  })
end)

it("parse hole in array pattern: let [, b] = arr", function()
  assert_parse_ok("let [, b] = arr;", {
    A.var_decl("let", {
      A.declarator(arr_pattern({ nil, A.id("b") }), A.id("arr")),
    }),
  })
end)

it("parse nested destructuring: let {a: {b}} = obj", function()
  assert_parse_ok("let {a: {b}} = obj;", {
    A.var_decl("let", {
      A.declarator(
        obj_pattern({
          prop(
            A.id("a"),
            obj_pattern({
              prop(A.id("b"), A.id("b"), true),
            }),
            false
          ),
        }),
        A.id("obj")
      ),
    }),
  })
end)

it("parse nested array in object: let {a: [b]} = obj", function()
  assert_parse_ok("let {a: [b]} = obj;", {
    A.var_decl("let", {
      A.declarator(
        obj_pattern({
          prop(A.id("a"), arr_pattern({ A.id("b") }), false),
        }),
        A.id("obj")
      ),
    }),
  })
end)

it("parse rest in object pattern: let {x, ...rest} = obj", function()
  assert_parse_ok("let {x, ...rest} = obj;", {
    A.var_decl("let", {
      A.declarator(
        obj_pattern({
          prop(A.id("x"), A.id("x"), true),
          rest(A.id("rest")),
        }),
        A.id("obj")
      ),
    }),
  })
end)

it("object destructuring without initializer is a parse error (#175)", function()
  assert_parse_fail("let {x, y};", "Missing initializer")
end)

it("array destructuring without initializer is a parse error (#175)", function()
  assert_parse_fail("var [a, b];", "Missing initializer")
end)

it("bare array destructuring assignment: [a, b] = [1, 2] (#181)", function()
  assert_parse_ok("let a, b; [a, b] = [1, 2];", {
    A.var_decl("let", { A.declarator(A.id("a")), A.declarator(A.id("b")) }),
    A.expr_stmt(A.bin("=", arr_pattern({ A.id("a"), A.id("b") }), A.arr({ A.num(1), A.num(2) }))),
  })
end)

it("bare array destructuring with holes: [a, , b] = [1, 2, 3] (#181)", function()
  assert_parse_ok("let a, b; [a, , b] = [1, 2, 3];", {
    A.var_decl("let", { A.declarator(A.id("a")), A.declarator(A.id("b")) }),
    A.expr_stmt(
      A.bin(
        "=",
        arr_pattern({ A.id("a"), nil, A.id("b") }),
        A.arr({ A.num(1), A.num(2), A.num(3) })
      )
    ),
  })
end)

it("function expression with array destructuring param (#182)", function()
  assert_parse_ok("(function([a, b]) {})([1, 2]);", {
    A.expr_stmt(
      A.call(
        A.func_expr({ arr_pattern({ A.id("a"), A.id("b") }) }, A.block({})),
        { A.arr({ A.num(1), A.num(2) }) }
      )
    ),
  })
end)

it("function expression with array destructuring param and hole (#182)", function()
  assert_parse_ok("(function([, b]) {})([10, 20]);", {
    A.expr_stmt(
      A.call(
        A.func_expr({ arr_pattern({ nil, A.id("b") }) }, A.block({})),
        { A.arr({ A.num(10), A.num(20) }) }
      )
    ),
  })
end)

it("arrow function with array destructuring param (#182)", function()
  assert_parse_ok("(([a, b]) => a)([1, 2]);", {
    A.expr_stmt(
      A.call(
        A.arrow({ arr_pattern({ A.id("a"), A.id("b") }) }, A.block({ A.ret(A.id("a")) })),
        { A.arr({ A.num(1), A.num(2) }) }
      )
    ),
  })
end)

it("function expression with object destructuring param (#182)", function()
  assert_parse_ok("(function({x, y}) {})({x: 1, y: 2});", {
    A.expr_stmt(
      A.call(
        A.func_expr(
          { obj_pattern({ prop(A.id("x"), A.id("x"), true), prop(A.id("y"), A.id("y"), true) }) },
          A.block({})
        ),
        { A.obj({ A.prop(A.id("x"), A.num(1)), A.prop(A.id("y"), A.num(2)) }) }
      )
    ),
  })
end)

it("bare object destructuring assignment: ({x, y} = obj) (#181)", function()
  assert_parse_ok("let x, y; ({x, y} = {x: 1, y: 2});", {
    A.var_decl("let", { A.declarator(A.id("x")), A.declarator(A.id("y")) }),
    A.expr_stmt(A.bin(
      "=",
      obj_pattern({
        prop(A.id("x"), A.id("x"), true),
        prop(A.id("y"), A.id("y"), true),
      }),
      A.obj({ A.prop(A.id("x"), A.num(1)), A.prop(A.id("y"), A.num(2)) })
    )),
  })
end)

describe("Rest element must be in final position (#716)", function()
  it("rest element not last in array pattern: var [...x, y] (#716)", function()
    assert_parse_fail("var [...x, y] = [1, 2];", "Rest")
  end)

  it("rest element not last in array pattern: var [a, ...x, y] (#716)", function()
    assert_parse_fail("var [a, ...x, y] = [1, 2, 3];", "Rest")
  end)

  it("rest element not last in coerced array pattern: [...x, y] = (#716)", function()
    assert_parse_fail("let x, y; [...x, y] = [1, 2];", "Rest")
  end)

  it("hole after rest in coerced array pattern: [...a, ,] = (#724)", function()
    assert_parse_fail("let a; [...a, ,] = [1, 2, 3];", "Rest")
  end)

  it("rest property not last in object pattern: var { ...x, y } (#716)", function()
    assert_parse_fail("var { ...x, y } = {};", "Rest")
  end)

  it("rest property not last in object pattern: var { a, ...x, y } (#716)", function()
    assert_parse_fail("var { a, ...x, y } = {};", "Rest")
  end)
end)

describe(
  "ESCAPED RESERVED WORDS AS BINDING IDENTIFIERS (#717) ECMA-262 13.1: Identifier : IdentifierName but not ReservedWord The StringValue of IdentifierName normalizes Unicode escape sequences, so escaped reserved words cannot be used as binding identifiers.",
  function()
    it("escaped \\u0069f as shorthand binding identifier is SyntaxError (#717)", function()
      assert_parse_fail("var {\\u0069f} = {};", "escaped")
    end)

    it(
      "fully escaped \\u0069\\u0066 as shorthand binding identifier is SyntaxError (#717)",
      function()
        assert_parse_fail("var {\\u0069\\u0066} = {};", "escaped")
      end
    )

    it(
      "escaped \\u0069f with default as shorthand binding identifier is SyntaxError (#717)",
      function()
        assert_parse_fail("var {\\u0069f = 1} = {};", "escaped")
      end
    )

    it("escaped reserved word as property name with colon is ok (#717)", function()
      assert_parse_ok("var {\\u0069f: x} = {if: 1};", {
        A.var_decl("var", {
          A.declarator(
            obj_pattern({ prop(A.id("if"), A.id("x"), false) }),
            A.obj({ A.prop(A.id("if"), A.num(1)) })
          ),
        }),
      })
    end)

    it("escaped reserved word in nested shorthand destructuring is SyntaxError (#717)", function()
      assert_parse_fail("var {a: {\\u0069f}} = {};", "escaped")
    end)

    it("assignment destructuring with escaped \\u0069f shorthand is SyntaxError (#757)", function()
      assert_parse_fail("({\\u0069f} = {});", "escaped")
    end)

    it(
      "assignment destructuring with escaped \\u0064ebugger shorthand is SyntaxError (#757)",
      function()
        assert_parse_fail("({\\u0064ebugger} = {});", "escaped")
      end
    )

    it(
      "assignment destructuring with escaped \\u0065num shorthand is SyntaxError (#757)",
      function()
        assert_parse_fail("({\\u0065num} = {});", "escaped")
      end
    )
  end
)

describe("Double rest validation (#760)", function()
  it("double rest in array pattern is parse error", function()
    assert_parse_fail("var [...x, ...y] = [];", "Rest element must be last")
  end)

  it("double rest in object pattern is parse error", function()
    assert_parse_fail("var {...x, ...y} = {};", "Rest element must be last")
  end)

  it("double rest in assignment array is parse error", function()
    assert_parse_fail("[...x, ...y] = [];", "Unexpected token")
  end)

  it("object rest with binding pattern is parse error", function()
    assert_parse_fail("var {...{x, y}} = {x: 1, y: 2};")
  end)

  it("object rest with array binding pattern is parse error", function()
    assert_parse_fail("var {...[a]} = {};")
  end)
end)

describe("Computed property destructuring (#866)", function()
  it("computed property in object pattern declaration", function()
    assert_parse_ok('let {["x"]: y} = {x: 1};', {
      A.var_decl("let", {
        A.declarator(
          obj_pattern({ prop(A.str("x"), A.id("y"), false, true) }),
          A.obj({ A.prop(A.id("x"), A.num(1)) })
        ),
      }),
    })
  end)

  it("computed property with expression key in assignment context", function()
    assert_parse_ok("let z; ({ ['x' + 'y']: z } = { xy: 99 });", {
      A.var_decl("let", { A.declarator(A.id("z")) }),
      A.expr_stmt(
        A.bin(
          "=",
          obj_pattern({ prop(A.bin("+", A.str("x"), A.str("y")), A.id("z"), false, true) }),
          A.obj({ A.prop(A.id("xy"), A.num(99)) })
        )
      ),
    })
  end)

  it("nested computed property in assignment context", function()
    assert_parse_ok("let x, y; ({ a: { ['b']: x }, ['c']: y } = {});", {
      A.var_decl("let", { A.declarator(A.id("x")), A.declarator(A.id("y")) }),
      A.expr_stmt(A.bin(
        "=",
        obj_pattern({
          prop(A.id("a"), obj_pattern({ prop(A.str("b"), A.id("x"), false, true) }), false),
          prop(A.str("c"), A.id("y"), false, true),
        }),
        A.obj({})
      )),
    })
  end)

  it("computed property without colon in object pattern is parse error", function()
    assert_parse_fail("let {['x']} = obj;", "Expected ':' after computed property")
  end)

  it("computed property without colon in assignment object pattern is parse error", function()
    assert_parse_fail("({[a]}) = {};", "Expected ':', '(', ',', or '}' after property key")
  end)
end)

describe("Rest parameters with binding patterns (#867)", function()
  it("function declaration: ...rest with array pattern", function()
    assert_parse_ok("function f(...[a, b]) {}", {
      A.func("f", {
        rest(arr_pattern({ A.id("a"), A.id("b") })),
      }, A.block({})),
    })
  end)

  it("function declaration: ...rest with object pattern", function()
    assert_parse_ok("function f(...{a, b}) {}", {
      A.func("f", {
        rest(obj_pattern({
          prop(A.id("a"), A.id("a"), true),
          prop(A.id("b"), A.id("b"), true),
        })),
      }, A.block({})),
    })
  end)

  it("arrow function: ...rest with array pattern", function()
    assert_parse_ok("(...[a, b]) => a + b;", {
      A.expr_stmt(A.arrow({
        rest(arr_pattern({ A.id("a"), A.id("b") })),
      }, A.block({ A.ret(A.bin("+", A.id("a"), A.id("b"))) }))),
    })
  end)

  it("rest with binding pattern cannot have default initializer", function()
    assert_parse_fail("function f(...[a, b] = [1, 2]) {}", "Expected ), got =")
  end)
end)

describe("Rest with member expression targets in assignment (#890)", function()
  it("object rest with dot member expression", function()
    assert_parse_ok("var t; ({...t.rest} = {a: 1});", {
      A.var_decl("var", { A.declarator(A.id("t")) }),
      A.expr_stmt(
        A.bin(
          "=",
          obj_pattern({ rest(A.member(A.id("t"), A.id("rest"))) }),
          A.obj({ A.prop(A.id("a"), A.num(1)) })
        )
      ),
    })
  end)

  it("array rest with computed member expression", function()
    assert_parse_ok("var a; [...a[0]] = [1, 2];", {
      A.var_decl("var", { A.declarator(A.id("a")) }),
      A.expr_stmt(
        A.bin(
          "=",
          arr_pattern({ rest(A.member_c(A.id("a"), A.num(0))) }),
          A.arr({ A.num(1), A.num(2) })
        )
      ),
    })
  end)
end)

describe("Numeric literal keys in destructuring", function()
  it("object destructuring with numeric key {0: v}", function()
    assert_parse_ok("let {0: v} = arr;", {
      A.var_decl("let", {
        A.declarator(obj_pattern({ prop(A.id("0"), A.id("v"), false) }), A.id("arr")),
      }),
    })
  end)

  it("object destructuring with multiple numeric keys", function()
    assert_parse_ok("let {0: v, 1: w} = arr;", {
      A.var_decl("let", {
        A.declarator(
          obj_pattern({
            prop(A.id("0"), A.id("v"), false),
            prop(A.id("1"), A.id("w"), false),
          }),
          A.id("arr")
        ),
      }),
    })
  end)

  it("object destructuring with numeric key and default", function()
    assert_parse_ok('let {0: v = "default"} = arr;', {
      A.var_decl("let", {
        A.declarator(
          obj_pattern({
            prop(A.id("0"), assign_pat(A.id("v"), A.str("default")), false),
          }),
          A.id("arr")
        ),
      }),
    })
  end)

  it("shorthand binding with numeric key without colon is parse error", function()
    assert_parse_fail("let {0} = arr;", "Expected ':'")
  end)
end)

describe("Nested destructuring with defaults (#1005)", function()
  it("parses nested array element default in binding context: let [[a] = x] = []", function()
    assert_parse_ok("let [[a] = x] = [];", {
      A.var_decl("let", {
        A.declarator(
          arr_pattern({
            assign_pat(arr_pattern({ A.id("a") }), A.id("x")),
          }),
          A.arr({})
        ),
      }),
    })
  end)

  it("parses nested array pattern default in arrow param: ([[a, b] = [4, 5, 6]]) => a", function()
    assert_parse_ok("var f = ([[a, b] = [4, 5, 6]]) => a;", {
      A.var_decl("var", {
        A.declarator(
          A.id("f"),
          A.arrow({
            arr_pattern({
              assign_pat(
                arr_pattern({ A.id("a"), A.id("b") }),
                A.arr({ A.num(4), A.num(5), A.num(6) })
              ),
            }),
          }, A.block({ A.ret(A.id("a")) }))
        ),
      }),
    })
  end)

  it("parses nested object property value default in binding: let {a: {b} = c} = {}", function()
    assert_parse_ok("let {a: {b} = c} = {};", {
      A.var_decl("let", {
        A.declarator(
          obj_pattern({
            prop(
              A.id("a"),
              assign_pat(obj_pattern({ prop(A.id("b"), A.id("b"), true) }), A.id("c")),
              false
            ),
          }),
          A.obj({})
        ),
      }),
    })
  end)

  it("parses nested object property value default in arrow param: ({a: {b} = c}) => b", function()
    assert_parse_ok("var f = ({a: {b} = c}) => b;", {
      A.var_decl("var", {
        A.declarator(
          A.id("f"),
          A.arrow({
            obj_pattern({
              prop(
                A.id("a"),
                assign_pat(obj_pattern({ prop(A.id("b"), A.id("b"), true) }), A.id("c")),
                false
              ),
            }),
          }, A.block({ A.ret(A.id("b")) }))
        ),
      }),
    })
  end)

  it("parses nested array default inside object property: let {a: [b] = d} = {}", function()
    assert_parse_ok("let {a: [b] = d} = {};", {
      A.var_decl("let", {
        A.declarator(
          obj_pattern({
            prop(A.id("a"), assign_pat(arr_pattern({ A.id("b") }), A.id("d")), false),
          }),
          A.obj({})
        ),
      }),
    })
  end)

  it("parses deeply nested (3 levels) pattern with default: let {a: [{b} = x]} = y", function()
    assert_parse_ok("let {a: [{b} = x]} = y;", {
      A.var_decl("let", {
        A.declarator(
          obj_pattern({
            prop(
              A.id("a"),
              arr_pattern({
                assign_pat(obj_pattern({ prop(A.id("b"), A.id("b"), true) }), A.id("x")),
              }),
              false
            ),
          }),
          A.id("y")
        ),
      }),
    })
  end)

  it(
    "parses object pattern default element inside array pattern in arrow: ([{a} = {a: 1}]) => a",
    function()
      assert_parse_ok("var f = ([{a} = {a: 1}]) => a;", {
        A.var_decl("var", {
          A.declarator(
            A.id("f"),
            A.arrow({
              arr_pattern({
                assign_pat(
                  obj_pattern({ prop(A.id("a"), A.id("a"), true) }),
                  A.obj({ A.prop(A.id("a"), A.num(1)) })
                ),
              }),
            }, A.block({ A.ret(A.id("a")) }))
          ),
        }),
      })
    end
  )

  it("regression: existing nested pattern without default still parses", function()
    assert_parse_ok("let {a: {b}} = obj;", {
      A.var_decl("let", {
        A.declarator(
          obj_pattern({
            prop(A.id("a"), obj_pattern({ prop(A.id("b"), A.id("b"), true) }), false),
          }),
          A.id("obj")
        ),
      }),
    })
  end)

  it("regression: identifier default in array pattern still parses: let [a = 1] = []", function()
    assert_parse_ok("let [a = 1] = [];", {
      A.var_decl("let", {
        A.declarator(arr_pattern({ assign_pat(A.id("a"), A.num(1)) }), A.arr({})),
      }),
    })
  end)

  it("regression: top-level param default still parses: var f = ([x = 1] = []) => x", function()
    assert_parse_ok("var f = ([x = 1] = []) => x;", {
      A.var_decl("var", {
        A.declarator(
          A.id("f"),
          A.arrow({
            assign_pat(arr_pattern({ assign_pat(A.id("x"), A.num(1)) }), A.arr({})),
          }, A.block({ A.ret(A.id("x")) }))
        ),
      }),
    })
  end)
end)
