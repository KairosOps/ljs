local R = require("test.helpers.runtime")
local eval_js, exec_js = R.eval_js, R.exec_js

it("typeof eval is 'function'", function()
  assert.are.equal("function", eval_js("typeof eval"))
end)

it("eval('1 + 2') returns 3", function()
  assert.are.equal(3, eval_js("eval('1 + 2')"))
end)

it("eval(42) returns 42 (non-string passthrough)", function()
  assert.are.equal(42, eval_js("eval(42)"))
end)

it("eval(undefined) returns undefined", function()
  local result = eval_js("eval(undefined)")
  assert.are.equal(true, eval_js("eval(undefined) === undefined"))
end)

it("eval(null) returns null", function()
  assert.are.equal(true, eval_js("eval(null) === null"))
end)

it("eval('hello') returns 'hello'", function()
  assert.are.equal("hello", eval_js("eval(\"'hello'\")"))
end)

it("eval('var x = 5; x * 2') returns 10", function()
  assert.are.equal(10, eval_js("eval('var x = 5; x * 2')"))
end)

it("eval with syntax error throws SyntaxError", function()
  local ok, err = pcall(eval_js, 'eval("syntax { error")')
  assert.are.equal(false, ok)
  assert.are.equal("SyntaxError", err.name)
end)

it("eval can access global Math", function()
  assert.are.equal(3, eval_js("eval('Math.floor(3.7)')"))
end)

describe("eval scope access", function()
  it("direct eval reads caller's local variable", function()
    assert.are.equal(10, eval_js("(function() { var x = 10; return eval('x'); })()"))
  end)

  it("direct eval reads caller's let variable", function()
    assert.are.equal(7, eval_js("(function() { let y = 7; return eval('y'); })()"))
  end)

  it("direct eval reads caller's parameter", function()
    assert.are.equal(42, eval_js("(function(a) { return eval('a'); })(42)"))
  end)

  it("direct eval reads multiple caller variables", function()
    assert.are.equal(
      30,
      eval_js("(function() { var x = 10; var y = 20; return eval('x + y'); })()")
    )
  end)

  it("direct eval reads nested scope variable", function()
    assert.are.equal(5, eval_js("(function() { var x = 5; { return eval('x'); } })()"))
  end)

  it("direct eval writes back to caller's var (#768 write-back phase)", function()
    assert.are.equal(99, eval_js("(function() { var x = 1; eval('x = 99'); return x; })()"))
  end)

  it("direct eval writes back to caller's let (#768 write-back phase)", function()
    assert.are.equal(42, eval_js("(function() { let z = 0; eval('z = 42'); return z; })()"))
  end)

  it("direct eval writes back to caller's parameter (#768 write-back phase)", function()
    assert.are.equal(100, eval_js("(function(p) { eval('p = 100'); return p; })(1)"))
  end)

  it("indirect eval does NOT capture caller scope", function()
    assert.are.equal(
      "undefined",
      eval_js("(function() { var x = 42; var e = eval; return e('typeof x'); })()")
    )
  end)

  it("shadowed eval does NOT capture caller scope", function()
    assert.are.equal(
      "nope",
      eval_js('(function() { function eval(s) { return "nope"; } return eval("x"); })()')
    )
  end)

  it("direct eval with only const bindings (read-only scope snap)", function()
    assert.are.equal(5, eval_js("(function() { const x = 5; return eval('x'); })()"))
  end)

  it("global scope eval with write-back", function()
    assert.are.equal(99, exec_js("var x = 5; eval('x = 99'); return x;"))
  end)

  it("nested function accessing outer scope via eval", function()
    assert.are.equal(
      10,
      eval_js("(function() { var x = 10; return (function() { return eval('x'); })(); })()")
    )
  end)
end)

describe("eval ReferenceError for undeclared variables (#825)", function()
  it("eval('undeclared_var') throws ReferenceError", function()
    local ok, err = pcall(eval_js, 'eval("noSuchEvalVar")')
    assert(not ok, "expected error")
    assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
    assert(
      err.message:find("noSuchEvalVar"),
      "expected 'noSuchEvalVar' in message: " .. tostring(err.message)
    )
  end)

  it("eval('typeof undeclared_var') returns 'undefined' (no throw)", function()
    assert.are.equal("undefined", eval_js('eval("typeof noSuchEvalVar")'))
  end)

  it("eval throws ReferenceError for out-of-scope let after throw (#825)", function()
    local ok, err = pcall(
      eval_js,
      [[
      (function() {
        var caught = false;
        try {
          { let xx = 18; throw 25; }
        } catch(e) {
          (function() { eval("xx"); })();
        }
      })()
    ]]
    )
    assert(not ok, "expected error")
    assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
  end)
end)

