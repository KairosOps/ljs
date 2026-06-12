local H = require("test.helpers.transpile")
local transpile_ok, run_js = H.transpile_ok, H.run_js

describe("Unit tests — switch/case/break", function()
  it("switch basic with break", function()
    local code = transpile_ok("switch (x) { case 1: a; break; }")
    assert(code:find("local _ljs_sw = x"), "expected _ljs_sw local")
    assert(code:find("for _ = 1, 1 do"), "expected for loop wrapper")
    assert(code:find("_ljs_matched or _ljs_sw == 1"), "expected case guard")
    assert(code:find("_ljs_matched = true"), "expected matched flag set")
    assert(code:find("break"), "expected break")
  end)

  it("switch with default", function()
    local code = transpile_ok("switch (x) { case 1: a; break; default: b; break; }")
    assert(code:find("_ljs_sw == 1"), "expected case 1 guard")
    assert(code:find("if true then"), "expected default wrapped in if true")
  end)

  it("switch with fallthrough", function()
    local code = transpile_ok("switch (x) { case 1: case 2: a; break; }")
    local _, n = code:gsub("_ljs_matched = true", "")
    assert.are.equal(2, n, "both cases should set matched flag")
  end)

  it("empty switch", function()
    local code = transpile_ok("switch (x) {}")
    assert(code:find("local _ljs_sw = x"), "expected _ljs_sw local")
    assert(code:find("for _ = 1, 1 do"), "expected for loop wrapper")
  end)

  it("switch default only", function()
    local code = transpile_ok("switch (x) { default: y; }")
    assert(code:find("if true then"), "expected default wrapped in if true")
    assert(code:find("y"), "expected default body")
  end)

  it("break statement emits Lua break", function()
    local code = transpile_ok("switch (x) { case 1: break; }")
    assert(code:find("break\n"), "expected Lua break")
  end)

  it("break inside while loop (not switch)", function()
    local code = transpile_ok("while (true) { break; }")
    assert(code:find("break\n"), "expected Lua break in while")
  end)

  it("nested switch uses same variable names (shadowing)", function()
    local code = transpile_ok("switch (a) { case 1: switch (b) { case 2: break; } break; }")
    local _, n = code:gsub("local _ljs_sw", "")
    assert.are.equal(2, n, "expected two _ljs_sw declarations (shadowing)")
  end)
end)

