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
end)
