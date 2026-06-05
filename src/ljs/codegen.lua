--- Pure Lua source-code builder. Every function takes plain strings (already
--- formatted expressions/statements) and returns formatted Lua source strings.
--- Knows nothing about JavaScript or ASTs — the transpiler decides *what* to
--- emit, this module decides *how* to format it as Lua.
---
--- The transpiler must never concatenate raw strings to produce Lua syntax; it
--- goes through cg.* so all syntax is centralised here.
---
--- Sections:
---   Utilities      — escape, join, indent helpers
---   Statements     — emit indented Lua statements (trailing newline)
---   Expressions    — emit Lua expressions (no trailing newline)
---   Goto/labels    — for continue-in-loops (requires Lua 5.2+)
---   Inline stmts   — single-line, no trailing newline (for IIFE bodies)
---   IIFE           — immediately-invoked function expression compound

local M = {}

M.LUA_RESERVED = {
  ["and"] = true,
  ["break"] = true,
  ["do"] = true,
  ["else"] = true,
  ["elseif"] = true,
  ["end"] = true,
  ["false"] = true,
  ["for"] = true,
  ["function"] = true,
  ["goto"] = true,
  ["if"] = true,
  ["in"] = true,
  ["local"] = true,
  ["nil"] = true,
  ["not"] = true,
  ["or"] = true,
  ["repeat"] = true,
  ["return"] = true,
  ["then"] = true,
  ["true"] = true,
  ["until"] = true,
  ["while"] = true,
}

local LUA_RESERVED = M.LUA_RESERVED

-- ============================================================================
-- Utilities
-- ============================================================================

--- Mangle a JavaScript identifier name to be valid in Lua.
--- Converts `$` to `_0024_` (the Unicode code point in hex).
--- @param name (string) JavaScript identifier name
--- @return (string) Lua-safe identifier name
function M.mangle_ident(name)
  return (name:gsub("%$", "_0024_"))
end

--- Join a list of name strings with ", ".
-- @param names (table) List of name strings
-- @return (string) Comma-separated names
function M.join(names)
  return table.concat(names, ", ")
end