describe("Integration tests — switch/case", function()
  it("switch integration: matches correct case", function()
    local output = run_js([[
    let x = 2;
    switch (x) {
      case 1: console.log("one"); break;
      case 2: console.log("two"); break;
      case 3: console.log("three"); break;
    }
  ]])
    assert.are.equal("two", output:gsub("%s+", ""))
  end)

  it("switch integration: default runs when no match", function()
    local output = run_js([[
    let x = 99;
    switch (x) {
      case 1: console.log("one"); break;
      default: console.log("other"); break;
    }
  ]])
    assert.are.equal("other", output:gsub("%s+", ""))
  end)

  it("switch integration: fallthrough", function()
    local output = run_js([[
    let x = 1;
    let result = "";
    switch (x) {
      case 1: result = result + "a";
      case 2: result = result + "b"; break;
      case 3: result = result + "c"; break;
    }
    console.log(result);
  ]])
    assert.are.equal("ab", output:gsub("%s+", ""))
  end)

  it("switch integration: no fallthrough when break present", function()
    local output = run_js([[
    let x = 2;
    let result = "";
    switch (x) {
      case 1: result = result + "a"; break;
      case 2: result = result + "b"; break;
      case 3: result = result + "c"; break;
    }
    console.log(result);
  ]])
    assert.are.equal("b", output:gsub("%s+", ""))
  end)

  it("switch integration: string cases", function()
    local output = run_js([[
    let x = "hello";
    switch (x) {
      case "hello": console.log("hi"); break;
      case "bye": console.log("cya"); break;
    }
  ]])
    assert.are.equal("hi", output:gsub("%s+", ""))
  end)

  it("switch integration: nested switch", function()
    local output = run_js([[
    let a = 1;
    let b = 2;
    switch (a) {
      case 1:
        switch (b) {
          case 1: console.log("1-1"); break;
          case 2: console.log("1-2"); break;
        }
        break;
      case 2: console.log("2"); break;
    }
  ]])
    assert.are.equal("1-2", output:gsub("%s+", ""))
  end)

  it("switch integration: default in middle", function()
    local output = run_js([[
    let x = 5;
    switch (x) {
      case 1: console.log("one"); break;
      default: console.log("other"); break;
      case 2: console.log("two"); break;
    }
  ]])
    assert.are.equal("other", output:gsub("%s+", ""))
  end)

  it("switch integration: switch inside while with break", function()
    local output = run_js([[
    let i = 0;
    while (i < 3) {
      switch (i) {
        case 1: console.log("one"); break;
        default: console.log("other"); break;
      }
      i++;
    }
  ]])
    assert(output:find("other"), "expected other for i=0")
    assert(output:find("one"), "expected one for i=1")
  end)

  it("let in case accessible via fallthrough in next case", function()
    local output = run_js([[
    let result = "";
    switch (1) {
      case 1: let x = 10; result = result + x;
      case 2: result = result + x; break;
    }
    console.log(result);
  ]])
    assert.are.equal("1010", output:gsub("%s+", ""))
  end)

  it("const in case accessible via fallthrough in next case", function()
    local output = run_js([[
    let result = "";
    switch (1) {
      case 1: const y = 20; result = result + y;
      case 2: result = result + y; break;
    }
    console.log(result);
  ]])
    assert.are.equal("2020", output:gsub("%s+", ""))
  end)

  it("let forward-declared at switch block scope (unit)", function()
    local code = transpile_ok("switch (1) { case 1: let x = 10; case 2: x; break; }")
    local for_body = code:match("for _ = 1, 1 do\n(.-)\nend")
    assert(for_body, "expected for loop wrapper")
    assert(for_body:find("local x\n"), "expected 'local x' forward declaration at switch block top")
    assert(for_body:find("x = 10"), "expected assignment 'x = 10' instead of 'local x = 10'")
    assert(not for_body:find("local x = 10"), "should NOT emit 'local x = 10'")
  end)

  it("switch scope isolation: let inside and outside switch", function()
    local output = run_js([[
    switch (1) { case 1: let x = 2; console.log(x); break; }
    let x = 1;
    console.log(x);
  ]])
    assert.are.equal("21", output:gsub("%s+", ""))
  end)

  it("switch scope isolation: const inside and outside switch", function()
    local output = run_js([[
    switch (1) { case 1: const x = 2; console.log(x); break; }
    const x = 1;
    console.log(x);
  ]])
    assert.are.equal("21", output:gsub("%s+", ""))
  end)

  it("multiple let/const across cases all forward-declared", function()
    local code = transpile_ok("switch (1) { case 1: let a = 1; const b = 2; case 2: let c = 3; break; }")
    local for_body = code:match("for _ = 1, 1 do\n(.-)\nend")
    assert(for_body, "expected for loop wrapper")
    assert(for_body:find("local a, b, c\n"), "expected all lex vars forward-declared together")
    assert(not for_body:find("local a = "), "a should be assignment not local decl")
    assert(not for_body:find("local b = "), "b should be assignment not local decl")
    assert(not for_body:find("local c = "), "c should be assignment not local decl")
  end)

  it("var in switch case unaffected by forward-declare", function()
    local code = transpile_ok("switch (1) { case 1: var x = 10; break; }")
    local for_body = code:match("for _ = 1, 1 do\n(.-)\nend")
    assert(for_body, "expected for loop wrapper")
    assert(not for_body:find("local x\n"), "var should NOT be forward-declared at switch block top")
  end)

  it("let fallthrough with multiple variables", function()
    local output = run_js([[
    let result = "";
    switch (1) {
      case 1: let a = "A"; let b = "B"; result = result + a + b;
      case 2: result = result + a + b; break;
    }
    console.log(result);
  ]])
    assert.are.equal("ABAB", output:gsub("%s+", ""))
  end)
end)
