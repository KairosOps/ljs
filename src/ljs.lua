--- ljs — Lua JS Toolkit: parse, transpile, and run JavaScript subsets.
-- Single entry point that aggregates ljs.parser and ljs.transpile.
-- Lower-level modules remain directly requireable for advanced use.
-- @module ljs

local ljs = {}

-- ============================================================================
-- Parse (source → AST)
-- ============================================================================

--- Parse JavaScript source into an AST.
-- @param source (string) JavaScript source code
-- @return (table|nil) AST root node (Program), or nil on failure
-- @return (table|nil) ParseError {message, line, col}, or nil on success
function ljs.parse(source)
  local parser = require("ljs.parser")
  return parser.parse(source)
end

--- Parse a pre-built token array into an AST (bypasses tokenizer).
-- @param tokens (table) Array of token tables {type, value?, line, col}
-- @return (table|nil) AST root node (Program), or nil on failure
-- @return (table|nil) ParseError {message, line, col}, or nil on success
function ljs.parse_tokens(tokens)
  local parser = require("ljs.parser")
  return parser.parse_tokens(tokens)
end

--- Tokenize JavaScript source (low-level).
-- @param source (string) JavaScript source code
-- @return (table|nil) Array of token tables, or nil on failure
-- @return (table|nil) ParseError {message, line, col}, or nil on success
function ljs.tokenize(source)
  local parser = require("ljs.parser")
  return parser.tokenize(source)
end

-- ============================================================================
-- Transpile (source/AST → Lua)
-- ============================================================================

--- Return the cached preamble string (proto + helpers + runtime std lib).
-- Use once per output file when combining multiple ASTs.
-- @return (string) Lua source preamble
function ljs.preamble()
  local transpiler = require("ljs.transpile")
  return transpiler.preamble()
end

--- Emit Lua source for a single AST (user code only, no preamble).
-- @param ast (table) AST root node (Program)
-- @return (string) Lua source code (user code only)
function ljs.emit(ast)
  local transpiler = require("ljs.transpile")
  return transpiler.emit(ast)
end

--- Compile the runtime preamble once and return a factory thunk.
-- Each call to the returned thunk re-executes the preamble and produces a
-- fresh, isolated environment table (fresh locals, prototypes, _ljs_global).
-- Use the returned env with load(code, name, "t", env) when running many
-- transpiled snippets with per-execution isolation.
-- @return (function) Thunk: call it to get a fresh env table
function ljs.load_runtime()
  local transpiler = require("ljs.transpile")
  return transpiler.load_runtime()
end

--- Transpile JavaScript source to Lua source code.
-- Uses "script" mode: no implicit returns.
-- @param source (string) JavaScript source code
-- @param opts (table|nil) Options table
-- @return (string|nil) Lua source code, or nil on failure
-- @return (table|nil) ParseError {message, line, col}, or nil on success
function ljs.transpile(source, opts)
  local transpiler = require("ljs.transpile")
  return transpiler.transpile_source(source, opts)
end

--- Transpile an AST directly to Lua source code.
-- Use this after ljs.parse() when you want to inspect or modify the AST.
-- @param ast (table) AST root node (Program)
-- @param opts (table|nil) Options table
-- @return (string|nil) Lua source code, or nil on semantic error
-- @return (table|nil) Error table, or nil on success
function ljs.transpile_ast(ast, opts)
  local transpiler = require("ljs.transpile")
  return transpiler.transpile(ast, opts)
end

-- ============================================================================
-- Execute (source → result)
-- ============================================================================

--- Transpile JavaScript source and compile it into a callable Lua function.
-- Uses "eval" mode: the completion value of the last expression is returned
-- when the compiled function is called.
-- @param source (string) JavaScript source code
-- @param opts (table|nil) Options table (merged with { mode = "eval" })
-- @return (function|nil) Callable Lua function, or nil on failure
-- @return (table|nil) ParseError {message, line, col}, or nil on success
function ljs.load(source, opts)
  if opts and opts.preamble == false then
    error("ljs.load does not support preamble=false (use ljs.load_runtime + load directly)", 2)
  end
  local transpiler = require("ljs.transpile")
  local merged_opts = { mode = "eval" }
  if opts then
    for k, v in pairs(opts) do
      merged_opts[k] = v
    end
  end
  local code, err = transpiler.transpile_source(source, merged_opts)
  if not code then
    return nil, err
  end
  local fn, load_err = load(code)
  if not fn then
    return nil,
      require("ljs.parser").make_parse_error("compile error: " .. tostring(load_err), 0, 0)
  end
  return fn
end

--- Transpile, compile, and execute JavaScript code.
-- Returns the completion value of the script. For single-expression input
-- (e.g. "1 + 2"), returns the expression's value.
-- console.log writes to stdout via Lua's print().
-- @param source (string) JavaScript source code
-- @return (any) Result of executing the code
-- @return (nil|table) nil on success, or ParseError {message, line, col} on failure
function ljs.run(source)
  local fn, err = ljs.load(source)
  if not fn then
    return nil, err
  end
  local ok, result = pcall(fn)
  if not ok then
    return nil, require("ljs.parser").make_parse_error("runtime error: " .. tostring(result), 0, 0)
  end
  return result
end

function ljs.is_parse_error(val)
  return require("ljs.parser").is_parse_error(val)
end

--- Format a ParseError with source context for terminal display.
-- @param err (table) ParseError {message, line, col}
-- @param source (string) The original source code
-- @return (string) Formatted multi-line error string
function ljs.format_error(err, source)
  return require("ljs.parser").format_error(err, source)
end

return ljs
