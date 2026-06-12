describe("Strict Mode tests", function()
  ---@diagnostic disable: need-check-nil
  local parser = require("ljs.parser")

  it("strict: non-strict by default", function()
    local ast = parser.parse("let x = 1;")
    assert.are.equal(false, ast.strict)
  end)

  it("strict: directive prologue with double quotes", function()
    local ast = parser.parse('"use strict"; let x = 1;')
    assert.are.equal(true, ast.strict)
  end)

  it("strict: directive prologue with single quotes", function()
    local ast = parser.parse("'use strict'; let x = 1;")
    assert.are.equal(true, ast.strict)
  end)

  it("strict: directive after non-directive statement is ignored", function()
    local ast = parser.parse('42; "use strict";')
    assert.are.equal(false, ast.strict)
  end)

  it("strict: multiple use strict directives", function()
    local ast = parser.parse('"use strict"; "use strict";')
    assert.are.equal(true, ast.strict)
  end)

  it("strict: function with use strict directive", function()
    local ast = parser.parse('function f() { "use strict"; }')
    local fn = ast.body[1]
    assert.are.equal("FunctionDeclaration", fn.type)
    assert.are.equal(true, fn.strict)
  end)

  it("strict: function inherits strict from program", function()
    local ast = parser.parse('"use strict"; function f() {}')
    local fn = ast.body[2]
    assert.are.equal("FunctionDeclaration", fn.type)
    assert.are.equal(true, fn.strict)
  end)

  it("strict: function in sloppy context is not strict", function()
    local ast = parser.parse("function f() {}")
    local fn = ast.body[1]
    assert.are.equal("FunctionDeclaration", fn.type)
    assert.are.equal(false, fn.strict)
  end)

  it("strict: nested function inherits strict from parent function", function()
    local ast = parser.parse('function outer() { "use strict"; function inner() {} }')
    local outer = ast.body[1]
    assert.are.equal(true, outer.strict)
    local inner = outer.body.body[2]
    assert.are.equal("FunctionDeclaration", inner.type)
    assert.are.equal(true, inner.strict)
  end)

  it("strict: function expression with use strict", function()
    local ast = parser.parse('let f = function() { "use strict"; };')
    local fn = ast.body[1].declarations[1].init
    assert.are.equal("FunctionExpression", fn.type)
    assert.are.equal(true, fn.strict)
  end)

  it("strict: function expression inherits strict", function()
    local ast = parser.parse('"use strict"; let f = function() {};')
    local fn = ast.body[2].declarations[1].init
    assert.are.equal("FunctionExpression", fn.type)
    assert.are.equal(true, fn.strict)
  end)

  it("strict: arrow function inherits from program", function()
    local ast = parser.parse('"use strict"; let f = () => 1;')
    local arrow = ast.body[2].declarations[1].init
    assert.are.equal("ArrowFunctionExpression", arrow.type)
    assert.are.equal(true, arrow.strict)
  end)

  it("strict: arrow function non-strict by default", function()
    local ast = parser.parse("let f = () => 1;")
    local arrow = ast.body[1].declarations[1].init
    assert.are.equal("ArrowFunctionExpression", arrow.type)
    assert.are.equal(false, arrow.strict)
  end)

  it("strict: class declaration is always strict", function()
    local ast = parser.parse("class A {}")
    local cls = ast.body[1]
    assert.are.equal("ClassDeclaration", cls.type)
    assert.are.equal(true, cls.strict)
  end)

  it("strict: class expression is always strict", function()
    local ast = parser.parse("let A = class {};")
    local cls = ast.body[1].declarations[1].init
    assert.are.equal("ClassExpression", cls.type)
    assert.are.equal(true, cls.strict)
  end)

  it("strict: method definition in class inherits strict", function()
    local ast = parser.parse("class A { method() {} }")
    local cls = ast.body[1]
    local method = cls.body[1]
    assert.are.equal("MethodDefinition", method.type)
    assert.are.equal(true, method.strict)
  end)

  it("strict: method definition in sloppy context is not strict", function()
    local ast = parser.parse("let obj = { m() {} };")
    local obj = ast.body[1].declarations[1].init
    local method = obj.properties[1]
    assert.are.equal("FunctionExpression", method.value.type)
    assert.are.equal(false, method.value.strict)
  end)

  it("strict: sloppy parent can have strict child", function()
    local ast = parser.parse('function outer() { function inner() { "use strict"; } }')
    local outer = ast.body[1]
    assert.are.equal(false, outer.strict)
    local inner = outer.body.body[1]
    assert.are.equal("FunctionDeclaration", inner.type)
    assert.are.equal(true, inner.strict)
  end)

  it("strict: arrow function with use strict in block body", function()
    local ast = parser.parse('let f = () => { "use strict"; };')
    local arrow = ast.body[1].declarations[1].init
    assert.are.equal("ArrowFunctionExpression", arrow.type)
    assert.are.equal(true, arrow.strict)
  end)

  it("strict: arrow function block body inherits from program", function()
    local ast = parser.parse('"use strict"; let f = () => {};')
    local arrow = ast.body[2].declarations[1].init
    assert.are.equal("ArrowFunctionExpression", arrow.type)
    assert.are.equal(true, arrow.strict)
  end)

  it("strict: arrow function with use strict does not leak to parent", function()
    local ast = parser.parse('let f = () => { "use strict"; }; function g() {}')
    local arrow = ast.body[1].declarations[1].init
    assert.are.equal(true, arrow.strict)
    local fn = ast.body[2]
    assert.are.equal("FunctionDeclaration", fn.type)
    assert.are.equal(false, fn.strict)
  end)

  it("strict: object method shorthand with use strict in body", function()
    local ast = parser.parse('let obj = { m() { "use strict"; } };')
    local obj = ast.body[1].declarations[1].init
    local method = obj.properties[1]
    assert.are.equal("FunctionExpression", method.value.type)
    assert.are.equal(true, method.value.strict)
  end)

  it("strict: object method shorthand inherits from program", function()
    local ast = parser.parse('"use strict"; let obj = { m() {} };')
    local obj = ast.body[2].declarations[1].init
    local method = obj.properties[1]
    assert.are.equal(true, method.value.strict)
  end)

  it("strict: object method shorthand use strict does not leak", function()
    local ast = parser.parse('let obj = { m() { "use strict"; } }; function g() {}')
    local obj = ast.body[1].declarations[1].init
    local method = obj.properties[1]
    assert.are.equal(true, method.value.strict)
    local fn = ast.body[2]
    assert.are.equal("FunctionDeclaration", fn.type)
    assert.are.equal(false, fn.strict)
  end)

  it("strict: propagation through strict arrow to nested function", function()
    local ast = parser.parse('let f = () => { "use strict"; function g() {} };')
    local arrow = ast.body[1].declarations[1].init
    assert.are.equal(true, arrow.strict)
    local fn = arrow.body.body[2]
    assert.are.equal("FunctionDeclaration", fn.type)
    assert.are.equal(true, fn.strict)
  end)

  it("strict: single quote use strict inside function body", function()
    local ast = parser.parse("function f() { 'use strict'; }")
    local fn = ast.body[1]
    assert.are.equal("FunctionDeclaration", fn.type)
    assert.are.equal(true, fn.strict)
  end)

  it("strict: single quote use strict in arrow block body", function()
    local ast = parser.parse("let f = () => { 'use strict'; };")
    local arrow = ast.body[1].declarations[1].init
    assert.are.equal("ArrowFunctionExpression", arrow.type)
    assert.are.equal(true, arrow.strict)
  end)

  it("strict: single quote use strict in method shorthand body", function()
    local ast = parser.parse("let obj = { m() { 'use strict'; } };")
    local obj = ast.body[1].declarations[1].init
    local method = obj.properties[1]
    assert.are.equal("FunctionExpression", method.value.type)
    assert.are.equal(true, method.value.strict)
  end)

  -- #826: "use strict" with escape sequences is NOT a Use Strict Directive

  it("strict: unicode escape in directive is not strict (#826)", function()
    local src = 'function f() { "use\\u0020strict"; }'
    local ast = parser.parse(src)
    assert.are_not.equal(nil, ast)
    local fn = ast.body[1]
    assert.are.equal(false, fn.strict)
  end)

  it("strict: hex escape in directive is not strict (#826)", function()
    local src = 'function f() { "\\x75se strict"; }'
    local ast = parser.parse(src)
    assert.are_not.equal(nil, ast)
    local fn = ast.body[1]
    assert.are.equal(false, fn.strict)
  end)

  it("strict: line continuation in directive is not strict (#826)", function()
    local src = 'function f() { "use str\\\n' .. 'ict"; }'
    local ast = parser.parse(src)
    assert.are_not.equal(nil, ast)
    local fn = ast.body[1]
    assert.are.equal(false, fn.strict)
  end)

  it("strict: unicode escape in program-level directive is not strict (#826)", function()
    local src = '"use\\u0020strict"; function f() {}'
    local ast = parser.parse(src)
    assert.are_not.equal(nil, ast)
    assert.are.equal(false, ast.strict)
    local fn = ast.body[2]
    assert.are.equal(false, fn.strict)
  end)

  it("strict: escaped backslash in directive is not strict (#826)", function()
    local src = 'function f() { "use\\\\strict"; }'
    local ast = parser.parse(src)
    assert.are_not.equal(nil, ast)
    local fn = ast.body[1]
    assert.are.equal(false, fn.strict)
  end)

  -- #718: "use strict" with non-simple parameters is SyntaxError

  it("strict: destructuring param + use strict in arrow is SyntaxError", function()
    local ast, err = parser.parse("({ x }) => { 'use strict'; }")
    assert.is_nil(ast)
    assert(
      tostring(err):find("Illegal 'use strict'"),
      "expected Illegal 'use strict' error, got: " .. tostring(err)
    )
  end)

  it("strict: default param + use strict in arrow is SyntaxError", function()
    local ast, err = parser.parse("(a = 1) => { 'use strict'; }")
    assert.is_nil(ast)
    assert(
      tostring(err):find("Illegal 'use strict'"),
      "expected Illegal 'use strict' error, got: " .. tostring(err)
    )
  end)

  it("strict: rest param + use strict in arrow is SyntaxError", function()
    local ast, err = parser.parse("(...a) => { 'use strict'; }")
    assert.is_nil(ast)
    assert(
      tostring(err):find("Illegal 'use strict'"),
      "expected Illegal 'use strict' error, got: " .. tostring(err)
    )
  end)

  it("strict: simple params + use strict in arrow is OK", function()
    local ast = parser.parse("let f = (a, b) => { 'use strict'; return a + b; };")
    local arrow = ast.body[1].declarations[1].init
    assert.are.equal("ArrowFunctionExpression", arrow.type)
    assert.are.equal(true, arrow.strict)
  end)

  it("strict: destructuring param + use strict in function expression is SyntaxError", function()
    local ast, err = parser.parse("let f = function({ x }) { 'use strict'; };")
    assert.is_nil(ast)
    assert(
      tostring(err):find("Illegal 'use strict'"),
      "expected Illegal 'use strict' error, got: " .. tostring(err)
    )
  end)

  it("strict: default param + use strict in function declaration is SyntaxError", function()
    local ast, err = parser.parse("function f(a = 1) { 'use strict'; }")
    assert.is_nil(ast)
    assert(
      tostring(err):find("Illegal 'use strict'"),
      "expected Illegal 'use strict' error, got: " .. tostring(err)
    )
  end)

  it("strict: rest param + use strict in function declaration is SyntaxError", function()
    local ast, err = parser.parse("function f(...a) { 'use strict'; }")
    assert.is_nil(ast)
    assert(
      tostring(err):find("Illegal 'use strict'"),
      "expected Illegal 'use strict' error, got: " .. tostring(err)
    )
  end)

  it("strict: simple params + use strict in function declaration is OK", function()
    local ast = parser.parse("function f(a, b) { 'use strict'; }")
    local fn = ast.body[1]
    assert.are.equal("FunctionDeclaration", fn.type)
    assert.are.equal(true, fn.strict)
  end)

  it("strict: array destructuring param + use strict in arrow is SyntaxError", function()
    local ast, err = parser.parse("([a]) => { 'use strict'; }")
    assert.is_nil(ast)
    assert(
      tostring(err):find("Illegal 'use strict'"),
      "expected Illegal 'use strict' error, got: " .. tostring(err)
    )
  end)

  it("strict: escaped \\u0069mplements in var destructuring is SyntaxError (#757)", function()
    local ast, err = parser.parse('"use strict"; var {\\u0069mplements} = {};')
    assert.is_nil(ast)
    assert(tostring(err):find("escaped"), "expected escaped error, got: " .. tostring(err))
  end)

  it("strict: escaped \\u0069nterface in expression is SyntaxError (#757)", function()
    local ast, err = parser.parse('"use strict"; \\u0069nterface;')
    assert.is_nil(ast)
    assert(tostring(err):find("escaped"), "expected escaped error, got: " .. tostring(err))
  end)

  it("strict: escaped \\u0070ackage in function param is SyntaxError (#757)", function()
    local ast, err = parser.parse('"use strict"; function f({\\u0070ackage}) {}')
    assert.is_nil(ast)
    assert(tostring(err):find("escaped"), "expected escaped error, got: " .. tostring(err))
  end)

  it("sloppy: escaped \\u0069mplements in var destructuring is OK (#757)", function()
    local ast = parser.parse("var {\\u0069mplements} = {};")
    assert.are.equal(true, ast ~= nil)
  end)

  it("sloppy: escaped \\u0069nterface in expression is OK (#757)", function()
    local ast = parser.parse("\\u0069nterface;")
    assert.are.equal(true, ast ~= nil)
  end)

  it("strict: escaped \\u0073tatic in class method body is SyntaxError (#757)", function()
    local ast, err = parser.parse('"use strict"; function f() { var {\\u0073tatic} = {}; }')
    assert.is_nil(ast)
    assert(tostring(err):find("escaped"), "expected escaped error, got: " .. tostring(err))
  end)

  it("strict: escaped \\u0070rivate in object shorthand is SyntaxError (#757)", function()
    local ast, err = parser.parse('"use strict"; x = {\\u0070rivate};')
    assert.is_nil(ast)
    assert(tostring(err):find("escaped"), "expected escaped error, got: " .. tostring(err))
  end)

  it("strict: escaped \\u0069mplements as var name is SyntaxError (#757)", function()
    local ast, err = parser.parse('"use strict"; var \\u0069mplements = 1;')
    assert.is_nil(ast)
    assert(tostring(err):find("escaped"), "expected escaped error, got: " .. tostring(err))
  end)

  it("strict: escaped \\u0070ackage as function name is SyntaxError (#757)", function()
    local ast, err = parser.parse('"use strict"; function \\u0070ackage() {}')
    assert.is_nil(ast)
    assert(tostring(err):find("escaped"), "expected escaped error, got: " .. tostring(err))
  end)

  it("sloppy: escaped \\u0069mplements as var name is OK (#757)", function()
    local ast = parser.parse("var \\u0069mplements = 1;")
    assert.are.equal(true, ast ~= nil)
  end)

  -- #805: legacy octal / non-octal decimal in strict mode
  it("strict: legacy octal 010 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 010;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Legacy octal"),
      "expected Legacy octal error, got: " .. tostring(err)
    )
  end)

  it("strict: legacy octal 07 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 07;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Legacy octal"),
      "expected Legacy octal error, got: " .. tostring(err)
    )
  end)

  it("strict: legacy octal 00 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 00;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Legacy octal"),
      "expected Legacy octal error, got: " .. tostring(err)
    )
  end)

  it("strict: legacy octal 0123 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 0123;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Legacy octal"),
      "expected Legacy octal error, got: " .. tostring(err)
    )
  end)

  it("strict: non-octal decimal 09 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 09;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Non-octal decimal", 1, true),
      "expected Non-octal decimal error, got: " .. tostring(err)
    )
  end)

  it("strict: non-octal decimal 08 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 08;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Non-octal decimal", 1, true),
      "expected Non-octal decimal error, got: " .. tostring(err)
    )
  end)

  it("strict: non-octal decimal 018 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 018;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Non-octal decimal", 1, true),
      "expected Non-octal decimal error, got: " .. tostring(err)
    )
  end)

  it("strict: non-octal decimal 09.5 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 09.5;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Non-octal decimal", 1, true),
      "expected Non-octal decimal error, got: " .. tostring(err)
    )
  end)

  it("strict: non-octal decimal 09e5 is SyntaxError (#805)", function()
    local ast, err = parser.parse('"use strict"; 09e5;')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Non-octal decimal", 1, true),
      "expected Non-octal decimal error, got: " .. tostring(err)
    )
  end)

  it("strict: legacy octal in function body with use strict is SyntaxError (#805)", function()
    local ast, err = parser.parse('function f() { "use strict"; 010; }')
    assert.is_nil(ast)
    assert(
      tostring(err):find("Legacy octal"),
      "expected Legacy octal error, got: " .. tostring(err)
    )
  end)

  it("strict: legacy octal in class body is SyntaxError (#805)", function()
    local ast, err = parser.parse("class A { constructor() { 010; } }")
    assert.is_nil(ast)
    assert(
      tostring(err):find("Legacy octal"),
      "expected Legacy octal error, got: " .. tostring(err)
    )
  end)

  it("sloppy: legacy octal 010 is OK (#805)", function()
    local ast = parser.parse("010;")
    assert.are.equal(8, ast.body[1].expression.value)
  end)

  it("sloppy: non-octal decimal 09 is OK (#805)", function()
    local ast = parser.parse("09;")
    assert.are.equal(9, ast.body[1].expression.value)
  end)

  it("sloppy: non-octal decimal 018 is OK (#805)", function()
    local ast = parser.parse("018;")
    assert.are.equal(18, ast.body[1].expression.value)
  end)

  it("regression: decimal 42 is OK (#805)", function()
    local ast = parser.parse("42;")
    assert.are.equal(42, ast.body[1].expression.value)
  end)

  it("regression: single zero 0 is OK (#805)", function()
    local ast = parser.parse("0;")
    assert.are.equal(0, ast.body[1].expression.value)
  end)

  it("regression: float 0.5 is OK (#805)", function()
    local ast = parser.parse("0.5;")
    assert.are.equal(0.5, ast.body[1].expression.value)
  end)

  it("regression: hex 0x10 is OK (#805)", function()
    local ast = parser.parse("0x10;")
    assert.are.equal(16, ast.body[1].expression.value)
  end)

  it("regression: octal 0o10 is OK (#805)", function()
    local ast = parser.parse("0o10;")
    assert.are.equal(8, ast.body[1].expression.value)
  end)

  it("regression: binary 0b10 is OK (#805)", function()
    local ast = parser.parse("0b10;")
    assert.are.equal(2, ast.body[1].expression.value)
  end)

  -- #876: strict mode propagation to eval
  describe("#876: parser strict option", function()
    it("strict option makes program strict", function()
      local ast = parser.parse("let x = 1;", { strict = true })
      assert.are.equal(true, ast.strict)
    end)

    it("strict option rejects legacy octal", function()
      local ast, err = parser.parse("010;", { strict = true })
      assert.is_nil(ast)
      assert(
        tostring(err):find("Legacy octal"),
        "expected Legacy octal error, got: " .. tostring(err)
      )
    end)

    it("strict option rejects escaped strict reserved word", function()
      local ast, err = parser.parse("\\u0069mplements;", { strict = true })
      assert.is_nil(ast)
      assert(tostring(err):find("escaped"), "expected escaped error, got: " .. tostring(err))
    end)

    it("no option keeps backward compat (not strict)", function()
      local ast = parser.parse("let x = 1;")
      assert.are.equal(false, ast.strict)
    end)
  end)

  -- #907: static as identifier in sloppy mode
  describe("#907: static as identifier", function()
    it("sloppy: var static; parses OK", function()
      local ast = parser.parse("var static;")
      assert.are.equal("VariableDeclaration", ast.body[1].type)
      assert.are.equal("static", ast.body[1].declarations[1].name.name)
    end)

    it("sloppy: var static = 5; parses OK", function()
      local ast = parser.parse("var static = 5;")
      assert.are.equal("static", ast.body[1].declarations[1].name.name)
    end)

    it("sloppy: static in expression position parses OK", function()
      local ast = parser.parse("static;")
      assert.are.equal("Identifier", ast.body[1].expression.type)
      assert.are.equal("static", ast.body[1].expression.name)
    end)

    it("sloppy: static = 5; parses OK", function()
      local ast = parser.parse("static = 5;")
      assert.are.equal("BinaryExpression", ast.body[1].expression.type)
      assert.are.equal("static", ast.body[1].expression.left.name)
    end)

    it("sloppy: function static(){} parses OK", function()
      local ast = parser.parse("function static() {}")
      assert.are.equal("FunctionDeclaration", ast.body[1].type)
      assert.are.equal("static", ast.body[1].name)
    end)

    it("sloppy: var let; parses OK", function()
      local ast = parser.parse("var let;")
      assert.are.equal("VariableDeclaration", ast.body[1].type)
      assert.are.equal("let", ast.body[1].declarations[1].name.name)
    end)

    it("strict: var let; is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; var let;')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)

    it("strict: var static; is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; var static;')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)

    it("strict: static in expression is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; static;')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)

    it("strict: function static(){} is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; function static() {}')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)
  end)

  -- #930: strict-mode-only reserved words in binding positions
  describe("#930: strict reserved words as identifiers", function()
    local strict_reserved = {
      "implements",
      "interface",
      "package",
      "private",
      "protected",
      "public",
      "yield",
    }

    for _, word in ipairs(strict_reserved) do
      it(("strict: var %s; is SyntaxError"):format(word), function()
        local ast, err = parser.parse(('"use strict"; var %s;'):format(word))
        assert.is_nil(ast)
        assert(
          tostring(err):find("strict mode reserved word"),
          ("expected strict mode reserved word error for '%s', got: %s"):format(word, tostring(err))
        )
      end)

      it(("strict: %s in expression is SyntaxError"):format(word), function()
        local ast, err = parser.parse(('"use strict"; %s;'):format(word))
        assert.is_nil(ast)
        assert(
          tostring(err):find("strict mode reserved word"),
          ("expected strict mode reserved word error for '%s', got: %s"):format(word, tostring(err))
        )
      end)

      it(("strict: function %s(){} is SyntaxError"):format(word), function()
        local ast, err = parser.parse(('"use strict"; function %s() {}'):format(word))
        assert.is_nil(ast)
        assert(
          tostring(err):find("strict mode reserved word"),
          ("expected strict mode reserved word error for '%s', got: %s"):format(word, tostring(err))
        )
      end)

      it(("strict: %s as parameter is SyntaxError"):format(word), function()
        local ast, err = parser.parse(('"use strict"; function f(%s) {}'):format(word))
        assert.is_nil(ast)
        assert(
          tostring(err):find("strict mode reserved word"),
          ("expected strict mode reserved word error for '%s', got: %s"):format(word, tostring(err))
        )
      end)

      it(("sloppy: var %s; is OK"):format(word), function()
        local ast = parser.parse(("var %s;"):format(word))
        assert.are.equal("VariableDeclaration", ast.body[1].type)
        assert.are.equal(word, ast.body[1].declarations[1].name.name)
      end)

      it(("sloppy: %s in expression is OK"):format(word), function()
        local ast = parser.parse(("%s;"):format(word))
        assert.are.equal("Identifier", ast.body[1].expression.type)
        assert.are.equal(word, ast.body[1].expression.name)
      end)

      it(("sloppy: function %s(){} is OK"):format(word), function()
        local ast = parser.parse(("function %s() {}"):format(word))
        assert.are.equal("FunctionDeclaration", ast.body[1].type)
        assert.are.equal(word, ast.body[1].name)
      end)
    end

    it("strict: var yield; is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; var yield;')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)

    it("sloppy: var yield; is OK", function()
      local ast = parser.parse("var yield;")
      assert.are.equal("VariableDeclaration", ast.body[1].type)
      assert.are.equal("yield", ast.body[1].declarations[1].name.name)
    end)

    it("strict: yield as assignment target is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; yield = 1;')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)

    it("strict: let as binding in strict mode is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; var let;')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)

    it("strict: static as binding in strict mode is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; var static;')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)

    it("strict: package in object shorthand is SyntaxError", function()
      local ast, err = parser.parse('"use strict"; var x = {package};')
      assert.is_nil(ast)
      assert(
        tostring(err):find("strict mode reserved word"),
        "expected strict mode reserved word error, got: " .. tostring(err)
      )
    end)

    it("sloppy: package in object shorthand is OK", function()
      local ast = parser.parse("var x = {package};")
      assert.are.equal("ObjectExpression", ast.body[1].declarations[1].init.type)
      assert.are.equal("package", ast.body[1].declarations[1].init.properties[1].key.name)
    end)

    describe("inherited strict mode (class bodies)", function()
      for _, word in ipairs(strict_reserved) do
        it(("class body: var %s; is SyntaxError"):format(word), function()
          local ast, err = parser.parse(("class A { foo() { var %s; } }"):format(word))
          assert.is_nil(ast)
          assert(
            tostring(err):find("strict mode reserved word"),
            ("expected strict mode reserved word error for '%s', got: %s"):format(word, tostring(err))
          )
        end)

        it(("class body: %s in expression is SyntaxError"):format(word), function()
          local ast, err = parser.parse(("class A { foo() { %s; } }"):format(word))
          assert.is_nil(ast)
          assert(
            tostring(err):find("strict mode reserved word"),
            ("expected strict mode reserved word error for '%s', got: %s"):format(word, tostring(err))
          )
        end)
      end
    end)

    describe("property names are NOT rejected in strict mode", function()
      for _, word in ipairs(strict_reserved) do
        it(("strict: {%s: 1} is OK"):format(word), function()
          local ast = parser.parse(('"use strict"; var x = {%s: 1};'):format(word))
          assert.are.equal("ObjectExpression", ast.body[2].declarations[1].init.type)
          assert.are.equal(word, ast.body[2].declarations[1].init.properties[1].key.name)
        end)

        it(("strict: {%s() {}} is OK"):format(word), function()
          local ast = parser.parse(('"use strict"; var x = {%s() {}};'):format(word))
          assert.are.equal("ObjectExpression", ast.body[2].declarations[1].init.type)
          assert.are.equal(word, ast.body[2].declarations[1].init.properties[1].key.name)
        end)

        it(("strict: obj.%s is OK"):format(word), function()
          local ast = parser.parse(('"use strict"; var obj = {}; obj.%s;'):format(word))
          assert.are.equal("MemberExpression", ast.body[3].expression.type)
          assert.are.equal(word, ast.body[3].expression.property.name)
        end)
      end
    end)
  end)
end)