describe("eval strict mode propagation (#876)", function()
  it("direct eval in strict function inherits strict mode", function()
    local ok, err = pcall(eval_js, [[(function() { "use strict"; return eval("010;"); })()]])
    assert(not ok, "expected SyntaxError for legacy octal in strict eval")
    assert(err.name == "SyntaxError", "expected SyntaxError, got: " .. tostring(err.name))
  end)

  it("direct eval in sloppy function does NOT inherit strict mode", function()
    local result = eval_js([[(function() { return eval("010;"); })()]])
    assert.are.equal(
      8,
      result,
      "expected 8 from legacy octal in sloppy eval, got: " .. tostring(result)
    )
  end)

  it("indirect eval does NOT inherit strict mode", function()
    local result = eval_js([[(function() { "use strict"; var e = eval; return e("010;"); })()]])
    -- indirect eval runs sloppy, legacy octal parses as 8
    assert.are.equal(8, result, "expected 8 from indirect eval, got: " .. tostring(result))
  end)

  it("eval source with explicit 'use strict' is always strict", function()
    local ok, err = pcall(eval_js, [[eval('"use strict"; 010;')]])
    assert(not ok, "expected SyntaxError for explicit 'use strict' in eval")
    assert(err.name == "SyntaxError", "expected SyntaxError, got: " .. tostring(err.name))
  end)
end)

describe("eval transpiler errors are proper Error objects (#900)", function()
  it("eval('let x; let x;') throws SyntaxError object", function()
    local ok, err = pcall(eval_js, 'eval("let x; let x;")')
    assert(not ok, "expected error from duplicate let in eval")
    assert(type(err) == "table", "expected error object, got: " .. type(err))
    assert(err.name == "SyntaxError", "expected SyntaxError, got: " .. tostring(err.name))
  end)

  it("eval('arguments = 10') in strict mode throws ReferenceError (#902)", function()
    -- After #902 fix, undeclared assignment in strict mode throws at runtime
    -- (not at compile time). arguments is excluded from eval scope snapshot,
    -- so it's unresolvable → ReferenceError per ECMA-262 §6.2.5.6 PutValue.
    local ok, err = pcall(eval_js, '(function() { "use strict"; eval("arguments = 10"); })()')
    assert(not ok, "expected error from arguments assignment in strict eval")
    assert(type(err) == "table", "expected error object, got: " .. type(err))
    assert(err.name == "ReferenceError", "expected ReferenceError, got: " .. tostring(err.name))
  end)

  it("caught transpiler error typeof is 'object'", function()
    local result = exec_js([[
      try { eval("let x; let x;") } catch(e) { return typeof e; }
    ]])
    assert.are.equal("object", result)
  end)

  it("caught transpiler error is instanceof SyntaxError", function()
    local result = exec_js([[
      try { eval("let x; let x;") } catch(e) { return e instanceof SyntaxError; }
    ]])
    assert.are.equal(true, result)
  end)

  it("caught transpiler error is instanceof Error", function()
    local result = exec_js([[
      try { eval("let x; let x;") } catch(e) { return e instanceof Error; }
    ]])
    assert.are.equal(true, result)
  end)

  it("caught transpiler error has .message property", function()
    local result = exec_js([[
      try { eval("let x; let x;") } catch(e) { return e.message; }
    ]])
    assert(
      result and result:find("already been declared"),
      "expected 'already been declared' in message, got: " .. tostring(result)
    )
  end)
end)

describe("eval dynamic env has all codegen-emitted identifiers (#1097)", function()
  -- _ljs_delete, _ljs_delete_strict, _ljs_new_regexp, _ljs_map_param are emitted
  -- by codegen but were missing from _ljs_populate_dynamic_env's table literal.
  -- They worked only via the env's { __index = _G } fallback. rawget bypasses
  -- the metatable, so it returns nil unless the key is a real entry.
  it("_ljs_populate_dynamic_env result contains _ljs_delete (rawget)", function()
    local env = exec_js("return _ljs_populate_dynamic_env();")
    assert.is_not_nil(rawget(env, "_ljs_delete"))
  end)

  it("_ljs_populate_dynamic_env result contains _ljs_delete_strict (rawget)", function()
    local env = exec_js("return _ljs_populate_dynamic_env();")
    assert.is_not_nil(rawget(env, "_ljs_delete_strict"))
  end)

  it("_ljs_populate_dynamic_env result contains _ljs_new_regexp (rawget)", function()
    local env = exec_js("return _ljs_populate_dynamic_env();")
    assert.is_not_nil(rawget(env, "_ljs_new_regexp"))
  end)

  it("_ljs_populate_dynamic_env result contains _ljs_map_param (rawget)", function()
    local env = exec_js("return _ljs_populate_dynamic_env();")
    assert.is_not_nil(rawget(env, "_ljs_map_param"))
  end)

  -- Behavioral regression tests: these features must work in eval, regardless
  -- of whether resolution is direct (env table) or via _G fallback.
  it("eval('delete o.x') returns true and removes the property", function()
    assert.are.equal(true, eval_js("eval('var o = {x:1}; delete o.x')"))
  end)

  it("eval('/foo/') returns a RegExp with source 'foo'", function()
    local r = eval_js("eval('/foo/')")
    assert.is_not_nil(r)
    assert.are.equal("foo", r.source)
  end)

  it("eval sloppy-mode function arguments write back to parameter (#1097)", function()
    -- In sloppy mode, arguments[0] aliases the parameter, so the write-back
    -- via _ljs_map_param changes x from 1 to 99.
    assert.are.equal(99, eval_js("eval('(function(x) { arguments[0] = 99; return x; })(1)')"))
  end)
end)
