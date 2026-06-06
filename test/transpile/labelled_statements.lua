local H = require("test.helpers.transpile")
local transpile_ok, run_js, emit_ok = H.transpile_ok, H.run_js, H.emit_ok

describe("Labelled Statements tests", function()
  it("labelled break from for loop emits goto with label", function()
    local code = emit_ok("outer: for (;;) { break outer; }")
    assert(code:find("goto "), "expected goto")
    assert(not code:find("break"), "should not use plain break")
  end)

  it("labelled break reaches code after loop", function()
    local output = run_js([[
    let result = "";
    outer: for (let i = 0; i < 3; i++) {
      result = result + i;
      break outer;
    }
    result = result + "done";
    console.log(result);
  ]])
    assert.are.equal("0done", output:gsub("%s+", ""))
  end)

  it("labelled continue from for loop", function()
    local output = run_js([[
    let result = "";
    outer: for (let i = 0; i < 5; i++) {
      if (i === 2) { continue outer; }
      result = result + i;
    }
    console.log(result);
  ]])
    assert.are.equal("0134", output:gsub("%s+", ""))
  end)

  it("nested loops with labelled break outer", function()
    local output = run_js([[
    let result = "";
    outer: for (let i = 0; i < 3; i++) {
      for (let j = 0; j < 3; j++) {
        if (i === 1 && j === 1) { break outer; }
        result = result + i + ":" + j + " ";
      }
    }
    console.log(result);
  ]])
    assert(not output:find("1:2"), "should not reach i=1,j=2")
    assert(not output:find("2:"), "should not reach i=2")
    assert(output:find("0:0"), "expected 0:0")
    assert(output:find("0:2"), "expected 0:2")
    assert(output:find("1:0"), "expected 1:0")
  end)

  it("multi-label: a: b: for(;;) { break a; }", function()
    local output = run_js([[
    let result = "";
    a: b: for (let i = 0; i < 5; i++) {
      result = result + i;
      if (i === 2) { break a; }
    }
    result = result + "done";
    console.log(result);
  ]])
    assert.are.equal("012done", output:gsub("%s+", ""))
  end)

  it("labelled break from while loop", function()
    local output = run_js([[
    let result = "";
    let i = 0;
    outer: while (i < 5) {
      result = result + i;
      i++;
      if (i === 3) { break outer; }
    }
    result = result + "done";
    console.log(result);
  ]])
    assert.are.equal("012done", output:gsub("%s+", ""))
  end)

  it("labelled continue from while loop", function()
    local output = run_js([[
    let result = "";
    let i = 0;
    outer: while (i < 5) {
      i++;
      if (i === 3) { continue outer; }
      result = result + i;
    }
    console.log(result);
  ]])
    assert.are.equal("1245", output:gsub("%s+", ""))
  end)

  it("labelled break from switch", function()
    local output = run_js([[
    let result = "";
    s: switch (1) {
      case 1:
        result = "one";
        break s;
      case 2:
        result = "two";
        break s;
    }
    result = result + "done";
    console.log(result);
  ]])
    assert.are.equal("onedone", output:gsub("%s+", ""))
  end)

  it("labelled break from plain block", function()
    local output = run_js([[
    let result = "before";
    lbl: {
      result = "inside";
      break lbl;
      result = "after_break";
    }
    result = result + "done";
    console.log(result);
  ]])
    assert.are.equal("insidedone", output:gsub("%s+", ""))
  end)

  it("labelled for-of with break", function()
    local output = run_js([[
    let result = "";
    loop: for (let x of [1, 2, 3, 4]) {
      if (x === 3) { break loop; }
      result = result + x;
    }
    console.log(result);
  ]])
    assert.are.equal("12", output:gsub("%s+", ""))
  end)

  it("labelled for-in with break", function()
    local output = run_js([[
    let result = "";
    let all = "";
    for (let k in {a: 1, b: 2, c: 3}) { all = all + k; }
    loop: for (let k in {a: 1, b: 2, c: 3}) {
      if (k === "b") { break loop; }
      result = result + k;
    }
    console.log(result.length + ":" + all.length);
  ]])
    local result_len = tonumber(output:match("(%d+):"))
    assert(result_len ~= nil, "expected number output")
    assert(result_len < 3, "should break before visiting all keys")
  end)

  it("labelled do-while with break", function()
    local output = run_js([[
    let result = "";
    let i = 0;
    loop: do {
      result = result + i;
      i++;
      if (i === 3) { break loop; }
    } while (i < 10);
    result = result + "done";
    console.log(result);
  ]])
    assert.are.equal("012done", output:gsub("%s+", ""))
  end)

  it("continue outer from nested loop", function()
    local output = run_js([[
    let result = "";
    outer: for (let i = 0; i < 3; i++) {
      for (let j = 0; j < 3; j++) {
        if (j === 1) { continue outer; }
        result = result + i + ":" + j + " ";
      }
    }
    console.log(result);
  ]])
    assert(not output:find(":1"), "j=1 should be skipped")
    assert(not output:find(":2"), "j=2 should be skipped (continue outer skips inner)")
    assert(output:find("0:0"), "expected 0:0")
    assert(output:find("1:0"), "expected 1:0")
    assert(output:find("2:0"), "expected 2:0")
  end)

  it("generated Lua is loadable", function()
    local code = transpile_ok([[
    outer: for (let i = 0; i < 3; i++) {
      if (i === 1) { break outer; }
    }
  ]])
    local ok, err = load(code)
    assert(ok, "generated Lua should load: " .. tostring(err))
  end)

  it("multiple labelled loops in sequence", function()
    local output = run_js([[
    let result = "";
    a: for (let i = 0; i < 3; i++) {
      result = result + "a" + i;
      if (i === 1) { break a; }
    }
    b: for (let j = 0; j < 3; j++) {
      result = result + "b" + j;
      if (j === 1) { break b; }
    }
    console.log(result);
  ]])
    assert.are.equal("a0a1b0b1", output:gsub("%s+", ""))
  end)

  it("labelled break inside try/catch exits outer loop", function()
    local output = run_js([[
    let result = "";
    outer: for (let i = 0; i < 3; i++) {
      for (let j = 0; j < 3; j++) {
        try { break outer; } catch(e) {}
      }
    }
    result = result + "done";
    console.log(result);
  ]])
    assert.are.equal("done", output:gsub("%s+", ""))
  end)

  it("labelled continue inside try/catch", function()
    local output = run_js([[
    let result = "";
    outer: for (let i = 0; i < 5; i++) {
      try { continue outer; } catch(e) {}
      result = result + i;
    }
    result = result + "done";
    console.log(result);
  ]])
    assert.are.equal("done", output:gsub("%s+", ""))
  end)

  it("labelled break inside try/finally", function()
    local output = run_js([[
    let result = "";
    let finallyRan = false;
    outer: for (let i = 0; i < 3; i++) {
      try { break outer; } finally { finallyRan = true; }
    }
    result = (finallyRan ? "yes" : "no") + "done";
    console.log(result);
  ]])
    assert.are.equal("yesdone", output:gsub("%s+", ""))
  end)

  it("unlabeled continue inside labeled for loop is loadable", function()
    local code = transpile_ok([[
    outer: for (;;) { continue; }
  ]])
    local ok, err = load(code)
    assert(ok, "generated Lua should load: " .. tostring(err))
  end)

  it("unlabeled continue inside labeled while loop is loadable", function()
    local code = transpile_ok([[
    outer: while (true) { continue; }
  ]])
    local ok, err = load(code)
    assert(ok, "generated Lua should load: " .. tostring(err))
  end)

  it("unlabeled continue inside labeled for loop skips correctly", function()
    local output = run_js([[
    let result = "";
    outer: for (let i = 0; i < 5; i++) {
      if (i === 3) { continue; }
      result = result + i;
    }
    console.log(result);
  ]])
    assert.are.equal("0124", output:gsub("%s+", ""))
  end)

  it("unlabeled continue in nested labeled loops targets inner loop", function()
    local code = transpile_ok([[
    outer: for (;;) {
      inner: for (;;) {
        continue;
      }
    }
  ]])
    local ok, err = load(code)
    assert(ok, "generated Lua should load: " .. tostring(err))
  end)

  it("labeled continue from nested loop still works with fix", function()
    local output = run_js([[
    let result = "";
    outer: for (let i = 0; i < 3; i++) {
      inner: for (let j = 0; j < 3; j++) {
        if (j === 1) { continue outer; }
        result = result + i + ":" + j + " ";
      }
    }
    console.log(result);
  ]])
    assert(not output:find(":1"), "j=1 should be skipped")
    assert(not output:find(":2"), "j=2 should be skipped")
    assert(output:find("0:0"), "expected 0:0")
    assert(output:find("1:0"), "expected 1:0")
    assert(output:find("2:0"), "expected 2:0")
  end)
end)
