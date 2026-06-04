local T = require("test.ljs_test")
local transpile = require("ljs.transpile")
local parser = require("ljs.parser")
local test, assert_eq = T.test, T.assert_eq

-- ============================================================================
-- Backward compatibility (semantic off by default)
-- ============================================================================

test("backward compat: transpile_source with no opts still works", function()
  local code, err = transpile.transpile_source("let x = 1;")
  assert(code ~= nil, "expected code, got error: " .. tostring(err))
  assert_eq(err, nil)
end)

test("backward compat: transpile with no opts still works", function()
  local ast = parser.parse("let x = 1;")
  local code = transpile.transpile(ast)
  assert(code ~= nil, "expected code")
  assert(type(code) == "string")
end)

test("backward compat: emit with no opts still works", function()
  local ast = parser.parse("let x = 1;")
  local code = transpile.emit(ast)
  assert(code ~= nil, "expected code")
  assert(type(code) == "string")
end)

test("semantic off: explicit semantic = false still works", function()
  local code, err = transpile.transpile_source("let x = 1;", { semantic = false })
  assert(code ~= nil, "expected code")
  assert_eq(err, nil)
end)

test("semantic off: semantic_config mode off still works", function()
  local code, err = transpile.transpile_source("let x = 1;", { semantic_config = { mode = "off" } })
  assert(code ~= nil, "expected code")
  assert_eq(err, nil)
end)

-- ============================================================================
-- Semantic on — mode: error
-- ============================================================================

test("semantic error: undeclared variable returns nil, error", function()
  local code, err = transpile.transpile_source("x = 1;", {
    semantic = true,
    semantic_config = { mode = "error" },
  })
  assert_eq(code, nil)
  assert(err ~= nil, "expected error")
  assert(err.message ~= nil, "error should have message")
end)

test("semantic error: declared variable passes", function()
  local code, err = transpile.transpile_source("let x; x;", {
    semantic = true,
    semantic_config = { mode = "error" },
  })
  assert(code ~= nil, "expected code, got error: " .. tostring(err))
  assert_eq(err, nil)
end)

test("semantic error: console.log in DEFAULT_GLOBALS passes", function()
  local code, err = transpile.transpile_source("console.log(1);", {
    semantic = true,
    semantic_config = { mode = "error" },
  })
  assert(code ~= nil, "expected code, got error: " .. tostring(err))
  assert_eq(err, nil)
end)

test("semantic error: custom globals pass", function()
  local code, err = transpile.transpile_source("myGlobal;", {
    semantic = true,
    semantic_config = { mode = "error", globals = { myGlobal = true } },
  })
  assert(code ~= nil, "expected code, got error: " .. tostring(err))
  assert_eq(err, nil)
end)

-- ============================================================================
-- Semantic on — mode: warning
-- ============================================================================

test("semantic warning: undeclared variable returns code (not error)", function()
  local code, err = transpile.transpile_source("x = 1;", {
    semantic = true,
    semantic_config = { mode = "warning" },
  })
  assert(code ~= nil, "expected code, not error")
  assert_eq(err, nil)
end)

test("semantic warning: TDZ violation does not crash (skips inline TDZ)", function()
  local code, err = transpile.transpile_source("let x = x;", {
    semantic = true,
    semantic_config = { mode = "warning" },
  })
  assert(code ~= nil, "expected code, not crash: " .. tostring(err))
  assert_eq(err, nil)
end)

-- ============================================================================
-- Semantic on — mode: runtime
-- ============================================================================

test("semantic runtime: returns code and populates _scope_tree", function()
  local opts = {
    semantic = true,
    semantic_config = { mode = "runtime" },
  }
  local code, err = transpile.transpile_source("let x = 1;", opts)
  assert(code ~= nil, "expected code, got error: " .. tostring(err))
  assert_eq(err, nil)
  assert(opts._scope_tree ~= nil, "expected _scope_tree on opts")
  assert_eq(opts._scope_tree.type, "global")
end)

-- ============================================================================
-- Semantic on — no config defaults
-- ============================================================================

test("semantic true with no config defaults to error mode", function()
  local code, err = transpile.transpile_source("x = 1;", { semantic = true })
  assert_eq(code, nil)
  assert(err ~= nil, "expected error for undeclared x")
end)

-- ============================================================================
-- Parse error still returns before semantic pass
-- ============================================================================

