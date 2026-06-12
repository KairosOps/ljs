local H = require("test.helpers.transpile")
local transpile_ok, run_js, eval_js = H.transpile_ok, H.run_js, H.eval_js

describe("Unit tests — exception handling", function()
  it("throw", function()
    local code = transpile_ok('throw "error";')
    assert(code:find('error("error", 0)', 1, true), "expected error call")
  end)

  it("try/catch", function()
    local code = transpile_ok("try { x; } catch (e) { y; }")
    assert(code:find("pcall"), "expected pcall in output")
    assert(code:find("local _ljs_ok, _ljs_err"), "expected local _ljs_ok, _ljs_err")
    assert(code:find("if not _ljs_ok then"), "expected if not _ljs_ok then")
  end)

  it("try/catch/finally", function()
    local code = transpile_ok("try { x; } catch (e) { y; } finally { z; }")
    assert(code:find("pcall"), "expected pcall in output")
    assert(code:find("local _ljs_ok, _ljs_err"), "expected local _ljs_ok, _ljs_err")
    assert(code:find("z"), "expected finally body in output")
  end)

  it("try/finally (no catch)", function()
    local code = transpile_ok("try { x; } finally { cleanup; }")
    assert(code:find("pcall"), "expected pcall in output")
    assert(code:find("local _ljs_ok, _ljs_err"), "expected local _ljs_ok, _ljs_err")
    assert(code:find("cleanup"), "expected finally body in output")
    assert(code:find("error%(_ljs_err, 0%)"), "expected error re-throw with level 0")
  end)

  it("try/catch/finally integration: no error", function()
    local output = run_js([[
    let result = 0;
    try { result = 1; } catch (e) { result = 2; } finally { result = result + 10; }
    console.log(result);
  ]])
    assert(output:find("11"), "expected 11 (try + finally)")
  end)

  it("try/catch/finally integration: error caught", function()
    local output = run_js([[
    let result = 0;
    try { throw 1; } catch (e) { result = e; } finally { result = result + 10; }
    console.log(result);
  ]])
    assert(output:find("11"), "expected 11 (catch + finally)")
  end)

  it("try/finally integration: no error", function()
    local output = run_js([[
    let result = 0;
    try { result = 5; } finally { result = result * 2; }
    console.log(result);
  ]])
    assert(output:find("10"), "expected 10 (try body + finally)")
  end)

  it("try/finally integration: error re-thrown after finally", function()
    local output = run_js([[
    let cleaned = 0;
    try {
      try { throw 42; } finally { cleaned = 1; }
    } catch (e) {
      console.log(cleaned, e);
    }
  ]])
    assert(output:find("1"), "expected finally ran (cleaned=1)")
    assert(output:find("42"), "expected error re-thrown")
  end)

  it("try/catch/finally integration: catch uses error variable", function()
    local output = run_js([[
    let result = "";
    try { throw "oops"; } catch (e) { result = e; } finally { result = result + "!"; }
    console.log(result);
  ]])
    assert(output:find("oops!"), "expected oops!")
  end)

  it("try/catch/finally integration: nested", function()
    local output = run_js([[
    let log = "";
    try {
      try { throw "X"; } catch (a) { log = log + a; } finally { log = log + "A"; }
    } catch (b) {
      log = log + b;
    } finally {
      log = log + "B";
    }
    console.log(log);
  ]])
    assert(output:find("XAB"), "expected XAB")
  end)

  it("try/catch/finally integration: empty finally block", function()
    local output = run_js([[
    let result = 0;
    try { result = 1; } catch (e) { result = 2; } finally { }
    console.log(result);
  ]])
    assert(output:find("1"), "expected 1")
  end)

  it("break inside try body", function()
    local output = run_js([[
    let result = "";
    for (let i = 0; i < 5; i++) {
      try { if (i === 3) break; } catch(e) {}
      result = result + i;
    }
    console.log(result);
  ]])
    assert(output:find("012"), "expected 012")
  end)

  it("break inside try with catch", function()
    local output = run_js([[
    let result = "";
    for (let i = 0; i < 5; i++) {
      try { if (i === 3) break; } catch(e) { result = result + "C"; }
      result = result + i;
    }
    console.log(result);
  ]])
    assert(output:find("012"), "expected 012")
  end)

  it("continue inside try body", function()
    local output = run_js([[
    let result = "";
    for (let i = 0; i < 5; i++) {
      try { if (i === 3) continue; } catch(e) {}
      result = result + i;
    }
    console.log(result);
  ]])
    assert(output:find("0124"), "expected 0124")
  end)

  it("continue inside try with catch", function()
    local output = run_js([[
    let result = "";
    for (let i = 0; i < 5; i++) {
      try { if (i === 3) continue; } catch(e) { result = result + "C"; }
      result = result + i;
    }
    console.log(result);
  ]])
    assert(output:find("0124"), "expected 0124")
  end)

  it("return inside try body", function()
    local output = run_js([[
    function foo() {
      try { return 42; } catch(e) {}
    }
    console.log(foo());
  ]])
    assert(output:find("42"), "expected 42")
  end)

  it("return inside try with catch", function()
    local output = run_js([[
    function foo() {
      try { return 42; } catch(e) { return 0; }
      return -1;
    }
    console.log(foo());
  ]])
    assert(output:find("42"), "expected 42")
  end)

  it("return inside try with finally", function()
    local output = run_js([[
    function foo() {
      try { return 42; } finally {}
    }
    console.log(foo());
  ]])
    assert(output:find("42"), "expected 42")
  end)

  it("rethrow preserves string error message", function()
    local output = run_js([[
    try {
      try { throw "hello"; } finally {}
    } catch(e) {
      console.log(e);
    }
  ]])
    assert(output:find("hello"), "expected hello")
    assert(not output:find("string"), "no file:line prefix in message")
  end)

  it("break and continue inside try body", function()
    local output = run_js([[
    let result = "";
    for (let i = 0; i < 10; i++) {
      try {
        if (i === 3) continue;
        if (i === 7) break;
      } catch(e) {}
      result = result + i;
    }
    console.log(result);
  ]])
    assert(output:find("012456"), "expected 012456")
  end)

  it("break inside switch inside try should NOT be sentinel", function()
    local output = run_js([[
    var result = 0;
    for (var i = 0; i < 3; i++) {
      try {
        switch (i) {
          case 0: break;
          case 1: result += 10; break;
          case 2: result += 20; break;
        }
      } catch(e) {}
    }
    console.log(result);
  ]])
    assert(output:find("30"), "expected 30 (10+20, break in switch exits switch not loop)")
  end)

  it("catch param shadows outer let binding (#706)", function()
    local output = run_js([[
    {
      let a = 3;
      try { throw "x"; } catch(a) { a = 4; }
      console.log(a);
    }
  ]])
    assert(output:find("3"), "expected 3 (outer let not modified)")
  end)

  it("catch param shadows outer let with finally (#706)", function()
    local output = run_js([[
    {
      let a = 3;
      try { throw "x"; } catch(a) { a = 4; } finally { }
      console.log(a);
    }
  ]])
    assert(output:find("3"), "expected 3 (outer let not modified)")
  end)

  it("catch body with IIFE-producing expression does not crash (#818)", function()
    local output = run_js([[
    let result = 0;
    try { throw 1; } catch(e) { true ? result = 10 : result = 20; }
    console.log(result);
  ]])
    assert(output:find("10"), "expected 10")
  end)

  it("catch body with IIFE in try/catch/finally does not crash (#818)", function()
    local output = run_js([[
    let result = 0;
    try { throw 1; } catch(e) { true ? result = 10 : result = 20; } finally { result = result + 1; }
    console.log(result);
  ]])
    assert(output:find("11"), "expected 11")
  end)

  it("nested try with return in inner try", function()
    local output = run_js([[
    function foo() {
      try {
        try { return 10; } catch(e) {}
      } catch(e) {}
      return 20;
    }
    console.log(foo());
  ]])
    assert(output:find("10"), "expected 10")
  end)
end)

