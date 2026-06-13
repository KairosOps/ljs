-- ljs.parser — JavaScript subset → Lua table AST.
--
-- Two-phase pipeline: tokenize(source) → parse(tokens) → AST.
-- Pure parser — knows nothing about Lua. No external dependencies.
-- All errors are ParseError tables {message, line, col} with __tostring metamethod,
-- thrown via error()/pcall(). Public API catches and returns nil, ParseError.
--
-- Supported: let/const/var, functions, arrows, classes (extends/super/static),
-- objects, arrays, template literals, all arithmetic/comparison/logical/bitwise/
-- assignment ops, new, typeof, void, delete, instanceof, in, if/else, while,
-- do...while, for...of/in/(;;), switch/case, throw/try/catch/finally, this,
-- console.log, comments.
--
-- Rejected (parse error): async/await.
--
-- Usage:
--   local parser = require("ljs.parser")
--   local ast, err = parser.parse("let x = 42; console.log(x);")
--   if not ast then print(err) end

local M = {}

local ast = require("ljs.ast")
local tokenizer = require("ljs.tokenizer")

local TOKEN = tokenizer.TOKEN
local KEYWORDS = tokenizer.KEYWORDS
local RESERVED_WORDS = tokenizer.RESERVED_WORDS
local STRICT_RESERVED_WORDS = tokenizer.STRICT_RESERVED_WORDS
local tokenize = tokenizer.tokenize
local make_token_stream = tokenizer.make_token_stream
local parse_error = tokenizer.parse_error
local make_parse_error = tokenizer.make_parse_error
local is_parse_error = tokenizer.is_parse_error

local function property_name_value(tok)
  if tok.type == TOKEN.BOOLEAN then
    return tostring(tok.value)
  elseif tok.type == TOKEN.NULL then
    return "null"
  elseif tok.type == TOKEN.UNDEFINED then
    return "undefined"
  elseif tok.type == TOKEN.NUMBER then
    local s = tostring(tok.value)
    -- Lua 5.4+ appends ".0" to integer-valued floats; JS ToString does not
    return s:gsub("%.0+$", "")
  end
  return tok.value
end

local function check_escaped_reserved(tok, ctx)
  if not tok.escaped then
    return
  end
  if RESERVED_WORDS[tok.value] then
    parse_error("Keyword must not contain escaped characters", tok.line, tok.col)
  end
  if ctx and ctx.in_strict and STRICT_RESERVED_WORDS[tok.value] then
    parse_error("Keyword must not contain escaped characters", tok.line, tok.col)
  end
end

local function consume_identifier(stream, ctx)
  -- Accept strict-mode-only reserved keywords as identifiers in sloppy mode.
  -- These tokenize as keyword tokens but per spec are valid identifiers outside strict mode.
  local tok = stream.peek()
  if tok.type == TOKEN.STATIC or tok.type == TOKEN.LET then
    if ctx and ctx.in_strict then
      parse_error(
        string.format("Unexpected strict mode reserved word '%s'", tok.value),
        tok.line,
        tok.col
      )
    end
    stream.advance()
    return tok
  end
  tok = stream.consume(TOKEN.IDENTIFIER)
  check_escaped_reserved(tok, ctx)
  -- Reject strict-mode-only reserved words that tokenize as IDENTIFIER
  -- (implements, interface, package, private, protected, public, yield)
  -- when in strict mode. Per spec sec-identifiers-static-semantics-early-errors,
  -- these are Syntax Errors as identifiers in strict mode.
  if ctx and ctx.in_strict and STRICT_RESERVED_WORDS[tok.value] then
    parse_error(
      string.format("Unexpected strict mode reserved word '%s'", tok.value),
      tok.line,
      tok.col
    )
  end
  return tok
end

--- @param expr (table) AST expression node
--- @param tok (table) The ++ or -- token
local function check_update_target(expr, tok)
  if not ast.is_valid_update_target(expr) then
    parse_error(
      "Invalid update target: cannot use " .. tok.type .. " on this expression",
      tok.line,
      tok.col
    )
  end
end

local function check_strict_duplicate_params(params)
  local seen = {}
  for _, p in ipairs(params) do
    local name
    if p.type == "Identifier" then
      name = p.name
    elseif p.type == "AssignmentPattern" and p.left.type == "Identifier" then
      name = p.left.name
    elseif p.type == "RestElement" and p.argument.type == "Identifier" then
      name = p.argument.name
    end
    if name then
      if seen[name] then
        parse_error(
          "Duplicate parameter name '" .. name .. "' not allowed in strict mode",
          p.line or 0,
          p.col or 0
        )
      end
      seen[name] = true
    end
  end
end

local function is_simple_parameter_list(params)
  for _, p in ipairs(params) do
    if p.type ~= "Identifier" then
      return false
    end
  end
  return true
end

local function check_non_simple_params_strict(params, has_directive, saved_strict)
  if (saved_strict or has_directive) and not is_simple_parameter_list(params) then
    parse_error("Illegal 'use strict' directive in function with non-simple parameter list", 0, 0)
  end
end

-- ============================================================================
-- PARSER
-- ============================================================================
-- Top-down recursive descent parser with Pratt parsing for expressions.
--
-- Architecture:
--   M.parse(source)
--     -> tokenize(source) -> make_token_stream(tokens) -> parse_statement*
--
-- Statements are dispatched by the first token (let/const, if, while, etc).
-- Expressions use precedence climbing (Pratt parsing) with a precedence table.
--
-- Parse functions are stored in a late-binding dispatch table P, so mutual
-- recursion works without forward declarations (table fields resolve at call time).

local P = {}

local function make_context()
  return {
    loop_depth = 0,
    switch_depth = 0,
    label_stack = {},
    in_strict = false,
  }
end

