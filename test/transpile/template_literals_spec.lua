local H = require("test.helpers.transpile")
local expr_code, run_js = H.expr_code, H.run_js

describe("Template Literals tests", function()
  it("simple template literal transpiles to string", function()
    assert.are.equal('local _ = "hello"', expr_code("`hello`;"))
  end)

  it("template literal with interpolation", function()
    assert.are.equal('local _ = "hello " .. _ljs_tostring(name)', expr_code("`hello ${name}`;"))
  end)

  it("template literal with multiple interpolations", function()
    assert.are.equal(
      'local _ = _ljs_tostring(a) .. " and " .. _ljs_tostring(b)',
      expr_code("`${a} and ${b}`;")
    )
  end)

  it("template with number expression", function()
    assert.are.equal('local _ = "val: " .. _ljs_tostring(42)', expr_code("`val: ${42}`;"))
  end)

  it("run simple template literal", function()
    local output = run_js("let x = `hello`; console.log(x);")
    assert.are.equal("hello\n", output)
  end)

  it("run template with variable interpolation", function()
    local output = run_js("let name = 'world'; console.log(`hello ${name}`);")
    assert.are.equal("hello world\n", output)
  end)

  it("run template with number interpolation", function()
    local output = run_js("let x = 42; console.log(`value: ${x}`);")
    assert.are.equal("value: 42\n", output)
  end)

  it("multi-line template literal", function()
    local output = run_js("let s = `line1\nline2`; console.log(s);")
    assert.are.equal("line1\nline2\n", output)
  end)

  it("template in variable assignment", function()
    assert.are.equal('local s = "hello"', expr_code("let s = `hello`;"))
  end)

  it("template concatenated with +", function()
    local output = run_js("let a = 'hello'; let b = `${a} world`; console.log(b);")
    assert.are.equal("hello world\n", output)
  end)

  it("template with complex expression", function()
    local output = run_js("let x = 3; let y = 4; console.log(`${x} + ${y} = ${x + y}`);")
    assert.are.equal("3 + 4 = 7\n", output)
  end)

  it("empty template literal", function()
    assert.are.equal('local _ = ""', expr_code("``;"))
  end)

  it("template with only interpolation", function()
    assert.are.equal("local _ = _ljs_tostring(x)", expr_code("`${x}`;"))
  end)

  it("template with adjacent interpolations", function()
    assert.are.equal("local _ = _ljs_tostring(a) .. _ljs_tostring(b)", expr_code("`${a}${b}`;"))
  end)

  it("template as function argument", function()
    local output =
      run_js("function greet(n) { return 'hi ' + n; } console.log(greet(`${'world'}`));")
    assert.are.equal("hi world\n", output)
  end)

  it("template with boolean interpolation", function()
    local output = run_js("console.log(`value: ${true}`);")
    assert.are.equal("value: true\n", output)
  end)

  it("run template with object property access expression", function()
    local output = run_js("console.log(`${({a: 1}).a}`);")
    assert.are.equal("1\n", output)
  end)

  it("run template with empty object expression", function()
    local output = run_js("console.log(`${({})}`);")
    assert.are.equal("[object Object]\n", output)
  end)

  it("run template with function call containing object", function()
    local output = run_js(
      "function f(o) { return o.x; }; console.log(`${f({x: 42})}`);"
    )
    assert.are.equal("42\n", output)
  end)

  it("run template with block comment containing closing brace", function()
    local output = run_js("console.log(`${1 + /* } */ 2}`);")
    assert.are.equal("3\n", output)
  end)

  it("run template with line comment containing closing brace", function()
    local output = run_js("console.log(`${1 + // }\n2}`);")
    assert.are.equal("3\n", output)
  end)
end)