describe("Completion value tests — try/catch/finally (#818)", function()
  it("try body expression is completion value", function()
    local result = eval_js("try { 42 } catch(e) { 0 }")
    assert.are.equal(42, result)
  end)

  it("catch body expression is completion value on throw", function()
    local result = eval_js("try { throw 1; } catch(e) { 99 }")
    assert.are.equal(99, result)
  end)

  it("try/finally: try value is completion value", function()
    local result = eval_js("try { 42 } finally { 0 }")
    assert.are.equal(42, result)
  end)

  it("try/catch/finally: catch value is completion value on throw", function()
    local result = eval_js("try { throw 1; } catch(e) { 99 } finally { 0 }")
    assert.are.equal(99, result)
  end)

  it("empty try block: completion is undefined", function()
    local result = eval_js("try { } catch(e) { 2 }")
    assert.are.equal("table", type(result))
  end)

  it("empty catch block: completion is undefined", function()
    local result = eval_js("try { throw 1; } catch(e) { }")
    assert.are.equal("table", type(result))
  end)

  it("try/catch/finally: try value on no throw", function()
    local result = eval_js("try { 10 } catch(e) { 20 } finally { }")
    assert.are.equal(10, result)
  end)

  it("try/finally with empty blocks: completion is undefined", function()
    local result = eval_js("try { } finally { }")
    assert.are.equal("table", type(result))
  end)

  it("try/catch/finally with non-empty finally: catch value preserved", function()
    local result = eval_js("try { throw 1; } catch(e) { 50 } finally { 0 }")
    assert.are.equal(50, result)
  end)

  it("try/catch/finally with non-empty finally: try value preserved", function()
    local result = eval_js("try { 30 } catch(e) { 0 } finally { 99 }")
    assert.are.equal(30, result)
  end)

  it("return inside catch with finally preserves return value (#818)", function()
    local output = run_js([[
    function f() {
      try { throw 'err'; } catch(e) { return 'catch'; } finally { }
      return 'wat';
    }
    console.log(f());
  ]])
    assert(output:find("catch"), "expected catch")
  end)

  it("return inside catch with finally return, finally wins (#818)", function()
    local output = run_js([[
    function f() {
      try { throw 'err'; } catch(e) { return 'catch'; } finally { return 'finally'; }
      return 'wat';
    }
    console.log(f());
  ]])
    assert(output:find("finally"), "expected finally")
  end)

  it("return inside try with catch and finally preserves return (#818)", function()
    local output = run_js([[
    function f() {
      try { return 'try'; } catch(e) { return 'catch'; } finally { }
      return 'wat';
    }
    console.log(f());
  ]])
    assert(output:find("try"), "expected try")
  end)

  it("falsy completion: try { false } returns false, not undefined", function()
    local result = eval_js("try { false } catch(e) { 0 }")
    assert.are.equal(false, result)
  end)

  it("falsy completion: catch { false } returns false, not undefined", function()
    local result = eval_js("try { throw 1 } catch(e) { false }")
    assert.are.equal(false, result)
  end)

  it("falsy completion: try { 0 } returns 0", function()
    local result = eval_js("try { 0 } catch(e) { 99 }")
    assert.are.equal(0, result)
  end)
end)