local function label_push(ctx, name, is_iteration)
  ctx.label_stack[#ctx.label_stack + 1] = { name = name, is_iteration = is_iteration }
end

local function label_pop(ctx)
  ctx.label_stack[#ctx.label_stack] = nil
end

local function label_find(ctx, name)
  for i = #ctx.label_stack, 1, -1 do
    if ctx.label_stack[i].boundary then
      return nil
    end
    if ctx.label_stack[i].name == name then
      return ctx.label_stack[i]
    end
  end
  return nil
end

local function label_has_duplicate(ctx, name)
  for i = #ctx.label_stack, 1, -1 do
    if ctx.label_stack[i].boundary then
      return false
    end
    if ctx.label_stack[i].name == name then
      return true
    end
  end
  return false
end

local function label_push_boundary(ctx)
  ctx.label_stack[#ctx.label_stack + 1] = { boundary = true }
end

local function label_pop_boundary(ctx)
  for i = #ctx.label_stack, 1, -1 do
    if ctx.label_stack[i].boundary then
      ctx.label_stack[i] = nil
      -- also remove any nil entries at the end
      while #ctx.label_stack > 0 and ctx.label_stack[#ctx.label_stack] == nil do
        ctx.label_stack[#ctx.label_stack] = nil
      end
      return
    end
  end
end

local function parse_function_body(ctx, stream)
  local lbrace = stream.consume(TOKEN.LBRACE)
  local body = {}
  local found_strict = false
  local in_prologue = true
  while not stream.is(TOKEN.RBRACE) and not stream.eof() do
    local stmt = P.statement(ctx, stream)
    table.insert(body, stmt)
    if in_prologue then
      if
        stmt.type == ast.TYPE_EXPRESSION_STATEMENT
        and stmt.expression.type == ast.TYPE_STRING_LITERAL
      then
        if
          stmt.expression.value == "use strict"
          and not found_strict
          and not stmt.expression.escaped
        then
          found_strict = true
          ctx.in_strict = true
        end
      else
        in_prologue = false
      end
    end
  end
  stream.consume(TOKEN.RBRACE)
  return ast.block_statement(body, lbrace), found_strict
end

local function lookahead_is_iteration(stream)
  local offset = 0
  while true do
    local tok = stream.peek_n(offset + 1)
    if tok.type == TOKEN.FOR or tok.type == TOKEN.WHILE or tok.type == TOKEN.DO then
      return true
    end
    local next_tok = stream.peek_n(offset + 2)
    if tok.type == TOKEN.IDENTIFIER and next_tok.type == TOKEN.COLON then
      offset = offset + 2
    else
      return false
    end
  end
end

--- Parse JavaScript source into an AST.
-- @param source (string) JavaScript source code
-- @return ast (table) The AST root node (Program)
-- @return err (string) Error message if parsing failed
local function parse_program_body(ctx, stream)
  local stmts = {}
  local in_prologue = true
  local found_strict = false
  while not stream.eof() do
    local stmt = P.statement(ctx, stream)
    table.insert(stmts, stmt)
    if in_prologue then
      if
        stmt.type == ast.TYPE_EXPRESSION_STATEMENT
        and stmt.expression.type == ast.TYPE_STRING_LITERAL
      then
        if
          stmt.expression.value == "use strict"
          and not found_strict
          and not stmt.expression.escaped
        then
          found_strict = true
          ctx.in_strict = true
        end
      else
        in_prologue = false
      end
    end
  end
  local program = { type = ast.TYPE_PROGRAM, body = stmts, line = 1, col = 1 }
  program.strict = found_strict or ctx.in_strict
  return program
end

function M.parse(source, opts)
  opts = opts or {}
  local tokens, tokenize_err = tokenize(source)
  if not tokens then
    return nil, tokenize_err
  end

  local stream = make_token_stream(tokens)
  local ctx = make_context()
  if opts.strict then
    ctx.in_strict = true
  end

  local ok, result = pcall(function()
    return parse_program_body(ctx, stream)
  end)

  if ok then
    return result
  end
  if is_parse_error(result) then
    return nil, result
  end
  return nil, make_parse_error(tostring(result), 0, 0)
end

--- Parse a pre-built token array into an AST.
-- Bypasses tokenization — takes the token array directly.
-- Useful for testing parser grammar rules in isolation from the tokenizer,
-- or for feeding tokens from an alternative source.
-- @param tokens (table) Array of token tables {type, value?, line, col}
-- @return ast (table) The AST root node (Program)
-- @return err (string) Error message if parsing failed
function M.parse_tokens(tokens)
  local stream = make_token_stream(tokens)
  local ctx = make_context()

  local ok, result = pcall(function()
    return parse_program_body(ctx, stream)
  end)

  if ok then
    return result
  end
  if is_parse_error(result) then
    return nil, result
  end
  return nil, make_parse_error(tostring(result), 0, 0)
end

-- ============================================================================
-- BANNED KEYWORD CHECK
-- ============================================================================

-- Keywords that tokenize normally but are rejected in expression/statement context.
-- These are valid JS but outside this subset's scope.
local BANNED_KEYWORDS = {
  [TOKEN.ASYNC] = "async",
  [TOKEN.AWAIT] = "await",
}

--- Check if the current token is a banned keyword and return an error message.
-- @param stream (table) Token stream
-- @return (string|nil) Error message if banned keyword found, nil otherwise
local function check_banned(stream)
  local token = stream.peek()
  local kw = BANNED_KEYWORDS[token.type]
  if kw then
    return make_parse_error(string.format("'%s' is not supported", kw), token.line, token.col)
  end
  return nil
end

-- ============================================================================
-- STATEMENT PARSERS
-- ============================================================================

local consume_asi_semicolon

--- Dispatch to the correct statement parser based on the current token.
-- Falls through to expression statement for anything unrecognized.
-- Semicolons are optional — consumed if present, no error if absent.
-- @param stream (table) Token stream
-- @return (table|nil) AST node, or nil on error
-- @return (string|nil) Error message if parsing failed
function P.statement(ctx, stream)
  if stream.is(TOKEN.LET) or stream.is(TOKEN.VAR) or stream.is(TOKEN.CONST) then
    return P.variable_declaration(ctx, stream)
  elseif stream.is(TOKEN.IF) then
    return P.if_statement(ctx, stream)
  elseif stream.is(TOKEN.WHILE) then
    return P.while_statement(ctx, stream)
  elseif stream.is(TOKEN.DO) then
    return P.do_while_statement(ctx, stream)
  elseif stream.is(TOKEN.FOR) then
    return P.for_statement(ctx, stream)
  elseif stream.is(TOKEN.THROW) then
    return P.throw_statement(ctx, stream)
  elseif stream.is(TOKEN.TRY) then
    return P.try_statement(ctx, stream)
  elseif stream.is(TOKEN.FUNCTION) then
    return P.function_declaration(ctx, stream)
  elseif stream.is(TOKEN.CLASS) then
    return P.class_declaration(ctx, stream)
  elseif stream.is(TOKEN.RETURN) then
    return P.return_statement(ctx, stream)
  elseif stream.is(TOKEN.SWITCH) then
    return P.switch_statement(ctx, stream)
  elseif stream.is(TOKEN.BREAK) then
    return P.break_statement(ctx, stream)
  elseif stream.is(TOKEN.CONTINUE) then
    return P.continue_statement(ctx, stream)
  elseif stream.is(TOKEN.LBRACE) then
    return P.block_statement(ctx, stream)
  elseif stream.is(TOKEN.SEMICOLON) then
    local tok = stream.advance()
    return ast.empty_statement(tok)
  elseif stream.is(TOKEN.IDENTIFIER) and stream.peek_n(2).type == TOKEN.COLON then
    return P.labelled_statement(ctx, stream)
  else
    local banned_err = check_banned(stream)
    if banned_err then
      error(banned_err, 0)
    end
    local expr_token = stream.peek()
    local expr = P.expression(ctx, stream)
    consume_asi_semicolon(stream)
    return ast.expression_statement(expr, expr_token)
  end
end

--- Parse a block: { stmt1; stmt2; ... }
-- Consumes the opening and closing braces.
function P.block_statement(ctx, stream)
  local lbrace = stream.consume(TOKEN.LBRACE)
  local body = {}
  while not stream.is(TOKEN.RBRACE) and not stream.eof() do
    table.insert(body, P.statement(ctx, stream))
  end
  stream.consume(TOKEN.RBRACE)
  return ast.block_statement(body, lbrace)
end

--- Parse variable declaration: let/const/var x = expr, y = expr;
-- Supports multiple declarators separated by commas.
-- Semicolon is optional.
-- @param stream (table) Token stream
-- @param no_in (boolean|nil) If true, suppress 'in' in initializer expressions
function P.variable_declaration(ctx, stream, no_in, for_loop)
  local kind_token = stream.peek()
  local kind
  if kind_token.type == TOKEN.LET then
    stream.advance()
    kind = "let"
  elseif kind_token.type == TOKEN.VAR then
    stream.advance()
    kind = "var"
  elseif kind_token.type == TOKEN.CONST then
    stream.advance()
    kind = "const"
  else
    stream.consume(TOKEN.LET)
    kind = "let"
  end

  local declarations = {}
  while true do
    local decl = P.variable_declarator(ctx, stream, no_in, for_loop)
    table.insert(declarations, decl)
    if not stream.is(TOKEN.COMMA) then
      break
    end
    stream.advance()
  end

  if stream.is(TOKEN.SEMICOLON) then
    stream.advance()
  end

  return ast.variable_declaration(kind, declarations, kind_token)
end

--- Parse a single variable declarator: name or name = init
-- Supports destructuring: let [a, b] = arr; let {x, y} = obj;
-- @param stream (table) Token stream
-- @param no_in (boolean|nil) If true, suppress 'in' in initializer expression
function P.variable_declarator(ctx, stream, no_in, for_loop)
  local token = stream.peek()
  local name
  if token.type == TOKEN.LBRACE then
    name = P.object_pattern(ctx, stream)
  elseif token.type == TOKEN.LBRACKET then
    name = P.array_pattern(ctx, stream)
  else
    consume_identifier(stream, ctx)
    name = ast.identifier(token.value, token)
  end

  local init = nil
  if stream.is(TOKEN.ASSIGN) then
    stream.advance()
    init = P.assignment_expression(ctx, stream, no_in)
  end

  if
    not init
    and not for_loop
    and (name.type == ast.TYPE_OBJECT_PATTERN or name.type == ast.TYPE_ARRAY_PATTERN)
  then
    parse_error("Missing initializer in destructuring declaration", token.line, token.col)
  end

  return ast.variable_declarator(name, init, token)
end

function P.object_pattern(ctx, stream)
  local lbrace = stream.consume(TOKEN.LBRACE)
  local properties = {}

  while not stream.is(TOKEN.RBRACE) and not stream.eof() do
    if stream.is(TOKEN.ELLIPSIS) then
      local ellipsis = stream.advance()
      local id_token = consume_identifier(stream, ctx)
      properties[#properties + 1] =
        ast.rest_element(ast.identifier(id_token.value, id_token), ellipsis)
      if not stream.is(TOKEN.RBRACE) then
        parse_error("Rest element must be last element", stream.peek().line, stream.peek().col)
      end
      break
    else
      local key, computed, key_token
      if stream.is(TOKEN.LBRACKET) then
        stream.advance()
        key = P.assignment_expression(ctx, stream)
        stream.consume(TOKEN.RBRACKET)
        computed = true
      else
        key_token = stream.consume_property_name()
        key = ast.identifier(property_name_value(key_token), key_token)
        computed = false
      end

      if stream.is(TOKEN.COLON) then
        stream.advance()
        local value = P.binding_element(ctx, stream)
        properties[#properties + 1] = ast.property(key, value, computed, key_token or key, false)
      elseif key_token and key_token.type == TOKEN.NUMBER then
        parse_error(
          "Expected ':' after numeric property key",
          stream.peek().line,
          stream.peek().col
        )
      elseif not computed and stream.is(TOKEN.ASSIGN) then
        check_escaped_reserved(key_token, ctx)
        stream.advance()
        local default_expr = P.assignment_expression(ctx, stream)
        properties[#properties + 1] = ast.property(
          key,
          ast.assignment_pattern(ast.identifier(key.name, key_token), default_expr, key_token),
          false,
          key_token,
          true
        )
      elseif not computed then
        check_escaped_reserved(key_token, ctx)
        properties[#properties + 1] =
          ast.property(key, ast.identifier(key.name, key_token), false, key_token, true)
      else
        parse_error("Expected ':' after computed property", stream.peek().line, stream.peek().col)
      end
    end

    if not stream.is(TOKEN.COMMA) then
      break
    end
    stream.advance()
  end

  stream.consume(TOKEN.RBRACE)
  return ast.object_pattern(properties, lbrace)
end

function P.array_pattern(ctx, stream)
  local lbracket = stream.consume(TOKEN.LBRACKET)
  local elements = {}
  local idx = 1

  while not stream.is(TOKEN.RBRACKET) and not stream.eof() do
    if stream.is(TOKEN.COMMA) then
      elements[idx] = nil
      idx = idx + 1
      stream.advance()
    elseif stream.is(TOKEN.ELLIPSIS) then
      local ellipsis = stream.advance()
      local argument = P.binding_element(ctx, stream)
      elements[idx] = ast.rest_element(argument, ellipsis)
      idx = idx + 1
      if not stream.is(TOKEN.RBRACKET) then
        parse_error("Rest element must be last element", stream.peek().line, stream.peek().col)
      end
    else
      local elem = P.binding_element(ctx, stream)
      elements[idx] = elem
      idx = idx + 1
      if stream.is(TOKEN.COMMA) then
        stream.advance()
      end
    end
  end

  stream.consume(TOKEN.RBRACKET)
  local result = ast.array_pattern(elements, lbracket)
  result.count = idx - 1
  return result
end

function P.binding_element(ctx, stream)
  local token = stream.peek()
  local node
  if token.type == TOKEN.LBRACE then
    node = P.object_pattern(ctx, stream)
  elseif token.type == TOKEN.LBRACKET then
    node = P.array_pattern(ctx, stream)
  else
    consume_identifier(stream, ctx)
    node = ast.identifier(token.value, token)
  end
  if stream.is(TOKEN.ASSIGN) then
    local assign_tok = stream.advance()
    local default_expr = P.assignment_expression(ctx, stream)
    return ast.assignment_pattern(node, default_expr, assign_tok)
  end
  return node
end

local function labelled_function_decl(stmt)
  if stmt.type == ast.TYPE_LABELLED_STATEMENT then
    return labelled_function_decl(stmt.body)
  end
  if stmt.type == ast.TYPE_FUNCTION_DECLARATION then
    return stmt
  end
  return nil
end

--- Parse if/else: if (test) consequent [else alternate]
-- The consequent and alternate are single statements (can be blocks).
-- Per Annex B.3.3, bare FunctionDeclarations are wrapped in a synthetic BlockStatement.
function P.if_statement(ctx, stream)
  local kw = stream.consume(TOKEN.IF)
  stream.consume(TOKEN.LPAREN)
  local test = P.expression(ctx, stream)
  stream.consume(TOKEN.RPAREN)

  local consequent = P.statement(ctx, stream)

  local alternate = nil
  if stream.is(TOKEN.ELSE) then
    stream.advance()
    alternate = P.statement(ctx, stream)
  end

  if consequent.type == ast.TYPE_FUNCTION_DECLARATION then
    consequent = ast.block_statement({ consequent }, kw)
  end
  if alternate and alternate.type == ast.TYPE_FUNCTION_DECLARATION then
    alternate = ast.block_statement({ alternate }, kw)
  end

  local fn_decl = labelled_function_decl(consequent)
  if fn_decl then
    parse_error(
      "In non-strict mode code, functions can only be declared at top level, inside a block, or as the body of an if statement",
      fn_decl.line,
      fn_decl.col
    )
  end
  if alternate then
    local fn_decl2 = labelled_function_decl(alternate)
    if fn_decl2 then
      parse_error(
        "In non-strict mode code, functions can only be declared at top level, inside a block, or as the body of an if statement",
        fn_decl2.line,
        fn_decl2.col
      )
    end
  end

  return ast.if_statement(test, consequent, alternate, kw)
end

--- Parse while: while (test) body
function P.while_statement(ctx, stream)
  local kw = stream.consume(TOKEN.WHILE)
  stream.consume(TOKEN.LPAREN)
  local test = P.expression(ctx, stream)
  stream.consume(TOKEN.RPAREN)
  ctx.loop_depth = ctx.loop_depth + 1
  local body = P.statement(ctx, stream)
  ctx.loop_depth = ctx.loop_depth - 1
  local fn_decl = labelled_function_decl(body)
  if fn_decl then
    parse_error(
      "In non-strict mode code, functions can only be declared at top level, inside a block, or as the body of an if statement",
      fn_decl.line,
      fn_decl.col
    )
  end
  return ast.while_statement(test, body, kw)
end

--- Parse do...while: do body while (test);
-- Body always executes at least once. Semicolon after is optional.
-- @param stream (table) Token stream
-- @return (table|nil) DoWhileStatement AST node, or nil on error
-- @return (string|nil) Error message if parsing failed
function P.do_while_statement(ctx, stream)
  local kw = stream.consume(TOKEN.DO)
  ctx.loop_depth = ctx.loop_depth + 1
  local body = P.statement(ctx, stream)
  ctx.loop_depth = ctx.loop_depth - 1
  local fn_decl = labelled_function_decl(body)
  if fn_decl then
    parse_error(
      "In non-strict mode code, functions can only be declared at top level, inside a block, or as the body of an if statement",
      fn_decl.line,
      fn_decl.col
    )
  end
  stream.consume(TOKEN.WHILE)
  stream.consume(TOKEN.LPAREN)
  local test = P.expression(ctx, stream)
  stream.consume(TOKEN.RPAREN)
  consume_asi_semicolon(stream)
  return ast.do_while_statement(body, test, kw)
end

local coerce_to_pattern

local function validate_rest_last(items, count, line, col)
  local found_rest = false
  for i = 1, count or #items do
    if items[i] and items[i].type == ast.TYPE_REST_ELEMENT then
      if found_rest then
        parse_error("Unexpected token '...'", line or 0, col or 0)
      end
      found_rest = true
    elseif found_rest then
      parse_error("Rest element must be last element", line or 0, col or 0)
    end
  end
end

local function make_pattern_element(node)
  if node == nil then
    return nil
  elseif node.type == ast.TYPE_SPREAD_ELEMENT then
    return ast.rest_element(coerce_to_pattern(node.argument), node)
  elseif node.type == ast.TYPE_IDENTIFIER then
    return node
  elseif node.type == ast.TYPE_ASSIGNMENT_PATTERN then
    return node
  elseif node.type == ast.TYPE_BINARY_EXPRESSION and node.operator == "=" then
    return ast.assignment_pattern(coerce_to_pattern(node.left), node.right, node)
  else
    return coerce_to_pattern(node)
  end
end

coerce_to_pattern = function(node)
  if node.type == ast.TYPE_ARRAY_EXPRESSION then
    local elements = {}
    local count = node.count or #node.elements
    for i = 1, count do
      elements[i] = make_pattern_element(node.elements[i])
    end
    local result = ast.array_pattern(elements, node)
    result.count = count
    validate_rest_last(elements, count, node.line, node.col)
    return result
  elseif node.type == ast.TYPE_OBJECT_EXPRESSION then
    local properties = {}
    for _, prop_node in ipairs(node.properties) do
      if prop_node.type == ast.TYPE_SPREAD_ELEMENT then
        properties[#properties + 1] =
          ast.rest_element(coerce_to_pattern(prop_node.argument), prop_node)
      else
        properties[#properties + 1] = ast.property(
          prop_node.key,
          make_pattern_element(prop_node.value),
          prop_node.computed,
          prop_node,
          prop_node.shorthand
        )
      end
    end
    validate_rest_last(properties, nil, node.line, node.col)
    return ast.object_pattern(properties, node)
  end
  return node
end

local function validate_lhs_assignment_target(expr, loop_kind, line, col)
  local t = expr.type
  if t == ast.TYPE_IDENTIFIER then
    return
  end
  if t == ast.TYPE_MEMBER_EXPRESSION then
    return
  end
  if t == ast.TYPE_ARRAY_PATTERN then
    return
  end
  if t == ast.TYPE_OBJECT_PATTERN then
    return
  end
  parse_error("Invalid left-hand side in for-" .. loop_kind .. " loop", line, col)
end

local function collect_bound_names(node, names)
  names = names or {}
  if not node then
    return names
  end
  local t = node.type
  if t == ast.TYPE_IDENTIFIER then
    names[#names + 1] = node.name
  elseif t == ast.TYPE_ARRAY_PATTERN then
    local count = node.count or #node.elements
    for i = 1, count do
      collect_bound_names(node.elements[i], names)
    end
  elseif t == ast.TYPE_OBJECT_PATTERN then
    for _, prop in ipairs(node.properties) do
      if prop.type == ast.TYPE_PROPERTY then
        collect_bound_names(prop.value, names)
      elseif prop.type == ast.TYPE_REST_ELEMENT then
        collect_bound_names(prop.argument, names)
      end
    end
  elseif t == ast.TYPE_ASSIGNMENT_PATTERN then
    collect_bound_names(node.left, names)
  elseif t == ast.TYPE_REST_ELEMENT then
    collect_bound_names(node.argument, names)
  end
  return names
end

local function check_for_declaration_no_duplicates(left, line, col)
  local decl = left.declarations[1]
  local names = collect_bound_names(decl.name)
  local seen = {}
  for _, name in ipairs(names) do
    if seen[name] then
      parse_error("Duplicate binding '" .. name .. "' in for-loop", line, col)
    end
    seen[name] = true
  end
end

--- Parse for statement: dispatches between for...of, for...in, and C-style for(;;).
function P.for_statement(ctx, stream)
  local kw = stream.consume(TOKEN.FOR)
  stream.consume(TOKEN.LPAREN)

  if stream.is(TOKEN.SEMICOLON) then
    return P.c_style_for(ctx, stream, nil, kw)
  end

  local is_let_as_identifier = false

  if stream.is(TOKEN.LET) then
    local next_tok = stream.peek_n(2)
    if next_tok.type == TOKEN.OF then
      local let_tok = stream.peek()
      parse_error("for-of loop: 'let' is not a valid left-hand side", let_tok.line, let_tok.col)
    elseif
      next_tok.type ~= TOKEN.LBRACKET
      and next_tok.type ~= TOKEN.LBRACE
      and next_tok.type ~= TOKEN.IDENTIFIER
    then
      is_let_as_identifier = true
    end
  end

  if
    stream.is(TOKEN.VAR)
    or stream.is(TOKEN.CONST)
    or (stream.is(TOKEN.LET) and not is_let_as_identifier)
  then
    local decl = P.variable_declaration(ctx, stream, true, true)

    if stream.is(TOKEN.OF) then
      return P.for_of_from_left(ctx, stream, decl, kw)
    end

    if stream.is(TOKEN.IN) then
      return P.for_in_from_left(ctx, stream, decl, kw)
    end

    for _, d in ipairs(decl.declarations) do
      if
        not d.init
        and (d.name.type == ast.TYPE_ARRAY_PATTERN or d.name.type == ast.TYPE_OBJECT_PATTERN)
      then
        parse_error("Missing initializer in destructuring declaration", d.line, d.col)
      end
    end

    return P.c_style_for_from_test(ctx, stream, decl, kw)
  end

  local expr_token = stream.peek()
  local expr = P.expression(ctx, stream, true)

  if stream.is(TOKEN.OF) then
    expr = coerce_to_pattern(expr)
    validate_lhs_assignment_target(expr, "of", expr_token.line, expr_token.col)
    stream.consume(TOKEN.OF)
    local right = P.expression(ctx, stream)
    stream.consume(TOKEN.RPAREN)
    ctx.loop_depth = ctx.loop_depth + 1
    local body = P.statement(ctx, stream)
    ctx.loop_depth = ctx.loop_depth - 1
    return ast.for_of_statement(expr, right, body, kw)
  end

  if stream.is(TOKEN.IN) then
    expr = coerce_to_pattern(expr)
    validate_lhs_assignment_target(expr, "in", expr_token.line, expr_token.col)
    stream.consume(TOKEN.IN)
    local right = P.expression(ctx, stream)
    stream.consume(TOKEN.RPAREN)
    ctx.loop_depth = ctx.loop_depth + 1
    local body = P.statement(ctx, stream)
    ctx.loop_depth = ctx.loop_depth - 1
    return ast.for_in_statement(expr, right, body, kw)
  end

  local init = ast.expression_statement(expr, expr_token)
  stream.consume(TOKEN.SEMICOLON)
  return P.c_style_for_from_test(ctx, stream, init, kw)
end

--- Parse C-style for loop starting from the first semicolon (no init clause).
-- @param stream (table) Token stream
-- @param init (table|nil) Initialization expression or nil
-- @return (table|nil) ForStatement AST node, or nil on error
function P.c_style_for(ctx, stream, init, kw)
  stream.consume(TOKEN.SEMICOLON)
  return P.c_style_for_from_test(ctx, stream, init, kw)
end

--- Parse C-style for loop test and update clauses after init has been consumed.
-- @param stream (table) Token stream
-- @param init (table|nil) Initialization expression or VariableDeclaration
-- @return (table|nil) ForStatement AST node, or nil on error
function P.c_style_for_from_test(ctx, stream, init, kw)
  local test
  if not stream.is(TOKEN.SEMICOLON) then
    test = P.expression(ctx, stream)
  end
  stream.consume(TOKEN.SEMICOLON)

  local update
  if not stream.is(TOKEN.RPAREN) then
    update = P.expression(ctx, stream)
  end
  stream.consume(TOKEN.RPAREN)

  ctx.loop_depth = ctx.loop_depth + 1
  local body = P.statement(ctx, stream)
  ctx.loop_depth = ctx.loop_depth - 1
  local fn_decl = labelled_function_decl(body)
  if fn_decl then
    parse_error(
      "In non-strict mode code, functions can only be declared at top level, inside a block, or as the body of an if statement",
      fn_decl.line,
      fn_decl.col
    )
  end
  return ast.for_statement(init, test, update, body, kw)
end

--- Parse for...of loop after the left-hand variable declaration has been consumed.
-- @param stream (table) Token stream
-- @param left (table) VariableDeclaration for the loop variable
-- @return (table|nil) ForOfStatement AST node, or nil on error
-- @return (string|nil) Error message if parsing failed
function P.for_of_from_left(ctx, stream, left, kw)
  if #left.declarations ~= 1 then
    parse_error("for-of loop requires a single variable", stream.peek().line, stream.peek().col)
  end
  if left.declarations[1].init ~= nil then
    parse_error(
      "for-of loop variable cannot have an initializer",
      stream.peek().line,
      stream.peek().col
    )
  end
  if left.kind ~= "var" then
    check_for_declaration_no_duplicates(left, stream.peek().line, stream.peek().col)
  end
  stream.consume(TOKEN.OF)
  local right = P.expression(ctx, stream)
  stream.consume(TOKEN.RPAREN)
  ctx.loop_depth = ctx.loop_depth + 1
  local body = P.statement(ctx, stream)
  ctx.loop_depth = ctx.loop_depth - 1
  local fn_decl = labelled_function_decl(body)
  if fn_decl then
    parse_error(
      "In non-strict mode code, functions can only be declared at top level, inside a block, or as the body of an if statement",
      fn_decl.line,
      fn_decl.col
    )
  end
  return ast.for_of_statement(left, right, body, kw)
end

--- Parse for...in loop after the left-hand variable declaration has been consumed.
-- Validates that there is exactly one declarator with no initializer.
-- @param stream (table) Token stream
-- @param left (table) VariableDeclaration for the loop variable
-- @return (table|nil) ForInStatement AST node, or nil on error
-- @return (string|nil) Error message if parsing failed
function P.for_in_from_left(ctx, stream, left, kw)
  if #left.declarations ~= 1 then
    parse_error("for-in loop requires a single variable", stream.peek().line, stream.peek().col)
  end
  if left.declarations[1].init ~= nil then
    parse_error(
      "for-in loop variable cannot have an initializer",
      stream.peek().line,
      stream.peek().col
    )
  end
  if left.kind ~= "var" then
    check_for_declaration_no_duplicates(left, stream.peek().line, stream.peek().col)
  end
  stream.consume(TOKEN.IN)
  local right = P.expression(ctx, stream)
  stream.consume(TOKEN.RPAREN)
  ctx.loop_depth = ctx.loop_depth + 1
  local body = P.statement(ctx, stream)
  ctx.loop_depth = ctx.loop_depth - 1
  local fn_decl = labelled_function_decl(body)
  if fn_decl then
    parse_error(
      "In non-strict mode code, functions can only be declared at top level, inside a block, or as the body of an if statement",
      fn_decl.line,
      fn_decl.col
    )
  end
  return ast.for_in_statement(left, right, body, kw)
end

local function line_terminator_before(stream, prev_token)
  local next_token = stream.peek()
  return next_token.line > prev_token.line
end

consume_asi_semicolon = function(stream)
  if stream.is(TOKEN.SEMICOLON) then
    stream.advance()
    return
  end
  if stream.is(TOKEN.RBRACE) or stream.eof() then
    return
  end
  local prev = stream.prev()
  local next_tok = stream.peek()
  if next_tok.line > prev.line then
    return
  end
  parse_error(string.format("Unexpected token '%s'", next_tok.type), next_tok.line, next_tok.col)
end

--- Parse throw: throw expression;
function P.throw_statement(ctx, stream)
  local kw = stream.consume(TOKEN.THROW)
  if line_terminator_before(stream, kw) then
    parse_error("Illegal newline after throw", kw.line, kw.col)
  end
  local argument = P.expression(ctx, stream)
  consume_asi_semicolon(stream)
  return ast.throw_statement(argument, kw)
end

--- Parse try/catch/finally: try { ... } catch (param) { ... } finally { ... }
-- At least one of catch or finally must be present.
function P.try_statement(ctx, stream)
  local kw = stream.consume(TOKEN.TRY)
  local block = P.block_statement(ctx, stream)

  local handler = nil
  if stream.is(TOKEN.CATCH) then
    local catch_kw = stream.advance()
    local param = nil
    if stream.is(TOKEN.LPAREN) then
      stream.advance()
      param = P.binding_element(ctx, stream)
      stream.consume(TOKEN.RPAREN)
    end
    local catch_body = P.block_statement(ctx, stream)
    handler = ast.catch_clause(param, catch_body, catch_kw)
  end

  local finalizer = nil
  if stream.is(TOKEN.FINALLY) then
    stream.advance()
    finalizer = P.block_statement(ctx, stream)
  end

  if not handler and not finalizer then
    parse_error("Expected catch or finally after try block", stream.peek().line, stream.peek().col)
  end

  return ast.try_statement(block, handler, finalizer, kw)
end

--- Parse function declaration: function name(params) { body }
-- Always has a name (unlike function expressions which can be anonymous).
function P.function_declaration(ctx, stream)
  local kw = stream.consume(TOKEN.FUNCTION)
  local name_token = consume_identifier(stream, ctx)
  local name = name_token.value

  stream.consume(TOKEN.LPAREN)
  local params = P.parameters(ctx, stream)
  stream.consume(TOKEN.RPAREN)

  local saved_loop, saved_switch, saved_strict = ctx.loop_depth, ctx.switch_depth, ctx.in_strict
  ctx.loop_depth, ctx.switch_depth = 0, 0
  label_push_boundary(ctx)
  local body, has_directive = parse_function_body(ctx, stream)
  label_pop_boundary(ctx)
  ctx.loop_depth, ctx.switch_depth, ctx.in_strict = saved_loop, saved_switch, saved_strict
  if saved_strict or has_directive then
    check_strict_duplicate_params(params)
  end
  check_non_simple_params_strict(params, has_directive, saved_strict)
  local node = ast.function_declaration(name, params, body, kw)
  node.strict = saved_strict or has_directive
  return node
end

--- Parse class body: { constructor(){} method(){} static fn(){} }
-- Disambiguates static modifier from method named "static": static foo() is a
-- static method, static() is a regular method named "static".
-- @param stream (table) Token stream
-- @return (table) Array of MethodDefinition nodes
function P.class_body(ctx, stream)
  stream.consume(TOKEN.LBRACE)
  local methods = {}
  while not stream.is(TOKEN.RBRACE) and not stream.eof() do
    local is_static = false
    if stream.is(TOKEN.STATIC) then
      local next_tok = stream.peek_n(2)
      -- If next token after "static" is (, then "static" is the method name, not a modifier
      if next_tok and next_tok.type ~= TOKEN.LPAREN then
        stream.advance()
        is_static = true
      end
    end
    local key
    local key_token
    local kind = "method"
    if stream.is_property_name() then
      key_token = stream.advance()
      key = ast.identifier(property_name_value(key_token), key_token)
      if key_token.value == "constructor" then
        kind = "constructor"
      end
    elseif stream.is(TOKEN.STRING) then
      key_token = stream.advance()
      key = ast.string_literal(key_token.value, key_token)
    else
      parse_error("Expected method name in class body", stream.peek().line, stream.peek().col)
    end
    stream.consume(TOKEN.LPAREN)
    local params = P.parameters(ctx, stream)
    stream.consume(TOKEN.RPAREN)
    local saved_loop, saved_switch = ctx.loop_depth, ctx.switch_depth
    ctx.loop_depth, ctx.switch_depth = 0, 0
    label_push_boundary(ctx)
    local body = P.block_statement(ctx, stream)
    label_pop_boundary(ctx)
    ctx.loop_depth, ctx.switch_depth = saved_loop, saved_switch
    local fn = ast.function_expression(params, body, key_token)
    fn.is_method = true
    fn.strict = ctx.in_strict
    if kind == "constructor" then
      fn.is_method = false
    end
    local md = ast.method_definition(kind, key, fn, is_static, key_token)
    md.strict = true
    table.insert(methods, md)
  end
  stream.consume(TOKEN.RBRACE)
  return methods
end

--- Parse class declaration: class Name [extends Super] { body }
-- Always requires a name (unlike class expressions).
-- @param stream (table) Token stream
-- @return table ClassDeclaration AST node
function P.class_declaration(ctx, stream)
  local kw = stream.consume(TOKEN.CLASS)
  local name_token = consume_identifier(stream, ctx)
  local name = name_token.value
  local superClass = nil
  if stream.is(TOKEN.EXTENDS) then
    stream.advance()
    superClass = P.expression(ctx, stream)
  end
  local saved_strict = ctx.in_strict
  ctx.in_strict = true
  local body = P.class_body(ctx, stream)
  ctx.in_strict = saved_strict
  local node = ast.class_declaration(name, superClass, body, kw)
  node.strict = true
  return node
end

--- Parse class expression: class [Name] [extends Super] { body }
-- Name is optional and only consumed if followed by something other than (
-- (to disambiguate from a call expression in certain contexts).
-- @param stream (table) Token stream
-- @return table ClassExpression AST node
function P.class_expression(ctx, stream, tok)
  local kw = tok or stream.consume(TOKEN.CLASS)
  local name = nil
  if stream.is(TOKEN.IDENTIFIER) then
    local next_tok = stream.peek_n(2)
    if next_tok and next_tok.type ~= TOKEN.LPAREN then
      local name_token = stream.advance()
      name = name_token.value
    end
  end
  local superClass = nil
  if stream.is(TOKEN.EXTENDS) then
    stream.advance()
    superClass = P.expression(ctx, stream)
  end
  local saved_strict = ctx.in_strict
  ctx.in_strict = true
  local body = P.class_body(ctx, stream)
  ctx.in_strict = saved_strict
  local node = ast.class_expression(name, superClass, body, kw)
  node.strict = true
  return node
end

--- Parse return: return expression?;
-- Bare return (no expression) is allowed — argument will be nil.
-- Heuristic: if next token is ; or }, or on a different line (ASI restricted production).
function P.return_statement(ctx, stream)
  local kw = stream.consume(TOKEN.RETURN)
  local argument = nil
  if
    not line_terminator_before(stream, kw)
    and not stream.is(TOKEN.SEMICOLON)
    and not stream.is(TOKEN.RBRACE)
  then
    argument = P.expression(ctx, stream)
  end
  consume_asi_semicolon(stream)
  return ast.return_statement(argument, kw)
end

--- Parse switch: switch (expr) { case val: stmts default: stmts }
function P.switch_statement(ctx, stream)
  local kw = stream.consume(TOKEN.SWITCH)
  stream.consume(TOKEN.LPAREN)
  local discriminant = P.expression(ctx, stream)
  stream.consume(TOKEN.RPAREN)
  stream.consume(TOKEN.LBRACE)

  local cases = {}
  local has_default = false
  ctx.switch_depth = ctx.switch_depth + 1

  while not stream.is(TOKEN.RBRACE) and not stream.eof() do
    local test = nil
    local case_token

    if stream.is(TOKEN.CASE) then
      case_token = stream.advance()
      test = P.expression(ctx, stream)
    elseif stream.is(TOKEN.DEFAULT) then
      if has_default then
        parse_error("Duplicate default clause", stream.peek().line, stream.peek().col)
      end
      has_default = true
      case_token = stream.advance()
    else
      parse_error(
        string.format("Expected case or default, got %s", stream.peek().type),
        stream.peek().line,
        stream.peek().col
      )
    end

    stream.consume(TOKEN.COLON)

    local consequent = {}
    while
      not stream.is(TOKEN.CASE)
      and not stream.is(TOKEN.DEFAULT)
      and not stream.is(TOKEN.RBRACE)
      and not stream.eof()
    do
      table.insert(consequent, P.statement(ctx, stream))
    end

    table.insert(cases, ast.switch_case(test, consequent, case_token))
  end

  ctx.switch_depth = ctx.switch_depth - 1
  stream.consume(TOKEN.RBRACE)
  return ast.switch_statement(discriminant, cases, kw)
end

--- Parse break: break ;
function P.labelled_statement(ctx, stream)
  local label_tok = stream.advance()
  local label_name = label_tok.value
  if label_has_duplicate(ctx, label_name) then
    parse_error("duplicate label '" .. label_name .. "'", label_tok.line, label_tok.col)
  end
  stream.consume(TOKEN.COLON)
  local is_iteration = lookahead_is_iteration(stream)
  label_push(ctx, label_name, is_iteration)
  local body = P.statement(ctx, stream)
  local node = ast.labelled_statement(label_name, body, label_tok)
  label_pop(ctx)
  return node
end

function P.break_statement(ctx, stream)
  local kw = stream.consume(TOKEN.BREAK)
  local label
  if stream.is(TOKEN.IDENTIFIER) and not line_terminator_before(stream, kw) then
    label = stream.peek().value
    if not label_find(ctx, label) then
      parse_error("undefined label '" .. label .. "'", kw.line, kw.col)
    end
    stream.advance()
  end
  if not label and ctx.loop_depth == 0 and ctx.switch_depth == 0 then
    parse_error("break not allowed outside of loop or switch", kw.line, kw.col)
  end
  consume_asi_semicolon(stream)
  return ast.break_statement(kw, label)
end

--- Parse continue: continue ;
function P.continue_statement(ctx, stream)
  local kw = stream.consume(TOKEN.CONTINUE)
  if ctx.loop_depth == 0 then
    parse_error("continue not allowed outside of loop", kw.line, kw.col)
  end
  local label
  if stream.is(TOKEN.IDENTIFIER) and not line_terminator_before(stream, kw) then
    label = stream.peek().value
    local entry = label_find(ctx, label)
    if not entry then
      parse_error("undefined label '" .. label .. "'", kw.line, kw.col)
    end
    if entry and not entry.is_iteration then
      parse_error(
        "continue label '" .. label .. "' must target an iteration statement",
        kw.line,
        kw.col
      )
    end
    stream.advance()
  end
  consume_asi_semicolon(stream)
  return ast.continue_statement(kw, label)
end

--- Parse a comma-separated list of items.
-- @param stream (table) Token stream
-- @param close_token (number) Token type that ends the list
-- @param parse_fn (function) Function to parse each item; receives stream, returns item
-- @param allow_trailing (boolean|nil) If true, trailing comma before close_token is allowed
-- @return (table) Array of parsed items
local function parse_comma_list(ctx, stream, close_token, parse_fn, allow_trailing)
  local items = {}
  if not stream.is(close_token) then
    while true do
      local item = parse_fn(ctx, stream)
      table.insert(items, item)
      if not stream.is(TOKEN.COMMA) then
        break
      end
      stream.advance()
      if allow_trailing and stream.is(close_token) then
        break
      end
    end
  end
  return items
end

local function parse_param_item(ctx, s)
  if s.is(TOKEN.ELLIPSIS) then
    local ellipsis = s.advance()
    local argument
    if s.is(TOKEN.LBRACE) then
      argument = P.object_pattern(ctx, s)
    elseif s.is(TOKEN.LBRACKET) then
      argument = P.array_pattern(ctx, s)
    else
      local id_token = consume_identifier(s, ctx)
      argument = ast.identifier(id_token.value, id_token)
    end
    return ast.rest_element(argument, ellipsis)
  end
  local param
  if s.is(TOKEN.LBRACKET) then
    param = P.array_pattern(ctx, s)
  elseif s.is(TOKEN.LBRACE) then
    param = P.object_pattern(ctx, s)
  else
    local id_token = consume_identifier(s, ctx)
    param = ast.identifier(id_token.value, id_token)
  end
  if s.is(TOKEN.ASSIGN) then
    local assign_tok = s.advance()
    local default_expr = P.assignment_expression(ctx, s)
    return ast.assignment_pattern(param, default_expr, assign_tok)
  end
  return param
end

--- Parse a comma-separated list of identifier parameters.
-- Used by both function declarations and function expressions.
-- Assumes opening ( has been consumed; does NOT consume closing ).
function P.parameters(ctx, stream)
  local params = {}
  local found_rest = false
  if not stream.is(TOKEN.RPAREN) then
    while true do
      if found_rest then
        parse_error(
          "Rest parameter must be the last parameter",
          stream.peek().line,
          stream.peek().col
        )
      end
      local item = parse_param_item(ctx, stream)
      if item.type == ast.TYPE_REST_ELEMENT then
        found_rest = true
      end
      table.insert(params, item)
      if not stream.is(TOKEN.COMMA) then
        break
      end
      stream.advance()
      if found_rest then
        parse_error(
          "Rest parameter must be the last parameter",
          stream.peek().line,
          stream.peek().col
        )
      end
      if stream.is(TOKEN.RPAREN) then
        break
      end
    end
  end
  return params
end

-- ============================================================================
-- EXPRESSION PARSERS
-- ============================================================================
-- Uses Pratt parsing (top-down operator precedence) with nud/led tables:
--   pratt_expr(min_prec=0) -> nud handler for first token
--     -> loops while next token has a led handler with sufficient precedence
--
-- Precedence levels (higher = binds tighter):
--   6   unary ! -
--   5.5 ** (exponentiation, right-associative)
--   5   * / %
--   4   + -
--   3.5 << >> >>> (bitwise shifts)
--   3   < > <= >= in instanceof
--   2.9 === !== == != (equality)
--   2.75 & (bitwise AND)
--   2.5 ^ (bitwise XOR)
--   2.25 | (bitwise OR)
--   2   &&
--   1   ||
--   0.5 = += -= *= /= %= **= &= |= ^= <<= >>= >>>= (assignment, right-associative)
--
-- All binary operators except assignment, compound assignment, and ** are left-associative.

local PRECEDENCE = {
  [TOKEN.DOT] = 10,
  [TOKEN.LBRACKET] = 10,
  [TOKEN.LPAREN] = 10,
  [TOKEN.OPTIONAL_CHAIN] = 10,
  [TOKEN.NOT] = 6,
  [TOKEN.TILDE] = 6,
  [TOKEN.STARSTAR] = 5.5,
  [TOKEN.STAR] = 5,
  [TOKEN.SLASH] = 5,
  [TOKEN.PERCENT] = 5,
  [TOKEN.PLUS] = 4,
  [TOKEN.MINUS] = 4,
  [TOKEN.LEFT_SHIFT] = 3.5,
  [TOKEN.RIGHT_SHIFT] = 3.5,
  [TOKEN.UNSIGNED_RIGHT_SHIFT] = 3.5,
  [TOKEN.EQ] = 2.9,
  [TOKEN.NEQ] = 2.9,
  [TOKEN.LOOSE_EQ] = 2.9,
  [TOKEN.LOOSE_NEQ] = 2.9,
  [TOKEN.LT] = 3,
  [TOKEN.GT] = 3,
  [TOKEN.LTE] = 3,
  [TOKEN.GTE] = 3,
  [TOKEN.IN] = 3,
  [TOKEN.INSTANCEOF] = 3,
  [TOKEN.BITWISE_AND] = 2.75,
  [TOKEN.BITWISE_XOR] = 2.5,
  [TOKEN.BITWISE_OR] = 2.25,
  [TOKEN.AND] = 2,
  [TOKEN.OR] = 1,
  [TOKEN.NULLISH] = 1,
  [TOKEN.QUESTION] = 0.75,
  [TOKEN.ASSIGN] = 0.5,
  [TOKEN.PLUS_ASSIGN] = 0.5,
  [TOKEN.MINUS_ASSIGN] = 0.5,
  [TOKEN.STAR_ASSIGN] = 0.5,
  [TOKEN.STARSTAR_ASSIGN] = 0.5,
  [TOKEN.SLASH_ASSIGN] = 0.5,
  [TOKEN.PERCENT_ASSIGN] = 0.5,
  [TOKEN.BITWISE_AND_ASSIGN] = 0.5,
  [TOKEN.BITWISE_OR_ASSIGN] = 0.5,
  [TOKEN.BITWISE_XOR_ASSIGN] = 0.5,
  [TOKEN.LEFT_SHIFT_ASSIGN] = 0.5,
  [TOKEN.RIGHT_SHIFT_ASSIGN] = 0.5,
  [TOKEN.UNSIGNED_RIGHT_SHIFT_ASSIGN] = 0.5,
  [TOKEN.AND_ASSIGN] = 0.5,
  [TOKEN.OR_ASSIGN] = 0.5,
  [TOKEN.NULLISH_ASSIGN] = 0.5,
}

local nuds = {}
local leds = {}

local pratt_expr

local UNARY_PREFIX_OPS = {
  [TOKEN.NOT] = "!",
  [TOKEN.TILDE] = "~",
  [TOKEN.PLUS] = "+",
  [TOKEN.MINUS] = "-",
}

for tok_type, op_str in pairs(UNARY_PREFIX_OPS) do
  nuds[tok_type] = function(ctx, stream, tok)
    local argument = pratt_expr(ctx, stream, 6)
    return ast.unary_expression(op_str, argument, tok)
  end
end

nuds[TOKEN.INCREMENT] = function(ctx, stream, tok)
  local argument = pratt_expr(ctx, stream, 6)
  check_update_target(argument, tok)
  return ast.update_expression(tok.type, argument, true, tok)
end

nuds[TOKEN.DECREMENT] = function(ctx, stream, tok)
  local argument = pratt_expr(ctx, stream, 6)
  check_update_target(argument, tok)
  return ast.update_expression(tok.type, argument, true, tok)
end

nuds[TOKEN.DELETE] = function(ctx, stream, tok)
  local argument = pratt_expr(ctx, stream, 6)
  return ast.delete_expression(argument, tok)
end

nuds[TOKEN.TYPEOF] = function(ctx, stream, tok)
  local argument = pratt_expr(ctx, stream, 6)
  return ast.typeof_expression(argument, tok)
end

nuds[TOKEN.VOID] = function(ctx, stream, tok)
  local argument = pratt_expr(ctx, stream, 6)
  return ast.void_expression(argument, tok)
end

nuds[TOKEN.NEW] = function(ctx, stream, tok)
  local callee
  if stream.is(TOKEN.NEW) then
    callee = nuds[TOKEN.NEW](ctx, stream, stream.advance())
  else
    callee = pratt_expr(ctx, stream, 11)
  end
  while stream.is(TOKEN.DOT) or stream.is(TOKEN.LBRACKET) do
    if stream.is(TOKEN.DOT) then
      local dot = stream.advance()
      local prop_token = stream.consume_member_name()
      callee = ast.member_expression(
        callee,
        ast.identifier(property_name_value(prop_token), prop_token),
        false,
        dot
      )
    else
      local lbracket = stream.advance()
      local prop = P.assignment_expression(ctx, stream)
      stream.consume(TOKEN.RBRACKET)
      callee = ast.member_expression(callee, prop, true, lbracket)
    end
  end
  local args = {}
  if stream.is(TOKEN.LPAREN) then
    stream.advance()
    args = parse_comma_list(ctx, stream, TOKEN.RPAREN, P.maybe_spread, true)
    stream.consume(TOKEN.RPAREN)
  end
  return ast.new_expression(callee, args, tok)
end

nuds[TOKEN.NUMBER] = function(ctx, stream, tok)
  -- ECMA-262 §12.9 Early Errors:
  -- LegacyOctalIntegerLiteral and NonOctalDecimalIntegerLiteral are Syntax
  -- Errors when IsStrict(this production) is true.
  if ctx.in_strict then
    if tok.legacy_octal then
      parse_error("Legacy octal literals are not allowed in strict mode", tok.line, tok.col)
    end
    if tok.non_octal_decimal then
      parse_error("Non-octal decimal literals are not allowed in strict mode", tok.line, tok.col)
    end
  end
  if stream.is(TOKEN.DOT) and stream.peek_n(2).type == TOKEN.DOT then
    stream.advance()
    return ast.number_literal(tok.value, tok)
  end
  if tok.value % 1 == 0 and stream.is(TOKEN.DOT) then
    parse_error("Unexpected token after integer literal", stream.peek().line, stream.peek().col)
  end
  return ast.number_literal(tok.value, tok)
end

nuds[TOKEN.STRING] = function(ctx, stream, tok)
  return ast.string_literal(tok.value, tok)
end

nuds[TOKEN.BOOLEAN] = function(ctx, stream, tok)
  return ast.boolean_literal(tok.value, tok)
end

nuds[TOKEN.NULL] = function(ctx, stream, tok)
  return ast.null_literal(tok)
end

nuds[TOKEN.UNDEFINED] = function(ctx, stream, tok)
  return ast.undefined_literal(tok)
end

nuds[TOKEN.THIS] = function(ctx, stream, tok)
  return ast.this_expression(tok)
end

nuds[TOKEN.SUPER] = function(ctx, stream, tok)
  return ast.super_expression(tok)
end

nuds[TOKEN.IDENTIFIER] = function(ctx, stream, tok)
  check_escaped_reserved(tok, ctx)
  -- Reject strict-mode-only reserved words in expression position when in strict mode
  if ctx and ctx.in_strict and STRICT_RESERVED_WORDS[tok.value] then
    parse_error(
      string.format("Unexpected strict mode reserved word '%s'", tok.value),
      tok.line,
      tok.col
    )
  end

  local expr = ast.identifier(tok.value, tok)

  if stream.is(TOKEN.ARROW) then
    stream.advance()
    local saved_strict = ctx.in_strict
    local body, has_directive = P.arrow_function_body(ctx, stream)
    check_non_simple_params_strict({ expr }, has_directive, saved_strict)
    local node = ast.arrow_function_expression({ expr }, body, tok)
    node.strict = saved_strict or has_directive
    return node
  end

  return expr
end

nuds[TOKEN.LPAREN] = function(ctx, stream, tok)
  local depth = 0
  local n = 0
  local found_arrow = false

  while true do
    local t = stream.peek_n(n)
    if t.type == TOKEN.EOF then
      break
    end
    if t.type == TOKEN.LPAREN then
      depth = depth + 1
    elseif t.type == TOKEN.RPAREN then
      depth = depth - 1
    end
    if depth == 0 then
      if stream.peek_n(n + 1) and stream.peek_n(n + 1).type == TOKEN.ARROW then
        found_arrow = true
      end
      break
    end
    n = n + 1
  end

  if found_arrow then
    local arrow_token = tok
    local params = P.parameters(ctx, stream)
    stream.consume(TOKEN.RPAREN)
    stream.consume(TOKEN.ARROW)
    local saved_strict = ctx.in_strict
    local body, has_directive = P.arrow_function_body(ctx, stream)
    check_non_simple_params_strict(params, has_directive, saved_strict)
    local node = ast.arrow_function_expression(params, body, arrow_token)
    node.strict = saved_strict or has_directive
    return node
  else
    local expr = P.expression(ctx, stream)
    stream.consume(TOKEN.RPAREN)
    expr._parenthesized = true
    return expr
  end
end

nuds[TOKEN.LBRACKET] = function(ctx, stream, tok)
  return P.array_literal(ctx, stream, tok)
end

nuds[TOKEN.LBRACE] = function(ctx, stream, tok)
  return P.object_literal(ctx, stream, tok)
end

nuds[TOKEN.FUNCTION] = function(ctx, stream, tok)
  return P.function_expression(ctx, stream, tok)
end

nuds[TOKEN.CLASS] = function(ctx, stream, tok)
  return P.class_expression(ctx, stream, tok)
end

nuds[TOKEN.TEMPLATE_LITERAL] = function(ctx, stream, tok)
  local quasis = {}
  local expressions = {}
  for i, q in ipairs(tok.value.quasis) do
    local is_tail = (i == #tok.value.quasis)
    quasis[#quasis + 1] = ast.template_element(q, is_tail, tok)
  end
  for _, expr_src in ipairs(tok.value.expression_sources) do
    local expr_tokens = tokenize(expr_src)
    if not expr_tokens then
      parse_error("Failed to tokenize template expression", tok.line, tok.col)
    end
    local expr_stream = make_token_stream(expr_tokens)
    expressions[#expressions + 1] = P.assignment_expression(ctx, expr_stream)
  end
  return ast.template_literal(quasis, expressions, tok)
end

nuds[TOKEN.REGEX] = function(ctx, stream, tok)
  return ast.regex_literal(tok.value, tok.flags, tok)
end

nuds[TOKEN.ARROW] = function(ctx, stream, tok)
  parse_error("Unexpected arrow token", tok.line, tok.col)
end

nuds[TOKEN.LET] = function(ctx, stream, tok)
  if ctx and ctx.in_strict then
    parse_error("Unexpected strict mode reserved word", tok.line, tok.col)
  end
  return ast.identifier("let", tok)
end

nuds[TOKEN.STATIC] = function(ctx, stream, tok)
  if ctx and ctx.in_strict then
    parse_error("Unexpected strict mode reserved word", tok.line, tok.col)
  end
  return ast.identifier("static", tok)
end

pratt_expr = function(ctx, stream, min_prec, no_in)
  local tok = stream.peek()
  local nud_fn = nuds[tok.type]
  local left
  if nud_fn then
    stream.advance()
    left = nud_fn(ctx, stream, tok)
  else
    local banned_err = check_banned(stream)
    if banned_err then
      error(banned_err, 0)
    end
    parse_error(string.format("Unexpected token %s", tok.type), tok.line, tok.col)
  end

  local had_postfix = false

  while true do
    local next_tok = stream.peek()
    local op = next_tok.type

    if op == TOKEN.INCREMENT or op == TOKEN.DECREMENT then
      if had_postfix then
        break
      end
      if next_tok.line > stream.prev().line then
        break
      end
      stream.advance()
      if not ast.is_valid_update_target(left) and left.type ~= ast.TYPE_CALL_EXPRESSION then
        parse_error(
          "Invalid update target: cannot use " .. op .. " on this expression",
          next_tok.line,
          next_tok.col
        )
      end
      left = ast.update_expression(op, left, false, next_tok)
      had_postfix = true
    else
      local prec = PRECEDENCE[op]
      if not prec or prec < min_prec then
        break
      end
      if op == TOKEN.IN and no_in then
        break
      end
      if had_postfix and (op == TOKEN.DOT or op == TOKEN.LBRACKET or op == TOKEN.LPAREN) then
        break
      end

      local led_fn = leds[op]
      if led_fn then
        stream.advance()
        left = led_fn(ctx, stream, next_tok, left, no_in)
      else
        break
      end
    end
  end

  return left
end

function P.arrow_function_body(ctx, stream)
  if stream.is(TOKEN.LBRACE) then
    local saved_loop, saved_switch, saved_strict = ctx.loop_depth, ctx.switch_depth, ctx.in_strict
    ctx.loop_depth, ctx.switch_depth = 0, 0
    label_push_boundary(ctx)
    local body, has_directive = parse_function_body(ctx, stream)
    label_pop_boundary(ctx)
    ctx.loop_depth, ctx.switch_depth, ctx.in_strict = saved_loop, saved_switch, saved_strict
    return body, has_directive
  else
    local expr_token = stream.peek()
    local expr = P.expression(ctx, stream)
    local ret = ast.return_statement(expr, expr_token)
    return ast.block_statement({ ret }, expr_token), false
  end
end

local function led_binary_left(tok_type)
  return function(ctx, stream, tok, left, no_in)
    local right = pratt_expr(ctx, stream, PRECEDENCE[tok_type] + 0.01, no_in)
    return ast.binary_expression(tok_type, left, right, tok)
  end
end

leds[TOKEN.STAR] = led_binary_left(TOKEN.STAR)
leds[TOKEN.STARSTAR] = function(ctx, stream, tok, left, no_in)
  local t = left.type
  if
    not left._parenthesized
    and (
      t == ast.TYPE_UNARY_EXPRESSION
      or t == ast.TYPE_TYPEOF_EXPRESSION
      or t == ast.TYPE_DELETE_EXPRESSION
      or t == ast.TYPE_VOID_EXPRESSION
    )
  then
    parse_error(
      "Unary operator used immediately before exponentiation expression. Parenthesis must be used to disambiguate operator precedence",
      tok.line,
      tok.col
    )
  end
  local right = pratt_expr(ctx, stream, PRECEDENCE[TOKEN.STARSTAR], no_in)
  return ast.binary_expression(TOKEN.STARSTAR, left, right, tok)
end
leds[TOKEN.SLASH] = led_binary_left(TOKEN.SLASH)
leds[TOKEN.PERCENT] = led_binary_left(TOKEN.PERCENT)
leds[TOKEN.PLUS] = led_binary_left(TOKEN.PLUS)
leds[TOKEN.MINUS] = led_binary_left(TOKEN.MINUS)
leds[TOKEN.LEFT_SHIFT] = led_binary_left(TOKEN.LEFT_SHIFT)
leds[TOKEN.RIGHT_SHIFT] = led_binary_left(TOKEN.RIGHT_SHIFT)
leds[TOKEN.UNSIGNED_RIGHT_SHIFT] = led_binary_left(TOKEN.UNSIGNED_RIGHT_SHIFT)
leds[TOKEN.LT] = led_binary_left(TOKEN.LT)
leds[TOKEN.GT] = led_binary_left(TOKEN.GT)
leds[TOKEN.LTE] = led_binary_left(TOKEN.LTE)
leds[TOKEN.GTE] = led_binary_left(TOKEN.GTE)
leds[TOKEN.INSTANCEOF] = led_binary_left(TOKEN.INSTANCEOF)
leds[TOKEN.IN] = led_binary_left(TOKEN.IN)
leds[TOKEN.EQ] = led_binary_left(TOKEN.EQ)
leds[TOKEN.NEQ] = led_binary_left(TOKEN.NEQ)
leds[TOKEN.LOOSE_EQ] = led_binary_left(TOKEN.LOOSE_EQ)
leds[TOKEN.LOOSE_NEQ] = led_binary_left(TOKEN.LOOSE_NEQ)
leds[TOKEN.BITWISE_AND] = led_binary_left(TOKEN.BITWISE_AND)
leds[TOKEN.BITWISE_XOR] = led_binary_left(TOKEN.BITWISE_XOR)
leds[TOKEN.BITWISE_OR] = led_binary_left(TOKEN.BITWISE_OR)
leds[TOKEN.AND] = led_binary_left(TOKEN.AND)
leds[TOKEN.OR] = led_binary_left(TOKEN.OR)
leds[TOKEN.NULLISH] = function(ctx, stream, tok, left, no_in)
  if
    not left._parenthesized
    and left.type == ast.TYPE_BINARY_EXPRESSION
    and (left.operator == "&&" or left.operator == "||")
  then
    error(
      string.format(
        "SyntaxError: Cannot mix '??' with '%s' without parentheses (line %d)",
        left.operator,
        tok.line
      )
    )
  end
  local right = pratt_expr(ctx, stream, PRECEDENCE[TOKEN.NULLISH] + 0.01, no_in)
  if
    not right._parenthesized
    and right.type == ast.TYPE_BINARY_EXPRESSION
    and (right.operator == "&&" or right.operator == "||")
  then
    error(
      string.format(
        "SyntaxError: Cannot mix '??' with '%s' without parentheses (line %d)",
        right.operator,
        tok.line
      )
    )
  end
  return ast.binary_expression(TOKEN.NULLISH, left, right, tok)
end

local orig_and_led = leds[TOKEN.AND]
leds[TOKEN.AND] = function(ctx, stream, tok, left, no_in)
  if
    not left._parenthesized
    and left.type == ast.TYPE_BINARY_EXPRESSION
    and left.operator == "??"
  then
    error(
      string.format(
        "SyntaxError: Cannot mix '??' with '&&' without parentheses (line %d)",
        tok.line
      )
    )
  end
  return orig_and_led(ctx, stream, tok, left, no_in)
end

local orig_or_led = leds[TOKEN.OR]
leds[TOKEN.OR] = function(ctx, stream, tok, left, no_in)
  if
    not left._parenthesized
    and left.type == ast.TYPE_BINARY_EXPRESSION
    and left.operator == "??"
  then
    error(
      string.format(
        "SyntaxError: Cannot mix '??' with '||' without parentheses (line %d)",
        tok.line
      )
    )
  end
  return orig_or_led(ctx, stream, tok, left, no_in)
end

local ASSIGN_OPS = {
  [TOKEN.ASSIGN] = true,
  [TOKEN.PLUS_ASSIGN] = true,
  [TOKEN.MINUS_ASSIGN] = true,
  [TOKEN.STAR_ASSIGN] = true,
  [TOKEN.STARSTAR_ASSIGN] = true,
  [TOKEN.SLASH_ASSIGN] = true,
  [TOKEN.PERCENT_ASSIGN] = true,
  [TOKEN.BITWISE_AND_ASSIGN] = true,
  [TOKEN.BITWISE_OR_ASSIGN] = true,
  [TOKEN.BITWISE_XOR_ASSIGN] = true,
  [TOKEN.LEFT_SHIFT_ASSIGN] = true,
  [TOKEN.RIGHT_SHIFT_ASSIGN] = true,
  [TOKEN.UNSIGNED_RIGHT_SHIFT_ASSIGN] = true,
  [TOKEN.AND_ASSIGN] = true,
  [TOKEN.OR_ASSIGN] = true,
  [TOKEN.NULLISH_ASSIGN] = true,
}

local function assignment_target_type(expr)
  local t = expr.type
  if t == ast.TYPE_IDENTIFIER then
    return "simple"
  elseif t == ast.TYPE_MEMBER_EXPRESSION then
    return "simple"
  elseif t == ast.TYPE_CALL_EXPRESSION then
    return "web_compat"
  end
  return "invalid"
end

local LOGICAL_ASSIGN_OPS = {
  [TOKEN.AND_ASSIGN] = true,
  [TOKEN.OR_ASSIGN] = true,
  [TOKEN.NULLISH_ASSIGN] = true,
}

local function led_assign(ctx, stream, tok, left, no_in)
  local op = tok.type
  if op == TOKEN.ASSIGN then
    left = coerce_to_pattern(left)
    if left.type ~= ast.TYPE_ARRAY_PATTERN and left.type ~= ast.TYPE_OBJECT_PATTERN then
      local att = assignment_target_type(left)
      if att == "invalid" then
        parse_error("Invalid assignment target", left.line or tok.line, left.col or tok.col)
      end
    end
  elseif LOGICAL_ASSIGN_OPS[op] then
    local att = assignment_target_type(left)
    if att ~= "simple" then
      parse_error("Invalid assignment target", left.line or tok.line, left.col or tok.col)
    end
  else
    local att = assignment_target_type(left)
    if att == "invalid" then
      parse_error("Invalid assignment target", left.line or tok.line, left.col or tok.col)
    end
  end
  local right = P.assignment_expression(ctx, stream, no_in)
  return ast.binary_expression(op, left, right, tok)
end

for op_type, _ in pairs(ASSIGN_OPS) do
  leds[op_type] = led_assign
end

leds[TOKEN.QUESTION] = function(ctx, stream, tok, left, no_in)
  local consequent = P.assignment_expression(ctx, stream, no_in)
  stream.consume(TOKEN.COLON)
  local alternate = P.assignment_expression(ctx, stream, no_in)
  return ast.conditional_expression(left, consequent, alternate, tok)
end

leds[TOKEN.OPTIONAL_CHAIN] = function(ctx, stream, tok, left)
  local chain = {}

  local next_tok = stream.peek()
  if next_tok.type == TOKEN.LBRACKET then
    stream.advance()
    local prop = P.assignment_expression(ctx, stream)
    stream.consume(TOKEN.RBRACKET)
    chain[#chain + 1] = { kind = "optional-member", property = prop, computed = true }
  elseif next_tok.type == TOKEN.LPAREN then
    stream.advance()
    local args = parse_comma_list(ctx, stream, TOKEN.RPAREN, P.maybe_spread, true)
    stream.consume(TOKEN.RPAREN)
    chain[#chain + 1] = { kind = "optional-call", arguments = args }
  else
    local prop_token = stream.consume_member_name()
    chain[#chain + 1] = {
      kind = "optional-member",
      property = ast.identifier(property_name_value(prop_token), prop_token),
      computed = false,
    }
  end

  while true do
    local peek = stream.peek()
    if peek.type == TOKEN.OPTIONAL_CHAIN then
      stream.advance()
      local next = stream.peek()
      if next.type == TOKEN.LBRACKET then
        stream.advance()
        local prop = P.assignment_expression(ctx, stream)
        stream.consume(TOKEN.RBRACKET)
        chain[#chain + 1] = { kind = "optional-member", property = prop, computed = true }
      elseif next.type == TOKEN.LPAREN then
        stream.advance()
        local args = parse_comma_list(ctx, stream, TOKEN.RPAREN, P.maybe_spread, true)
        stream.consume(TOKEN.RPAREN)
        chain[#chain + 1] = { kind = "optional-call", arguments = args }
      else
        local prop_token = stream.consume_member_name()
        chain[#chain + 1] = {
          kind = "optional-member",
          property = ast.identifier(property_name_value(prop_token), prop_token),
          computed = false,
        }
      end
    elseif peek.type == TOKEN.DOT then
      stream.advance()
      local prop_token = stream.consume_member_name()
      chain[#chain + 1] = {
        kind = "member",
        property = ast.identifier(property_name_value(prop_token), prop_token),
        computed = false,
      }
    elseif peek.type == TOKEN.LBRACKET then
      stream.advance()
      local prop = P.assignment_expression(ctx, stream)
      stream.consume(TOKEN.RBRACKET)
      chain[#chain + 1] = { kind = "member", property = prop, computed = true }
    elseif peek.type == TOKEN.LPAREN then
      stream.advance()
      local args = parse_comma_list(ctx, stream, TOKEN.RPAREN, P.maybe_spread, true)
      stream.consume(TOKEN.RPAREN)
      chain[#chain + 1] = { kind = "call", arguments = args }
    else
      break
    end
  end

  return ast.chain_expression(left, chain, tok)
end

leds[TOKEN.DOT] = function(ctx, stream, tok, left)
  local prop_token = stream.consume_member_name()
  return ast.member_expression(
    left,
    ast.identifier(property_name_value(prop_token), prop_token),
    false,
    tok
  )
end

leds[TOKEN.LBRACKET] = function(ctx, stream, tok, left)
  local prop = P.assignment_expression(ctx, stream)
  stream.consume(TOKEN.RBRACKET)
  return ast.member_expression(left, prop, true, tok)
end

leds[TOKEN.LPAREN] = function(ctx, stream, tok, left)
  local args = parse_comma_list(ctx, stream, TOKEN.RPAREN, P.maybe_spread, true)
  stream.consume(TOKEN.RPAREN)
  return ast.call_expression(left, args, tok)
end

function P.assignment_expression(ctx, stream, no_in)
  return pratt_expr(ctx, stream, 0, no_in)
end

--- Entry point for expression parsing. Handles the comma operator at top level.
-- Comma is the lowest-precedence operator, handled here (not in the Pratt table).
-- @param stream (table) Token stream
-- @param no_in (boolean|nil) If true, suppress 'in' as a binary operator (for for-loop init)
function P.expression(ctx, stream, no_in)
  local expr = pratt_expr(ctx, stream, 0, no_in)
  if stream.is(TOKEN.COMMA) then
    local expressions = { expr }
    while stream.is(TOKEN.COMMA) do
      stream.advance()
      expressions[#expressions + 1] = pratt_expr(ctx, stream, 0, no_in)
    end
    return ast.sequence_expression(expressions, expr)
  end
  return expr
end

function P.maybe_spread(ctx, stream)
  if stream.is(TOKEN.ELLIPSIS) then
    local ellipsis = stream.advance()
    local expr = P.assignment_expression(ctx, stream)
    return ast.spread_element(expr, ellipsis)
  end
  return P.assignment_expression(ctx, stream)
end

--- Parse array literal: [expr, expr, ...]
-- Empty arrays [] are valid.
function P.array_literal(ctx, stream, tok)
  local lbracket = tok or stream.consume(TOKEN.LBRACKET)
  local elements = {}
  local idx = 1

  while not stream.is(TOKEN.RBRACKET) and not stream.eof() do
    if stream.is(TOKEN.COMMA) then
      elements[idx] = nil
      idx = idx + 1
      stream.advance()
    elseif stream.is(TOKEN.ELLIPSIS) then
      local ellipsis = stream.advance()
      local expr = P.assignment_expression(ctx, stream)
      elements[idx] = ast.spread_element(expr, ellipsis)
      idx = idx + 1
      if stream.is(TOKEN.COMMA) then
        stream.advance()
      end
    else
      local expr = P.assignment_expression(ctx, stream)
      elements[idx] = expr
      idx = idx + 1
      if stream.is(TOKEN.COMMA) then
        stream.advance()
      end
    end
  end

  stream.consume(TOKEN.RBRACKET)
  local node = ast.array_expression(elements, lbracket)
  node.count = idx - 1
  return node
end

--- Parse object literal: { key: value, key: value, ... }
-- Property forms:
--   key: value       — regular key-value pair
--   key(params) {}   — method shorthand (identifier keys only)
--   key              — shorthand property, equivalent to key: key (identifier keys only)
-- String keys only support the key: value form.
-- Computed keys (e.g. {[expr]: value}) are supported.
-- Empty objects {} are valid.
function P.object_literal(ctx, stream, tok)
  local lbrace = tok or stream.consume(TOKEN.LBRACE)
  local proto_data_count = 0

  local function parse_property(ctx, s)
    if s.is(TOKEN.ELLIPSIS) then
      local ellipsis = s.advance()
      local expr = P.assignment_expression(ctx, s)
      return ast.spread_element(expr, ellipsis)
    end
    local key
    local key_token
    local key_is_identifier = false
    local key_is_literal_name = false
    local computed = false
    if s.is_property_name() then
      key_token = s.advance()
      key = ast.identifier(property_name_value(key_token), key_token)
      key_is_literal_name = true
      key_is_identifier = (key_token.type ~= TOKEN.NUMBER)
    elseif s.is(TOKEN.STRING) then
      key_token = s.advance()
      key = ast.string_literal(key_token.value, key_token)
    elseif s.is(TOKEN.LBRACKET) then
      s.advance()
      key = P.assignment_expression(ctx, s)
      s.consume(TOKEN.RBRACKET)
      computed = true
    else
      parse_error("Expected property key", s.peek().line, s.peek().col)
    end

    if s.is(TOKEN.COLON) then
      s.advance()
      local value = P.assignment_expression(ctx, s)
      local key_name = key.name or key.value
      if not computed and key_name == "__proto__" then
        proto_data_count = proto_data_count + 1
        if proto_data_count > 1 then
          parse_error(
            "Duplicate __proto__ fields are not allowed in object literals",
            key_token.line,
            key_token.col
          )
        end
      end
      return ast.property(key, value, computed, key)
    elseif key_is_literal_name and s.is(TOKEN.LPAREN) then
      s.consume(TOKEN.LPAREN)
      local params = P.parameters(ctx, s)
      s.consume(TOKEN.RPAREN)
      local saved_loop, saved_switch, saved_strict = ctx.loop_depth, ctx.switch_depth, ctx.in_strict
      ctx.loop_depth, ctx.switch_depth = 0, 0
      label_push_boundary(ctx)
      local body, has_directive = parse_function_body(ctx, s)
      label_pop_boundary(ctx)
      ctx.loop_depth, ctx.switch_depth, ctx.in_strict = saved_loop, saved_switch, saved_strict
      if saved_strict or has_directive then
        check_strict_duplicate_params(params)
      end
      check_non_simple_params_strict(params, has_directive, saved_strict)
      local fn = ast.function_expression(params, body, key)
      fn.name = key.name
      fn.is_method = true
      fn.strict = saved_strict or has_directive
      return ast.property(key, fn, false, key)
    elseif key_is_identifier and (s.is(TOKEN.COMMA) or s.is(TOKEN.RBRACE)) then
      check_escaped_reserved(key_token, ctx)
      local key_name = key.name
      if RESERVED_WORDS[key_name] then
        parse_error("Unexpected token '" .. key_name .. "'", key_token.line, key_token.col)
      end
      if ctx.in_strict and STRICT_RESERVED_WORDS[key_name] then
        parse_error(
          "Unexpected strict mode reserved word '" .. key_name .. "'",
          key_token.line,
          key_token.col
        )
      end
      return ast.property(key, ast.identifier(key.name, key), false, key, true)
    else
      parse_error("Expected ':', '(', ',', or '}' after property key", s.peek().line, s.peek().col)
    end
  end

  local properties = parse_comma_list(ctx, stream, TOKEN.RBRACE, parse_property, true)
  stream.consume(TOKEN.RBRACE)
  return ast.object_expression(properties, lbrace)
end

--- Parse function expression: function(params) { body } or function name(params) { body }
-- Can be anonymous (no name) or named. Named function expressions produce
-- a FunctionExpression node with a `name` field (not FunctionDeclaration).
function P.function_expression(ctx, stream, tok)
  local kw = tok or stream.consume(TOKEN.FUNCTION)

  local name = nil
  if stream.is(TOKEN.IDENTIFIER) then
    local name_token = stream.peek_n(2)
    if name_token and name_token.type == TOKEN.LPAREN then
      local id_token = consume_identifier(stream, ctx)
      name = id_token.value
    end
  end

  stream.consume(TOKEN.LPAREN)
  local params = P.parameters(ctx, stream)
  stream.consume(TOKEN.RPAREN)

  local saved_loop, saved_switch, saved_strict = ctx.loop_depth, ctx.switch_depth, ctx.in_strict
  ctx.loop_depth, ctx.switch_depth = 0, 0
  label_push_boundary(ctx)
  local body, has_directive = parse_function_body(ctx, stream)
  label_pop_boundary(ctx)
  ctx.loop_depth, ctx.switch_depth, ctx.in_strict = saved_loop, saved_switch, saved_strict

  if saved_strict or has_directive then
    check_strict_duplicate_params(params)
  end
  check_non_simple_params_strict(params, has_directive, saved_strict)

  local fn = ast.function_expression(params, body, kw)
  if name then
    fn.name = name
  end
  fn.strict = saved_strict or has_directive
  return fn
end

-- ============================================================================
-- EXPORTS
-- ============================================================================

M.TOKEN = TOKEN
M.tokenize = tokenize
M.make_token_stream = make_token_stream
M.ParseError = tokenizer.ParseError
M.is_parse_error = is_parse_error
M.make_parse_error = make_parse_error

--- Parse a source string as FormalParameters.
-- Per ECMA-262 §20.2.1.1.1 step 17: validates parameter list in isolation
-- to prevent comment injection attacks across param/body boundaries.
-- @param source (string) Parameter source text (e.g. "a, b" or "/*")
-- @return params (table|nil) Array of parameter AST nodes, or nil on error
-- @return err (table|nil) ParseError if parsing failed
function M.parse_formal_parameters(source)
  local tokens, tokenize_err = tokenize(source)
  if not tokens then
    return nil, tokenize_err
  end
  local stream = make_token_stream(tokens)
  local ctx = make_context()
  if stream.eof() then
    return {}
  end
  local ok, result = pcall(function()
    local params = P.parameters(ctx, stream)
    if not stream.eof() then
      local tok = stream.peek()
      parse_error("Unexpected token after parameters: " .. tok.value, tok.line, tok.col)
    end
    return params
  end)
  if ok then
    return result
  end
  if is_parse_error(result) then
    return nil, result
  end
  return nil, make_parse_error(tostring(result), 0, 0)
end

--- Parse a source string as FunctionBody.
-- Per ECMA-262 §20.2.1.1.1 step 19: validates body in isolation
-- to prevent comment injection attacks across param/body boundaries.
-- @param source (string) Function body source text
-- @return body (table|nil) BlockStatement AST node, or nil on error
-- @return err (table|nil) ParseError if parsing failed
function M.parse_function_body(source)
  local wrapped = "{ " .. source .. " }"
  local tokens, tokenize_err = tokenize(wrapped)
  if not tokens then
    return nil, tokenize_err
  end
  local stream = make_token_stream(tokens)
  local ctx = make_context()
  local ok, result = pcall(function()
    local body = P.block_statement(ctx, stream)
    if not stream.eof() then
      local tok = stream.peek()
      parse_error("Unexpected token after function body: " .. tok.value, tok.line, tok.col)
    end
    return body
  end)
  if ok then
    return result
  end
  if is_parse_error(result) then
    return nil, result
  end
  return nil, make_parse_error(tostring(result), 0, 0)
end

--- Format a ParseError with source context for terminal display.
-- @param err (table) ParseError {message, line, col}
-- @param source (string) The original source code
-- @return (string) Formatted multi-line error string
function M.format_error(err, source)
  local result = err.message

  if err.line and err.line > 0 and source then
    local lines = {}
    for line in source:gmatch("[^\n]*") do
      table.insert(lines, line)
    end

    local line_str = tostring(err.line)
    local pad = string.rep(" ", #line_str)

    result = result .. "\n  " .. pad .. " |"

    if err.line <= #lines then
      local source_line = lines[err.line]
      result = result .. "\n" .. line_str .. " | " .. source_line
      result = result .. "\n  " .. pad .. " | " .. string.rep(" ", math.max(0, err.col - 1)) .. "^"
    end
  end

  return result
end

return M