--- Escape a string for use inside double-quoted Lua string literals.
-- @param s (string) Raw string value
-- @return (string) Escaped string (without surrounding quotes)
function M.escape_string(s)
  local out = {}
  for i = 1, #s do
    local c = s:sub(i, i)
    local b = string.byte(c)
    if c == "\\" then
      out[#out + 1] = "\\\\"
    elseif c == '"' then
      out[#out + 1] = '\\"'
    elseif c == "\n" then
      out[#out + 1] = "\\n"
    elseif c == "\r" then
      out[#out + 1] = "\\r"
    elseif c == "\t" then
      out[#out + 1] = "\\t"
    elseif b < 32 then
      -- Lua long-string escape: \ddd is decimal, not hex like C
      out[#out + 1] = string.format("\\%03d", b)
    else
      out[#out + 1] = c
    end
  end
  return table.concat(out)
end

--- Produce indentation whitespace.
-- @param n (number) Indent level (each level = 2 spaces)
-- @return (string) Indentation string
function M.pad(n)
  return string.rep("  ", n)
end

-- ============================================================================
-- Statements — each returns a string with trailing newline and indentation.
-- The transpiler concatenates these to build block bodies.
-- ============================================================================

--- Emit a local variable declaration statement.
-- @param name (string) Variable name(s), e.g. "x" or "ok, err"
-- @param init (string|nil) Initializer expression, or nil for uninitialized
-- @param indent (number) Indentation level
-- @return (string) Formatted local declaration with trailing newline
function M.local_decl(name, init, indent)
  name = M.mangle_ident(name)
  if init then
    return M.pad(indent) .. "local " .. name .. " = " .. init .. "\n"
  end
  return M.pad(indent) .. "local " .. name .. "\n"
end

--- Emit a local function declaration statement.
-- @param name (string) Function name
-- @param params (string) Comma-separated parameter names
-- @param body (string) Function body (pre-formatted with indentation)
-- @param indent (number) Indentation level for declaration and closing end
-- @return (string) Formatted local function declaration with trailing newline
function M.local_fn(name, params, body, indent)
  name = M.mangle_ident(name)
  return M.pad(indent)
    .. "local function "
    .. name
    .. "("
    .. params
    .. ")\n"
    .. body
    .. M.pad(indent)
    .. "end\n"
end

--- Emit an anonymous function expression.
-- @param params (string) Comma-separated parameter names
-- @param body (string) Function body (pre-formatted with indentation)
-- @param indent (number) Indentation level for the closing end
-- @return (string) Formatted function expression (no trailing newline)
function M.fn_expr(params, body, indent)
  return "function(" .. params .. ")\n" .. body .. M.pad(indent) .. "end"
end

--- Emit a return statement.
-- @param expr (string|nil) Return expression, or nil for bare return
-- @param indent (number) Indentation level
-- @return (string) Formatted return statement with trailing newline
function M.return_stmt(expr, indent)
  if expr then
    return M.pad(indent) .. "return " .. expr .. "\n"
  end
  return M.pad(indent) .. "return\n"
end

--- Emit a break statement.
-- @param indent (number) Indentation level
-- @return (string) Formatted break statement with trailing newline
function M.break_stmt(indent)
  return M.pad(indent) .. "break\n"
end

--- Emit an expression statement.
-- @param expr (string) Expression code
-- @param indent (number) Indentation level
-- @return (string) Formatted expression statement with trailing newline
function M.expr_stmt(expr, indent)
  return M.pad(indent) .. expr .. "\n"
end

--- Emit a discard statement (local _ = <expr>) for bare expressions
--- that would not be valid Lua statements on their own.
-- @param expr (string) Expression code
-- @param indent (number) Indentation level
-- @return (string) Formatted discard statement with trailing newline
function M.discard_stmt(expr, indent)
  return M.pad(indent) .. "local _ = " .. expr .. "\n"
end

--- Emit a return-from-expression statement (used in eval mode).
-- @param expr (string) Expression code
-- @param indent (number) Indentation level
-- @return (string) Formatted return statement with trailing newline
function M.return_expr(expr, indent)
  return M.pad(indent) .. "return " .. expr .. "\n"
end

--- Emit a do...end block for scoping.
-- @param body (string) Block body (pre-formatted)
-- @param indent (number) Indentation level
-- @return (string) Formatted do block with trailing newline
function M.do_block(body, indent)
  return M.pad(indent) .. "do\n" .. body .. M.pad(indent) .. "end\n"
end

--- Emit a while loop statement.
-- @param test (string) Loop condition expression
-- @param body (string) Loop body (pre-formatted)
-- @param indent (number) Indentation level
-- @return (string) Formatted while loop with trailing newline
function M.while_stmt(test, body, indent)
  return M.pad(indent) .. "while " .. test .. " do\n" .. body .. M.pad(indent) .. "end\n"
end

--- Emit a repeat...until loop statement.
-- @param condition (string) Loop exit condition (loop stops when condition is true)
-- @param body (string) Loop body (pre-formatted)
-- @param indent (number) Indentation level
-- @return (string) Formatted repeat...until loop with trailing newline
function M.repeat_until(condition, body, indent)
  return M.pad(indent) .. "repeat\n" .. body .. M.pad(indent) .. "until " .. condition .. "\n"
end

--- Emit a generic for..in loop statement.
-- @param vars (string) Comma-separated variable names
-- @param iter (string) Iterator expression
-- @param body (string) Loop body (pre-formatted)
-- @param indent (number) Indentation level
-- @return (string) Formatted for..in loop with trailing newline
function M.for_in_stmt(vars, iter, body, indent)
  return M.pad(indent)
    .. "for "
    .. vars
    .. " in "
    .. iter
    .. " do\n"
    .. body
    .. M.pad(indent)
    .. "end\n"
end

--- Emit a numeric for loop statement.
-- @param var (string) Loop variable name
-- @param start (string) Start expression
-- @param stop (string) Stop expression
-- @param body (string) Loop body (pre-formatted)
-- @param indent (number) Indentation level
-- @return (string) Formatted numeric for loop with trailing newline
function M.numeric_for(var, start, stop, body, indent)
  return M.pad(indent)
    .. "for "
    .. var
    .. " = "
    .. start
    .. ", "
    .. stop
    .. " do\n"
    .. body
    .. M.pad(indent)
    .. "end\n"
end

--- Emit an if/elseif/else/end statement.
-- @param test (string) Condition expression
-- @param then_body (string) Then branch body (pre-formatted)
-- @param elseifs (table|nil) List of {test=string, body=string} for elseif clauses
-- @param else_body (string|nil) Else branch body (pre-formatted)
-- @param indent (number) Indentation level
-- @return (string) Formatted if statement with trailing newline
function M.if_stmt(test, then_body, elseifs, else_body, indent)
  local code = M.pad(indent) .. "if " .. test .. " then\n" .. then_body
  if elseifs then
    for _, clause in ipairs(elseifs) do
      code = code .. M.pad(indent) .. "elseif " .. clause.test .. " then\n" .. clause.body
    end
  end
  if else_body then
    code = code .. M.pad(indent) .. "else\n" .. else_body
  end
  return code .. M.pad(indent) .. "end\n"
end

-- ============================================================================
-- Expressions — each returns a string with NO trailing newline. Compose with
-- other expressions or wrap in a statement emitter for use as a statement.
-- ============================================================================

--- Emit a number literal.
-- @param n (number) Numeric value
-- @return (string) Formatted number literal
function M.number(n)
  return tostring(n)
end

--- Emit a string literal.
-- @param s (string) Raw string value
-- @return (string) Formatted string literal with double quotes
function M.string(s)
  return '"' .. M.escape_string(s) .. '"'
end

--- Emit a boolean literal.
-- @param b (boolean) Boolean value
-- @return (string) "true" or "false"
function M.boolean(b)
  return b and "true" or "false"
end

--- Emit a nil literal.
-- @return (string) "nil"
function M.nil_val()
  return "nil"
end

--- Emit an identifier.
-- @param name (string) Identifier name
-- @return (string) The identifier as-is
function M.ident(name)
  return M.mangle_ident(name)
end

--- Emit a parenthesized expression.
-- @param expr (string) Inner expression
-- @return (string) Parenthesized expression
function M.paren(expr)
  return "(" .. expr .. ")"
end

--- Emit a bracket key for use inside a table constructor.
-- @param expr (string) Key expression
-- @return (string) Bracketed key, e.g. ["key"]
function M.bracket_key(expr)
  return "[" .. expr .. "]"
end

--- Emit a binary operation expression.
-- @param op (string) Operator string
-- @param left (string) Left operand expression
-- @param right (string) Right operand expression
-- @return (string) Formatted binary expression
function M.binop(op, left, right)
  return left .. " " .. op .. " " .. right
end

--- Emit a unary operation expression.
-- @param op (string) Operator ("not" or "-")
-- @param expr (string) Operand expression
-- @return (string) Formatted unary expression
function M.unop(op, expr)
  if op == "not" then
    return "not " .. expr
  end
  return op .. expr
end

--- Emit a function call expression.
-- @param fn_expr (string) Function expression
-- @param args (table) List of argument expression strings
-- @return (string) Formatted function call
function M.call(fn_expr, args)
  return fn_expr .. "(" .. table.concat(args, ", ") .. ")"
end

--- Emit a dot member access expression.
-- @param obj (string) Object expression
-- @param prop (string) Property name
-- @return (string) Formatted member access
function M.member_dot(obj, prop)
  if prop:match("%$") or LUA_RESERVED[prop] then
    return M.member_index(obj, M.string(prop))
  end
  return obj .. "." .. prop
end

--- Emit a bracket member access expression.
-- @param obj (string) Object expression
-- @param index (string) Index expression
-- @return (string) Formatted index access
function M.member_index(obj, index)
  return obj .. "[" .. index .. "]"
end

--- Emit a table constructor with key-value pairs.
-- @param fields (table) List of {key=string, value=string}
-- @return (string) Formatted table constructor
function M.object(fields)
  if #fields == 0 then
    return "{}"
  end
  local parts = {}
  for _, f in ipairs(fields) do
    parts[#parts + 1] = f.key .. " = " .. f.value
  end
  return "{" .. table.concat(parts, ", ") .. "}"
end

--- Emit a table constructor with sequential values.
-- @param elems (table) List of expression strings
-- @return (string) Formatted table constructor
function M.array(elems)
  return "{" .. table.concat(elems, ", ") .. "}"
end

-- ============================================================================
-- Goto and labels — used to implement JS `continue` inside loops (Lua has no
-- continue keyword). Requires Lua 5.2+.
-- ============================================================================

--- Emit a goto statement.
-- @param label (string) Label name
-- @param indent (number) Indentation level
-- @return (string) Formatted goto statement with trailing newline
function M.goto_stmt(label, indent)
  return M.pad(indent) .. "goto " .. label .. "\n"
end

--- Emit a goto label.
-- @param name (string) Label name
-- @param indent (number) Indentation level
-- @return (string) Formatted label with trailing newline
function M.label(name, indent)
  return M.pad(indent) .. "::" .. name .. "::\n"
end

-- ============================================================================
-- Inline statements (for IIFE bodies) — single-line, no trailing newline.
-- These are composed into the stmts table passed to M.iife().
-- ============================================================================

--- Emit a local declaration as an inline statement (no trailing newline).
-- @param name (string) Variable name
-- @param init (string) Initializer expression
-- @return (string) Inline local declaration
function M.local_inline(name, init)
  name = M.mangle_ident(name)
  return "local " .. name .. " = " .. init
end

--- Emit a return as an inline statement (no trailing newline).
-- @param expr (string) Return expression
-- @return (string) Inline return statement
function M.return_inline(expr)
  return "return " .. expr
end

--- Emit an inline if-return-end statement (for IIFE bodies).
-- @param test (string) Condition expression
-- @param value (string) Return value
-- @return (string) Inline if-return statement
function M.if_return(test, value)
  return "if " .. test .. " then return " .. value .. " end"
end

--- Emit an inline if-return-else-return-end statement (for IIFE bodies).
-- @param test (string) Condition expression
-- @param consequent (string) Return value if truthy
-- @param alternate (string) Return value if falsy
-- @return (string) Inline if-return statement
function M.inline_if_return(test, consequent, alternate)
  return "if " .. test .. " then return " .. consequent .. " else return " .. alternate .. " end"
end

-- ============================================================================
-- Compound: IIFE — wraps inline statements into (function() ... end)().
-- Used when a JS expression must be lowered to multiple Lua statements (e.g.
-- class expressions, compound assignments with side effects).
-- ============================================================================

--- Emit an immediately-invoked function expression (IIFE).
-- @param stmts (table) List of inline statement strings
-- @return (string) Formatted IIFE expression
function M.iife(stmts)
  return "(function() " .. table.concat(stmts, "; ") .. " end)()"
end

return M