describe("Catch parameter destructuring (#760)", function()
  it("catch with array destructuring", function()
    local out = run_js([[
      try { throw [1, 2]; } catch ([a, b]) { console.log(a, b); }
    ]])
    assert.are.equal("1 2\n", out)
  end)

  it("catch with object destructuring", function()
    local out = run_js([[
      try { throw {x: 42}; } catch ({x}) { console.log(x); }
    ]])
    assert.are.equal("42\n", out)
  end)

  it("catch with object rename destructuring", function()
    local out = run_js([[
      try { throw {x: 42}; } catch ({x: y}) { console.log(y); }
    ]])
    assert.are.equal("42\n", out)
  end)

  it("optional catch binding (ES2019)", function()
    local out = run_js([[
      var result = 0;
      try { throw 1; } catch { result = 99; }
      console.log(result);
    ]])
    assert.are.equal("99\n", out)
  end)

  it("catch with array destructuring and defaults", function()
    local out = run_js([[
      try { throw [1]; } catch ([a, b = 10]) { console.log(a, b); }
    ]])
    assert.are.equal("1 10\n", out)
  end)

  it("catch with nested object in array", function()
    local out = run_js([[
      try { throw [{x: 5}]; } catch ([{x}]) { console.log(x); }
    ]])
    assert.are.equal("5\n", out)
  end)

  it("optional catch binding with finally", function()
    local out = run_js([[
      var result = "";
      try { throw 1; } catch { result += "C"; } finally { result += "F"; }
      console.log(result);
    ]])
    assert.are.equal("CF\n", out)
  end)

  it("catch with computed property in destructuring", function()
    local out = run_js([[
      var key = "x";
      try { throw {x: 42}; } catch ({[key]: y}) { console.log(y); }
    ]])
    assert.are.equal("42\n", out)
  end)

  it("catch with rest in array destructuring", function()
    local out = run_js([[
      try { throw [1, 2, 3]; } catch ([first, ...rest]) { console.log(first, rest.length); }
    ]])
    assert.are.equal("1 2\n", out)
  end)
end)
