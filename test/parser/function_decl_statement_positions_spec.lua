local assert_parse_fail = require("test.helpers.parser").assert_parse_fail

describe("Function declaration statement positions", function()
  it("while: bare function declaration as body rejects", function()
    assert_parse_fail("while (0) function f() {}", "functions can only be declared at top level")
  end)

  it("do-while: bare function declaration as body rejects", function()
    assert_parse_fail("do function f() {} while (0)", "functions can only be declared at top level")
  end)

  it("for: bare function declaration as body rejects", function()
    assert_parse_fail("for (;;) function f() {}", "functions can only be declared at top level")
  end)

  it("for-in: bare function declaration as body rejects", function()
    assert_parse_fail("for (var k in {}) function f() {}", "functions can only be declared at top level")
  end)

  it("for-of: bare function declaration as body rejects", function()
    assert_parse_fail("for (var x of []) function f() {}", "functions can only be declared at top level")
  end)

  it("while: labeled function declaration as body rejects", function()
    assert_parse_fail("while (0) label: function f() {}", "functions can only be declared at top level")
  end)

  it("do-while: labeled function declaration as body rejects", function()
    assert_parse_fail("do label: function f() {} while (0)", "functions can only be declared at top level")
  end)

  it("for: labeled function declaration as body rejects", function()
    assert_parse_fail("for (;;) label: function f() {}", "functions can only be declared at top level")
  end)

  it("for-in: labeled function declaration as body rejects", function()
    assert_parse_fail("for (var k in {}) label: function f() {}", "functions can only be declared at top level")
  end)

  it("for-of: labeled function declaration as body rejects", function()
    assert_parse_fail("for (var x of []) label: function f() {}", "functions can only be declared at top level")
  end)

  it("standalone labeled function decl in sloppy mode is accepted", function()
    local parser = require("ljs.parser")
    local ast, err = parser.parse("label: function f() {}")
    assert.is_not_nil(ast, "standalone labeled fn decl should parse: " .. tostring(err))
  end)
end)