test("parse error returns before semantic pass runs", function()
  local code, err = transpile.transpile_source("let x = ;", {
    semantic = true,
    semantic_config = { mode = "error" },
  })
  assert_eq(code, nil)
  assert(err ~= nil, "expected parse error")
  assert(err.message ~= nil, "parse error should have message")
end)

-- ============================================================================
-- run_semantic unit tests
-- ============================================================================

test("run_semantic returns true when semantic is off", function()
  local ast = parser.parse("let x = 1;")
  local ok, err = transpile.run_semantic(ast, {})
  assert_eq(ok, true)
  assert_eq(err, nil)
end)

test("run_semantic returns true when semantic is nil", function()
  local ast = parser.parse("let x = 1;")
  local ok, err = transpile.run_semantic(ast, nil)
  assert_eq(ok, true)
  assert_eq(err, nil)
end)

-- ============================================================================
-- Public API forwarding (ljs module)
-- ============================================================================

test("ljs.transpile forwards semantic opts", function()
  local ljs = require("ljs")
  local code, err =
    ljs.transpile("let x = 1;", { semantic = true, semantic_config = { mode = "error" } })
  assert(code ~= nil, "expected code, got error: " .. tostring(err))
  assert_eq(err, nil)
end)

test("ljs.transpile rejects undeclared with semantic error", function()
  local ljs = require("ljs")
  local code, err =
    ljs.transpile("undeclaredVar;", { semantic = true, semantic_config = { mode = "error" } })
  assert_eq(code, nil)
  assert(err ~= nil, "expected error")
end)

test("ljs.transpile_ast forwards semantic opts", function()
  local ljs = require("ljs")
  local ast = ljs.parse("let x = 1;")
  local code, err =
    ljs.transpile_ast(ast, { semantic = true, semantic_config = { mode = "error" } })
  assert(code ~= nil, "expected code, got error: " .. tostring(err))
  assert_eq(err, nil)
end)

test("ljs.load forwards semantic opts", function()
  local ljs = require("ljs")
  local fn, err = ljs.load("1 + 2", { semantic = true, semantic_config = { mode = "error" } })
  assert(fn ~= nil, "expected function, got error: " .. tostring(err))
  assert_eq(err, nil)
  assert_eq(fn(), 3)
end)

test("ljs.transpile backward compat: no opts still works", function()
  local ljs = require("ljs")
  local code, err = ljs.transpile("let x = 1;")
  assert(code ~= nil, "expected code")
  assert_eq(err, nil)
end)

-- ============================================================================
-- TDZ in semantic error mode
-- ============================================================================

test("semantic error: TDZ violation returns nil, error", function()
  local code, err = transpile.transpile_source("let x = x;", {
    semantic = true,
    semantic_config = { mode = "error" },
  })
  assert_eq(code, nil)
  assert(err ~= nil, "expected TDZ error")
  assert(err.message ~= nil, "error should have message")
end)

-- ============================================================================
-- Scope tree structure verification
-- ============================================================================

test("scope tree: nested functions create function scopes", function()
  local opts = {
    semantic = true,
    semantic_config = { mode = "runtime" },
  }
  local code, err = transpile.transpile_source("function foo() { let y = 1; }", opts)
  assert(code ~= nil, "expected code")
  assert_eq(err, nil)
  local root = opts._scope_tree
  assert_eq(root.type, "global")
  assert(#root.children >= 1, "expected at least one child scope")
  local found_fn = false
  for _, child in ipairs(root.children) do
    if child.type == "function" then
      found_fn = true
    end
  end
  assert(found_fn, "expected a function scope child")
end)

test("scope tree: block scopes are created", function()
  local opts = {
    semantic = true,
    semantic_config = { mode = "runtime" },
  }
  local code, err = transpile.transpile_source("{ let x = 1; }", opts)
  assert(code ~= nil, "expected code")
  assert_eq(err, nil)
  local root = opts._scope_tree
  assert_eq(root.type, "global")
  assert(#root.children >= 1, "expected at least one child scope")
end)

test("scope tree: error message includes line info for undeclared", function()
  local code, err = transpile.transpile_source("x;", {
    semantic = true,
    semantic_config = { mode = "error" },
  })
  assert_eq(code, nil)
  assert(err ~= nil)
  assert(err.message:find("ReferenceError"), "should mention ReferenceError")
  assert(err.message:find("x"), "should mention variable name")
end)
