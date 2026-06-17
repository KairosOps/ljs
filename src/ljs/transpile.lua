--- Transpiler: AST → Lua source via codegen.
-- Depends on `ljs.codegen` for all Lua syntax construction; never concatenates
-- raw Lua keywords/operators itself. Depends on `ljs.parser` only via the
-- public API (`M.transpile_source`).
--
-- Architecture:
--   JS source → [Parser] → AST → [this module] → cg.* calls → [Codegen] → Lua source
--
-- The transpiler decides WHAT to emit based on the AST node type.
-- Codegen decides HOW to format it as Lua source text.
-- See docs/ARCHITECTURE.md § "Transpiler boundary rule" for the full contract.
--
-- Key design decisions:
--   - All JS functions receive a hidden `_ljs_this` first parameter (JS-ABI).
--   - `this` compiles to `_ljs_arrow_this`, which is saved from `_ljs_this`
--     (regular functions) or captured via closure (arrow functions).
--   - `goto`/`labels` are used for `continue` (Lua has no `continue` keyword).
--   - `switch` is lowered to chained `if/elseif` wrapped in a single-iteration
--     `for` loop so `break` exits the switch without leaving the enclosing loop.
--   - `try/catch/finally` is lowered to `pcall` with manual rethrow for
--     finally-only blocks.
--   - Expression-context constructs that need statements (ternary, ++/--) are
--     wrapped in IIFEs; statement-context versions avoid the IIFE overhead.
local M = {}

local cg = require("ljs.codegen")
local ast = require("ljs.ast")
local cf = require("ljs.control_flow")
local scope_mod = require("ljs.scope")
local analysis = require("ljs.analysis")

local has_continue = analysis.has_continue
local has_continue_for = analysis.has_continue_for
local DEFAULT_GLOBALS = analysis.DEFAULT_GLOBALS
local body_ends_unconditionally = analysis.body_ends_unconditionally
local extract_binding_names = scope_mod.extract_binding_names
local detect_control_flow = analysis.detect_control_flow
local transform_control_flow = analysis.transform_control_flow
local sentinel_handler = cf.sentinel_handler

local LUA_RESERVED = cg.LUA_RESERVED

--- Read a runtime template file from the runtime/ directory.
-- Uses debug.getinfo to resolve the path relative to this source file,
-- so it works regardless of the working directory.
-- @param name (string) Runtime file name without extension (e.g. "proto", "object")
-- @return (string) File content with trailing newline
-- @error "cannot open runtime file: <path>" if the file doesn't exist
local function read_runtime(name)
  local info = debug.getinfo(1, "S")
  local dir = info.source:gsub("^@", ""):match("^(.*/)")
  local path = dir .. "runtime/" .. name .. ".lua"
  local f = io.open(path, "r")
  if not f then
    error("cannot open runtime file: " .. path)
  end
  local content = f:read("*a")
  f:close()
  return content .. "\n"
end

local HELPER_GROUPS = {
  "type_check",
  "stack",
  "errors",
  "introspect",
  "to_primitive",
  "coerce",
  "arithmetic",
  "bitwise",
  "function_wrap",
  "prototype",
  "call",
  "comparison",
  "property",
  "construct",
  "arguments",
  "instanceof",
  "iteration",
  "super",
}

-- ============================================================================
-- Scope tracking.
-- Scope resolution uses the scope tree (built during semantic analysis).
-- Forward declarations and duplicate detection use a lightweight per-scope
-- stack (ctx.fwd), which is a codegen-only concern for hoisting bookkeeping.
-- ============================================================================

local function prefix_of(arr)
  local result = {}
  for i = 1, #arr - 1 do
    result[#result + 1] = arr[i]
  end
  return result
end

local function emit_cptn_return(indent)
  return cg.pad(indent)
    .. "if _ljs_err ~= nil then return _ljs_err else return _ljs_undefined end\n"
end

local function fwd_push(ctx)
  ctx.fwd[#ctx.fwd + 1] = {}
end

local function fwd_pop(ctx)
  ctx.fwd[#ctx.fwd] = nil
end

local function fwd_declare(ctx, name, kind)
  local scope = ctx.fwd[#ctx.fwd]
  local existing = scope[name]
  if existing then
    if not (existing == "var" and kind == "var")
      and not (existing == "__implicit_arguments" and (kind == "__hoisted_var" or kind == "__hoisted_func"))
    then
      error("SyntaxError: Identifier '" .. name .. "' has already been declared", 0)
    end
  end
  scope[name] = kind or "let"
end

local function fwd_check(ctx, name)
  local scope = ctx.fwd[#ctx.fwd]
  if scope then
    return scope[name]
  end
  return nil
end

local function fwd_check_deep(ctx, name)
  for i = #ctx.fwd, 1, -1 do
    local v = ctx.fwd[i][name]
    if v then
      return v
    end
  end
  return nil
end

local function fwd_set(ctx, name, kind)
  local scope = ctx.fwd[#ctx.fwd]
  if scope then
    scope[name] = kind
  end
end

local function fwd_is_hoisted_var(ctx, name)
  for i = #ctx.fwd - 1, 1, -1 do
    local v = ctx.fwd[i][name]
    if v == "__hoisted_var" then
      return true
    end
    if v then
      return false
    end
  end
  return false
end

local function resolve_var_fwd(ctx, name, kind)
  local existing
  local is_fwd
  if kind == "var" then
    local cur = fwd_check(ctx, name)
    if cur then
      if cur == "let" or cur == "const" or cur == "immutable_fn" then
        error("SyntaxError: Identifier '" .. name .. "' has already been declared", 0)
      end
      is_fwd = true
      existing = cur
      fwd_set(ctx, name, kind)
    else
      existing = fwd_check_deep(ctx, name)
      is_fwd = existing ~= nil
      if is_fwd then
        fwd_set(ctx, name, kind)
      else
        fwd_declare(ctx, name, kind)
      end
    end
  else
    existing = fwd_check(ctx, name)
    is_fwd = existing == "__fwd_func" or existing == "__fwd_var" or existing == "__hoisted_var"
    if is_fwd then
      if existing == "__fwd_func" and (kind == "let" or kind == "const") then
        error("SyntaxError: Identifier '" .. name .. "' has already been declared", 0)
      end
      fwd_set(ctx, name, kind)
    else
      fwd_declare(ctx, name, kind)
    end
  end
  return is_fwd, existing
end

local function scope_resolve(ctx, node, name)
  local scope = ctx.scope_map[node]
  if not scope then
    return nil
  end
  return scope_mod.resolve(scope, name)
end

local function collect_eval_scope(ctx, node)
  local scope = ctx.scope_map[node]
  if not scope then
    return nil
  end
  local names = {}
  local current = scope
  while current do
    for name, binding in pairs(current.bindings) do
      if name ~= "eval" and name ~= "arguments" and not names[name] then
        names[name] = binding.kind
      end
    end
    current = current.parent
  end
  if not next(names) then
    return nil
  end
  return names
end

local function check_assign(ctx, node, name)
  local binding = scope_resolve(ctx, node, name)
  if not binding then
    if not DEFAULT_GLOBALS[name] then
      local scope = ctx.scope_map[node]
      if scope then
        local s = scope
        while s do
          if s.type == "function" or s.type == "global" then
            if s.strict then
              return false, true -- can_assign=false, strict_ref=true
            end
            break
          end
          s = s.parent
        end
      end
    end
    return true
  end
  if binding.kind == "const" then
    error("TypeError: Assignment to constant variable '" .. name .. "'", 0)
  end
  if binding.kind == "function" and binding.node.type == "FunctionExpression" then
    if ctx.strict then
      error("TypeError: Assignment to constant variable '" .. name .. "'", 0)
    end
    return false
  end
  return true
end

-- Per ECMA-262 §8.4.3: IsAnonymousFunctionDefinition.
-- ArrowFunction → true
-- FunctionExpression without BindingIdentifier → true
-- ClassExpression without BindingIdentifier → true
-- Named function/class expressions → false
local function is_anon_fn_def(node)
  if node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION then
    return true
  elseif node.type == ast.TYPE_FUNCTION_EXPRESSION then
    return node.name == nil or node.name == ""
  elseif node.type == ast.TYPE_CLASS_EXPRESSION then
    return node.name == nil or node.name == ""
  end
  return false
end

-- gen[node_type] handles expression-context emission.
-- gen_stmt[node_type] handles statement-context emission for types that
-- produce different code when used as a statement (e.g. UpdateExpression
-- avoids IIFE overhead in statement context).
local gen = {}
local gen_stmt = {}

--- Compute the Lua string key for a class method definition.
-- Identifier keys use `.name`; literal keys use `.value`.
-- @param m (table) MethodDefinition AST node
-- @return (string) Lua expression for the key (always a cg.string result)
local function method_key(m)
  if m.key.type == ast.TYPE_IDENTIFIER then
    return cg.string(m.key.name)
  end
  return cg.string(m.key.value)
end

--- Dispatch to the type-specific emitter for the given AST node.
-- @param node (table) AST node with a `type` field
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context {eval_mode, super_stack, scopes}
-- @return (string) Lua source fragment
local function emit(node, indent, ctx)
  return gen[node.type](node, indent, ctx)
end

local function emit_test(node, indent, ctx)
  return cg.call("_ljs_to_boolean", { emit(node, indent, ctx) })
end

-- === Super-context accessors ===
-- ctx.super_stack holds one entry per enclosing method/constructor that has a
-- super binding. Each entry is { home = <lua_expr>, parent_ctor = <lua_expr|nil> }:
--   * home        — the [[HomeObject]] Lua expression. GetSuperBase (spec
--                   §9.1.1.3.5) is home.[[GetPrototypeOf]](), evaluated LAZILY
--                   at each super-property access (so runtime prototype
--                   mutation is observed and null proto yields a TypeError).
--   * parent_ctor — the [[GetPrototypeOf]] of the constructor for SuperCall
--                   (spec §13.3.7.2 GetSuperConstructor); nil for non-derived
--                   contexts where super() is invalid.
--
-- Read top of super_stack (table or nil when no super binding is in scope).
local function super_top(ctx)
  return ctx.super_stack[#ctx.super_stack]
end

-- Lua expr for the super BASE (GetSuperBase): _ljs_get_proto(home).
-- Raises a transpile error when no super binding is in scope: SuperProperty
-- is only valid inside a method/constructor (or direct eval inside one), so
-- reaching here with an empty stack means invalid `super` usage (spec
-- §9.1.1.3.4 HasSuperBinding is false). For direct eval this error is raised
-- inside transpile.emit, whose caller (runtime/globals.lua eval) is pcall'd
-- and surfaces it as a SyntaxError — matching the spec requirement that
-- `eval('super.x')` outside a method is a SyntaxError (§19.2.1.1 step 11.e.v).
local function super_base_expr(ctx)
  local entry = ctx.super_stack[#ctx.super_stack]
  if not entry then
    error("'super' keyword is only valid inside a class method or object method", 0)
  end
  return cg.call("_ljs_get_proto", { entry.home })
end

-- Lua expr for the super CONSTRUCTOR (GetSuperConstructor) or nil.
local function super_ctor_expr(ctx)
  local entry = ctx.super_stack[#ctx.super_stack]
  return entry and entry.parent_ctor or nil
end

--- Emit a sequence of statements, concatenating their output.
-- @param stmts (table) Array of AST statement nodes
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context
-- @return (string) Concatenated Lua source
local function collect_var_names(node, names)
  if node.type == ast.TYPE_VARIABLE_DECLARATION then
    for _, decl in ipairs(node.declarations) do
      extract_binding_names(decl.name, names)
    end
  end
end

local function collect_hoisted_fn_names(body_node, out)
  if not body_node or type(body_node) ~= "table" then
    return
  end
  if body_node.type == "BlockStatement" then
    for _, stmt in ipairs(body_node.body) do
      if stmt.type == "FunctionDeclaration" then
        out[stmt.name] = true
      else
        collect_hoisted_fn_names(stmt, out)
      end
    end
  elseif body_node.type == "IfStatement" then
    collect_hoisted_fn_names(body_node.consequent, out)
    if body_node.alternate then
      if body_node.alternate.type == "IfStatement" then
        collect_hoisted_fn_names(body_node.alternate, out)
      else
        collect_hoisted_fn_names(body_node.alternate, out)
      end
    end
  elseif body_node.type == "WhileStatement" or body_node.type == "DoWhileStatement" then
    collect_hoisted_fn_names(body_node.body, out)
  elseif
    body_node.type == "ForStatement"
    or body_node.type == "ForOfStatement"
    or body_node.type == "ForInStatement"
  then
    collect_hoisted_fn_names(body_node.body, out)
  elseif body_node.type == "SwitchStatement" then
    for _, case in ipairs(body_node.cases) do
      for _, stmt in ipairs(case.consequent) do
        if stmt.type == "FunctionDeclaration" then
          out[stmt.name] = true
        else
          collect_hoisted_fn_names(stmt, out)
        end
      end
    end
  elseif body_node.type == "TryStatement" then
    collect_hoisted_fn_names(body_node.block, out)
    if body_node.handler then
      collect_hoisted_fn_names(body_node.handler.body, out)
    end
    if body_node.finalizer then
      collect_hoisted_fn_names(body_node.finalizer, out)
    end
  elseif body_node.type == "LabelledStatement" then
    collect_hoisted_fn_names(body_node.body, out)
  end
end

local function collect_hoisted_var_names(body_node, out)
  if not body_node or type(body_node) ~= "table" then
    return
  end
  local function add_var_decl(stmt)
    local names = {}
    for _, decl in ipairs(stmt.declarations) do
      extract_binding_names(decl.name, names)
    end
    for _, n in ipairs(names) do
      out[n] = true
    end
  end
  if body_node.type == "BlockStatement" then
    for _, stmt in ipairs(body_node.body) do
      if stmt.type == ast.TYPE_VARIABLE_DECLARATION and stmt.kind == "var" then
        add_var_decl(stmt)
      else
        collect_hoisted_var_names(stmt, out)
      end
    end
  elseif body_node.type == "IfStatement" then
    collect_hoisted_var_names(body_node.consequent, out)
    if body_node.alternate then
      collect_hoisted_var_names(body_node.alternate, out)
    end
  elseif body_node.type == "WhileStatement" or body_node.type == "DoWhileStatement" then
    collect_hoisted_var_names(body_node.body, out)
  elseif body_node.type == "ForStatement" then
    if
      body_node.init
      and body_node.init.type == ast.TYPE_VARIABLE_DECLARATION
      and body_node.init.kind == "var"
    then
      add_var_decl(body_node.init)
    end
    collect_hoisted_var_names(body_node.body, out)
  elseif body_node.type == "ForOfStatement" or body_node.type == "ForInStatement" then
    if
      body_node.left
      and body_node.left.type == ast.TYPE_VARIABLE_DECLARATION
      and body_node.left.kind == "var"
    then
      add_var_decl(body_node.left)
    end
    collect_hoisted_var_names(body_node.body, out)
  elseif body_node.type == "SwitchStatement" then
    for _, case in ipairs(body_node.cases) do
      for _, stmt in ipairs(case.consequent) do
        if stmt.type == ast.TYPE_VARIABLE_DECLARATION and stmt.kind == "var" then
          add_var_decl(stmt)
        else
          collect_hoisted_var_names(stmt, out)
        end
      end
    end
  elseif body_node.type == "TryStatement" then
    collect_hoisted_var_names(body_node.block, out)
    if body_node.handler then
      collect_hoisted_var_names(body_node.handler.body, out)
    end
    if body_node.finalizer then
      collect_hoisted_var_names(body_node.finalizer, out)
    end
  elseif body_node.type == "LabelledStatement" then
    collect_hoisted_var_names(body_node.body, out)
  end
end

local function needs_semi_before(prev, code, indent)
  if #prev == 0 or #code == 0 then
    return false
  end
  local p = prev
  if p:sub(-1) == "\n" then
    p = p:sub(1, -2)
  end
  local prev_last = p:match("(%S)$")
  if not prev_last then
    return false
  end
  if not (prev_last:match("[%w%)%]']") or prev_last == '"') then
    return false
  end
  local first_sig = code:match("^%s*(%S)")
  return first_sig == "("
end

local function maybe_insert_semi(prev, code, indent)
  if needs_semi_before(prev, code, indent) then
    return cg.pad(indent) .. ";\n" .. code
  end
  return code
end

local CHUNK_SIZE = 30

local function is_terminal(t)
  return t == ast.TYPE_RETURN_STATEMENT
    or t == ast.TYPE_THROW_STATEMENT
    or t == ast.TYPE_BREAK_STATEMENT
    or t == ast.TYPE_CONTINUE_STATEMENT
end

local function emit_body(stmts, indent, ctx)
  local func_decls = {}
  for _, s in ipairs(stmts) do
    if s.type == ast.TYPE_FUNCTION_DECLARATION then
      func_decls[#func_decls + 1] = s
    end
  end
  local func_names = {}
  for _, s in ipairs(func_decls) do
    local outer = nil
    for i = #ctx.fwd - 1, 1, -1 do
      local v = ctx.fwd[i][s.name]
      if v then
        outer = v
        break
      end
    end
    if not outer then
      func_names[s.name] = true
    end
  end
  local var_names = {}
  local non_func_stmts = {}
  for _, s in ipairs(stmts) do
    if s.type ~= ast.TYPE_FUNCTION_DECLARATION then
      collect_var_names(s, var_names)
      non_func_stmts[#non_func_stmts + 1] = s
    end
  end
  local needs_fwd = #func_decls > 0 or #non_func_stmts > CHUNK_SIZE
  if not needs_fwd then
    local parts = {}
    for _, s in ipairs(stmts) do
      local code = emit(s, indent, ctx)
      if #parts > 0 then
        code = maybe_insert_semi(parts[#parts], code, indent)
      end
      parts[#parts + 1] = code
      if is_terminal(s.type) then
        break
      end
    end
    return table.concat(parts)
  end
  if ctx.strict then
    for _, name in ipairs(var_names) do
      if func_names[name] then
        error("SyntaxError: Identifier '" .. name .. "' has already been declared", 0)
      end
    end
  end
  local parts = {}
  local all_fwd = {}
  for name, _ in pairs(func_names) do
    all_fwd[#all_fwd + 1] = name
  end
  for _, name in ipairs(var_names) do
    if not func_names[name] and not fwd_check_deep(ctx, name) then
      all_fwd[#all_fwd + 1] = name
    end
  end
  if #all_fwd > 0 then
    table.sort(all_fwd)
    parts[#parts + 1] = cg.local_decl(table.concat(all_fwd, ", "), nil, indent)
    for _, name in ipairs(all_fwd) do
      fwd_set(ctx, name, func_names[name] and "__fwd_func" or "__fwd_var")
    end
  end
  for _, s in ipairs(func_decls) do
    local code = emit(s, indent, ctx)
    parts[#parts + 1] = code
  end
  local prev_part = #func_decls > 0 and parts[#parts] or nil
  local stmt_parts = {}
  for _, s in ipairs(non_func_stmts) do
    local code = emit(s, indent, ctx)
    if #stmt_parts > 0 then
      code = maybe_insert_semi(stmt_parts[#stmt_parts], code, indent)
    elseif prev_part then
      code = maybe_insert_semi(prev_part, code, indent)
    end
    stmt_parts[#stmt_parts + 1] = code
    if is_terminal(s.type) then
      break
    end
  end
  if #stmt_parts > CHUNK_SIZE then
    for i = 1, #stmt_parts, CHUNK_SIZE do
      local chunk = {}
      for j = i, math.min(i + CHUNK_SIZE - 1, #stmt_parts) do
        chunk[#chunk + 1] = stmt_parts[j]
      end
      parts[#parts + 1] = cg.do_block(table.concat(chunk), indent)
    end
  else
    for _, p in ipairs(stmt_parts) do
      parts[#parts + 1] = p
    end
  end
  return table.concat(parts)
end

--- Emit a JS function (FunctionExpression/ArrowFunctionExpression/ctor) as a Lua
--- function expression.
-- Prepends `_ljs_this` to the parameter list (JS-ABI hidden-this convention).
-- Emits `local _ljs_arrow_this = _ljs_this` (regular) or `= _ljs_arrow_this`
-- (arrow) at the top of the body so that `this` resolves correctly:
--   - Regular functions: saves the received `_ljs_this` for inner arrows.
--   - Arrow functions: captures the enclosing scope's `_ljs_arrow_this` via
--     closure, matching JS lexical-this semantics.
-- @param fn_node (table) AST FunctionExpression or ArrowFunctionExpression
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context
-- @param extra_scope_names (table|nil) Additional names to declare in scope
--   (used for class expression self-references like the class name inside its body)
-- @return (string) Lua function expression string
local fresh_tmp
local emit_destructure
local emit_block_body
local emit_controlled_body

local function param_name(p)
  if p.type == ast.TYPE_IDENTIFIER then
    return p.name
  elseif p.type == ast.TYPE_ASSIGNMENT_PATTERN then
    return p.left.name
  elseif p.type == ast.TYPE_REST_ELEMENT then
    return p.argument.name
  end
  return nil
end

local function expected_arg_count(params)
  local count = 0
  for _, p in ipairs(params) do
    if p.type == ast.TYPE_REST_ELEMENT then
      break
    end
    if p.type == ast.TYPE_ASSIGNMENT_PATTERN then
      break
    end
    count = count + 1
  end
  return count
end

local function prepare_for_loop_lhs(node)
  local decl_name = node.left.type == ast.TYPE_VARIABLE_DECLARATION
      and node.left.declarations[1].name
    or node.left
  local pattern_lhs = analysis.is_pattern(decl_name)
  local member_lhs = node.left.type == ast.TYPE_MEMBER_EXPRESSION
  local var_name
  if node.left.type == ast.TYPE_VARIABLE_DECLARATION then
    if not pattern_lhs then
      var_name = decl_name.name
    end
  elseif not pattern_lhs and not member_lhs then
    var_name = node.left.name
  end
  return decl_name, pattern_lhs, var_name, member_lhs
end

local function emit_fn(fn_node, indent, ctx, extra_scope_names, unique_params, callee_ref)
  local params = { "_ljs_this" }
  local has_rest = false
  local destructuring_params = {}
  local all_simple_params = #fn_node.params > 0
  for _, p in ipairs(fn_node.params) do
    if p.type ~= ast.TYPE_IDENTIFIER then
      all_simple_params = false
      break
    end
  end
  local params_ref_args = analysis.params_reference_arguments(fn_node.params)
  local needs_varargs = (analysis.body_references_arguments(fn_node.body) or params_ref_args)
    and all_simple_params
  for i, p in ipairs(fn_node.params) do
    if p.type == ast.TYPE_REST_ELEMENT then
      has_rest = true
    elseif analysis.is_pattern(p) then
      local tmp = fresh_tmp()
      params[#params + 1] = tmp
      destructuring_params[i] = { pattern = p, tmp = tmp }
    elseif p.type == ast.TYPE_ASSIGNMENT_PATTERN and analysis.is_pattern(p.left) then
      local tmp = fresh_tmp()
      params[#params + 1] = tmp
      destructuring_params[i] = { pattern = p.left, tmp = tmp, default = p.right }
    elseif not needs_varargs then
      local raw = param_name(p)
      if raw then
        params[#params + 1] = cg.mangle_ident(raw)
      end
    end
  end
  if has_rest or needs_varargs then
    params[#params + 1] = "..."
  elseif analysis.body_references_arguments(fn_node.body) or params_ref_args then
    params[#params + 1] = "..."
  end
  fwd_push(ctx)
  local saved_ctx_strict = ctx.strict
  if fn_node.strict then
    ctx.strict = true
  end
  if extra_scope_names then
    for _, name in ipairs(extra_scope_names) do
      fwd_declare(ctx, name, "let")
    end
  end
  if fn_node.name then
    if fn_node.type == ast.TYPE_FUNCTION_EXPRESSION then
      fwd_declare(ctx, fn_node.name, "immutable_fn")
    else
      fwd_declare(ctx, fn_node.name, "let")
    end
  end
  local has_arguments_param = false
  for _, p in ipairs(fn_node.params) do
    local name = param_name(p)
    if name == "arguments" then
      has_arguments_param = true
    end
    if name then
      if all_simple_params and not unique_params then
        ctx.fwd[#ctx.fwd][name] = "let"
      else
        fwd_declare(ctx, name, "let")
      end
    end
  end
  local needs_arguments = (analysis.body_references_arguments(fn_node.body) or params_ref_args)
    and not has_arguments_param
    and fn_node.type ~= ast.TYPE_ARROW_FUNCTION_EXPRESSION
  if needs_arguments then
    fwd_declare(ctx, "arguments", "__implicit_arguments")
  end
  local hoisted_fns
  if not fn_node.strict then
    hoisted_fns = {}
    collect_hoisted_fn_names(fn_node.body, hoisted_fns)
    for _, p in ipairs(fn_node.params) do
      local pn = param_name(p)
      if pn then
        hoisted_fns[pn] = nil
      end
    end
    if fn_node.name then
      hoisted_fns[fn_node.name] = nil
    end
    for name in pairs(hoisted_fns) do
      fwd_declare(ctx, name, "__hoisted_func")
    end
  end
  local hoisted_vars = {}
  if fn_node.body and fn_node.body.body then
    for _, stmt in ipairs(fn_node.body.body) do
      if stmt.type == ast.TYPE_VARIABLE_DECLARATION and stmt.kind == "var" then
        local names = {}
        for _, decl in ipairs(stmt.declarations) do
          extract_binding_names(decl.name, names)
        end
        for _, n in ipairs(names) do
          hoisted_vars[n] = true
        end
      elseif stmt.type == ast.TYPE_FOR_STATEMENT then
        collect_hoisted_var_names(stmt.body, hoisted_vars)
      elseif stmt.type == ast.TYPE_FOR_OF_STATEMENT or stmt.type == ast.TYPE_FOR_IN_STATEMENT then
        collect_hoisted_var_names(stmt, hoisted_vars)
      elseif stmt.type == ast.TYPE_WHILE_STATEMENT or stmt.type == ast.TYPE_DO_WHILE_STATEMENT then
        collect_hoisted_var_names(stmt.body, hoisted_vars)
      else
        collect_hoisted_var_names(stmt, hoisted_vars)
      end
    end
  end
  for _, p in ipairs(fn_node.params) do
    local pn = param_name(p)
    if pn then
      hoisted_vars[pn] = nil
    end
  end
  if fn_node.name then
    hoisted_vars[fn_node.name] = nil
  end
  if hoisted_fns then
    for name in pairs(hoisted_fns) do
      hoisted_vars[name] = nil
    end
  end
  for name in pairs(hoisted_vars) do
    fwd_declare(ctx, name, "__hoisted_var")
  end
  local saved_counter = destructure_counter
  destructure_counter = 0
  local body = emit_block_body(fn_node.body, indent, ctx)
  destructure_counter = saved_counter
  local preamble = ""
  if fn_node.name and callee_ref then
    local shadowed = false
    for _, p in ipairs(fn_node.params) do
      if param_name(p) == fn_node.name then
        shadowed = true
        break
      end
    end
    if not shadowed then
      preamble = preamble .. cg.local_decl(cg.mangle_ident(fn_node.name), callee_ref, indent + 1)
    end
  end
  if needs_varargs then
    for i, p in ipairs(fn_node.params) do
      local raw = param_name(p)
      if raw then
        local pname = cg.mangle_ident(raw)
        preamble = preamble
          .. cg.local_decl(pname, "select(" .. tostring(i) .. ", ...)", indent + 1)
      end
    end
  end
  for _, p in ipairs(fn_node.params) do
    if
      p.type ~= ast.TYPE_REST_ELEMENT
      and not analysis.is_pattern(p)
      and p.type ~= ast.TYPE_ASSIGNMENT_PATTERN
    then
      local raw = param_name(p)
      if raw then
        local pname = cg.mangle_ident(raw)
        preamble = preamble
          .. cg.if_stmt(
            pname .. " == nil",
            cg.expr_stmt(cg.binop("=", pname, "_ljs_undefined"), indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
    end
  end
  for _, p in ipairs(fn_node.params) do
    if p.type == ast.TYPE_REST_ELEMENT then
      if analysis.is_pattern(p.argument) then
        local rest_tmp = fresh_tmp()
        preamble = preamble
          .. cg.local_decl(rest_tmp, cg.call("_ljs_arr_lit", { "..." }), indent + 1)
        local out = {}
        emit_destructure(p.argument, rest_tmp, indent + 1, ctx, out)
        for _, line in ipairs(out) do
          preamble = preamble .. line
        end
      else
        preamble = preamble
          .. cg.local_decl(p.argument.name, cg.call("_ljs_arr_lit", { "..." }), indent + 1)
      end
    elseif p.type == ast.TYPE_ASSIGNMENT_PATTERN and not analysis.is_pattern(p.left) then
      local pname = cg.mangle_ident(p.left.name)
      if is_anon_fn_def(p.right) then
        ctx.inferred_name = p.left.name
      end
      local default_code = emit(p.right, indent + 1, ctx)
      ctx.inferred_name = nil
      preamble = preamble
        .. cg.if_stmt(
          "_ljs_is_undef(" .. pname .. ")",
          cg.expr_stmt(cg.binop("=", pname, default_code), indent + 2),
          nil,
          nil,
          indent + 1
        )
    end
  end
  for _, entry in pairs(destructuring_params) do
    if entry.default then
      local default_code = emit(entry.default, indent + 1, ctx)
      preamble = preamble
        .. cg.if_stmt(
          "_ljs_is_undef(" .. entry.tmp .. ")",
          cg.expr_stmt(cg.binop("=", entry.tmp, default_code), indent + 2),
          nil,
          nil,
          indent + 1
        )
    end
    local out = {}
    emit_destructure(entry.pattern, entry.tmp, indent + 1, ctx, out)
    for _, line in ipairs(out) do
      preamble = preamble .. line
    end
  end
  if needs_arguments then
    if all_simple_params and not fn_node.strict then
      local seen = {}
      for i = #fn_node.params, 1, -1 do
        local p = fn_node.params[i]
        if p.type == ast.TYPE_IDENTIFIER and not seen[p.name] then
          seen[p.name] = true
          local mangled = cg.mangle_ident(p.name)
          preamble = preamble
            .. cg.expr_stmt(
              cg.call("_ljs_map_param", {
                "arguments",
                tostring(i),
                "function() return " .. mangled .. " end",
                "function(_ljs_v) " .. mangled .. " = _ljs_v end",
              }),
              indent + 1
            )
        end
      end
    end
  end
  local uses_this = analysis.body_uses_this(fn_node.body)
    or analysis.body_uses_this(fn_node.params)
    or analysis.body_has_direct_eval(fn_node.body)
  local stmts = fn_node.body.body
  local effective_last
  for _, s in ipairs(stmts) do
    if s.type ~= ast.TYPE_FUNCTION_DECLARATION then
      effective_last = s
      if is_terminal(s.type) then
        break
      end
    end
  end
  local trailing = ""
  if not effective_last or effective_last.type ~= ast.TYPE_RETURN_STATEMENT then
    trailing = cg.return_stmt("_ljs_undefined", indent + 1)
  end
  local fn_indent = indent + 1
  local parts = {}
  if uses_this then
    local save_src
    if fn_node.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION then
      save_src = "_ljs_arrow_this"
    elseif fn_node.strict then
      save_src = "_ljs_this"
    else
      save_src = "_ljs_bind_this(_ljs_this)"
    end
    parts[#parts + 1] = cg.local_decl("_ljs_arrow_this", save_src, fn_indent)
  end
  if ctx.in_derived_ctor then
    parts[#parts + 1] = cg.local_decl("_ljs_this_init", "false", fn_indent)
  end
  if needs_arguments then
    local args_fn, args_list
    if fn_node.strict then
      args_fn = "_ljs_arguments_strict"
      if all_simple_params then
        args_list = { "..." }
      else
        args_list = {}
        for i = 2, #params do
          args_list[#args_list + 1] = params[i]
        end
      end
    else
      args_fn = "_ljs_arguments"
      if all_simple_params then
        args_list = { callee_ref or "nil", "..." }
      else
        args_list = { callee_ref or "nil" }
        for i = 2, #params do
          args_list[#args_list + 1] = params[i]
        end
      end
    end
    parts[#parts + 1] = cg.local_decl("arguments", cg.call(args_fn, args_list), fn_indent)
  end
  if #preamble > 0 then
    local prev = parts[#parts]
    if prev then
      parts[#parts + 1] = maybe_insert_semi(prev, preamble, fn_indent)
    else
      parts[#parts + 1] = preamble
    end
  end
  if hoisted_fns then
    local hnames = {}
    for name in pairs(hoisted_fns) do
      hnames[#hnames + 1] = cg.mangle_ident(name)
    end
    if #hnames > 0 then
      table.sort(hnames)
      local hdecl = cg.local_decl(table.concat(hnames, ", "), nil, fn_indent)
      local prev = parts[#parts]
      if prev then
        parts[#parts + 1] = maybe_insert_semi(prev, hdecl, fn_indent)
      else
        parts[#parts + 1] = hdecl
      end
    end
  end
  do
    local hvnames = {}
    for name in pairs(hoisted_vars) do
      if not (name == "arguments" and needs_arguments) then
        hvnames[#hvnames + 1] = cg.mangle_ident(name)
      end
    end
    if #hvnames > 0 then
      table.sort(hvnames)
      local inits = {}
      for _ = 1, #hvnames do
        inits[#inits + 1] = "_ljs_undefined"
      end
      local hvdecl =
        cg.local_decl(table.concat(hvnames, ", "), table.concat(inits, ", "), fn_indent)
      local prev = parts[#parts]
      if prev then
        parts[#parts + 1] = maybe_insert_semi(prev, hvdecl, fn_indent)
      else
        parts[#parts + 1] = hvdecl
      end
    end
  end
  if #body > 0 then
    local prev = table.concat(parts)
    if #prev > 0 then
      parts[#parts + 1] = maybe_insert_semi(prev, body, fn_indent)
    else
      parts[#parts + 1] = body
    end
  end
  parts[#parts + 1] = trailing
  body = table.concat(parts)
  fwd_pop(ctx)
  ctx.strict = saved_ctx_strict
  return cg.fn_expr(cg.join(params), body, indent)
end

local function is_elseif_chain(node)
  if node.type == ast.TYPE_IF_STATEMENT then
    return true
  end
  if
    node.type == ast.TYPE_BLOCK_STATEMENT
    and #node.body == 1
    and node.body[1].type == ast.TYPE_IF_STATEMENT
  then
    return true
  end
  return false
end

--- Collect if/elseif/else parts from a JS AST if-else chain.
-- @param node (table) JS IfStatement node
-- @param indent (number) Indentation level
-- @param scopes (table) Transpilation context
-- @return (string) test, (string) then_body, (table|nil) elseifs, (string|nil) else_body
local function collect_if_chain(node, indent, ctx)
  local test = emit_test(node.test, indent, ctx)
  local body = emit_controlled_body(node.consequent, indent, ctx)
  local elseifs = {}
  local else_body = nil

  local alternate = node.alternate
  while alternate do
    if is_elseif_chain(alternate) then
      local inner = alternate.type == ast.TYPE_IF_STATEMENT and alternate or alternate.body[1]
      elseifs[#elseifs + 1] = {
        test = emit_test(inner.test, indent, ctx),
        body = emit_controlled_body(inner.consequent, indent, ctx),
      }
      alternate = inner.alternate
    else
      else_body = emit_controlled_body(alternate, indent, ctx)
      break
    end
  end

  return test, body, elseifs, else_body
end

-- === Program ===

gen.Program = function(node, indent, ctx)
  fwd_push(ctx)
  local hoisted_vars = {}
  for _, stmt in ipairs(node.body) do
    if stmt.type == ast.TYPE_VARIABLE_DECLARATION and stmt.kind == "var" then
      local names = {}
      for _, decl in ipairs(stmt.declarations) do
        extract_binding_names(decl.name, names)
      end
      for _, n in ipairs(names) do
        hoisted_vars[n] = true
      end
    elseif stmt.type == ast.TYPE_FOR_STATEMENT then
      collect_hoisted_var_names(stmt.body, hoisted_vars)
    elseif stmt.type == ast.TYPE_FOR_OF_STATEMENT or stmt.type == ast.TYPE_FOR_IN_STATEMENT then
      collect_hoisted_var_names(stmt, hoisted_vars)
    elseif stmt.type == ast.TYPE_WHILE_STATEMENT or stmt.type == ast.TYPE_DO_WHILE_STATEMENT then
      collect_hoisted_var_names(stmt.body, hoisted_vars)
    else
      collect_hoisted_var_names(stmt, hoisted_vars)
    end
  end
  for name in pairs(hoisted_vars) do
    fwd_declare(ctx, name, "__hoisted_var")
  end
  local function hoisted_vars_preamble(code)
    local hvnames = {}
    for name in pairs(hoisted_vars) do
      hvnames[#hvnames + 1] = cg.mangle_ident(name)
    end
    if #hvnames > 0 then
      table.sort(hvnames)
      local inits = {}
      for _ = 1, #hvnames do
        inits[#inits + 1] = "_ljs_undefined"
      end
      return cg.local_decl(table.concat(hvnames, ", "), table.concat(inits, ", "), indent)
        .. ";\n"
        .. code
    end
    return code
  end

  local body = node.body

  -- In eval mode the last expression is returned as the program's value.
  if ctx.eval_mode and #body > 0 and body[#body].type == ast.TYPE_EXPRESSION_STATEMENT then
    local prefix = prefix_of(body)
    local code = emit_body(prefix, indent, ctx)
    local expr_ctx = {}
    for k, v in pairs(ctx) do
      expr_ctx[k] = v
    end
    expr_ctx.force_expr = true
    local last_expr = emit(body[#body].expression, indent, expr_ctx)
    code = code .. cg.return_expr(last_expr, indent)
    fwd_pop(ctx)
    return hoisted_vars_preamble(code)
  end

  if ctx.eval_mode and #body > 0 and body[#body].type == ast.TYPE_TRY_STATEMENT then
    local prefix = prefix_of(body)
    local code = emit_body(prefix, indent, ctx)
    ctx._completion_value = true
    code = code .. emit(body[#body], indent, ctx)
    ctx._completion_value = false
    fwd_pop(ctx)
    return hoisted_vars_preamble(code)
  end

  local code = emit_body(body, indent, ctx)
  fwd_pop(ctx)
  return hoisted_vars_preamble(code)
end

-- === Literals ===

gen.NumberLiteral = function(node)
  return cg.number(node.value)
end

gen.StringLiteral = function(node)
  return cg.string(node.value)
end

gen.BooleanLiteral = function(node)
  return cg.boolean(node.value)
end

gen.NullLiteral = function()
  return "_ljs_null"
end

gen.UndefinedLiteral = function()
  return "_ljs_undefined"
end

gen.RegexLiteral = function(node)
  return cg.call("_ljs_new_regexp", { cg.string(node.pattern), cg.string(node.flags) })
end

gen.Identifier = function(node, indent, ctx)
  if ctx.no_ref_check or not ctx.runtime_ref_check then
    return cg.ident(node.name)
  end
  local name = node.name
  local binding = scope_resolve(ctx, node, name)
  if binding or DEFAULT_GLOBALS[name] then
    return cg.ident(name)
  end
  return cg.call("_ljs_ref", { cg.string(name), cg.ident(name) })
end

gen.TemplateLiteral = function(node, indent, ctx)
  if #node.expressions == 0 then
    return cg.string(node.quasis[1].value)
  end
  local parts = {}
  for i, quasi in ipairs(node.quasis) do
    if #quasi.value > 0 then
      parts[#parts + 1] = cg.string(quasi.value)
    end
    if i <= #node.expressions then
      parts[#parts + 1] = cg.call("_ljs_tostring", { emit(node.expressions[i], indent, ctx) })
    end
  end
  return table.concat(parts, " .. ")
end

gen.ThisExpression = function()
  return "_ljs_arrow_this"
end

-- === Statements ===

local function expr_produces_valid_stmt(node)
  local t = node.type
  if t == ast.TYPE_CALL_EXPRESSION then
    return true
  end
  if t == ast.TYPE_NEW_EXPRESSION then
    return true
  end
  if t == ast.TYPE_OBJECT_EXPRESSION then
    return true
  end
  if t == ast.TYPE_ARRAY_EXPRESSION then
    return true
  end
  if t == ast.TYPE_FUNCTION_EXPRESSION then
    return true
  end
  if t == ast.TYPE_ARROW_FUNCTION_EXPRESSION then
    return true
  end
  if t == ast.TYPE_CLASS_EXPRESSION then
    return true
  end
  if t == ast.TYPE_BINARY_EXPRESSION then
    local op = node.operator
    if op == "===" or op == "!==" or op == "!=" or op == "in" then
      return false
    end
    return true
  end
  if t == ast.TYPE_UNARY_EXPRESSION then
    local op = node.operator
    if op == "~" or op == "+" then
      return true
    end
    return false
  end
  return false
end

gen.EmptyStatement = function()
  return ""
end

gen.ExpressionStatement = function(node, indent, ctx)
  local stmt_fn = gen_stmt[node.expression.type]
  if stmt_fn then
    return stmt_fn(node.expression, indent, ctx)
  end
  local expr = emit(node.expression, indent, ctx)
  if expr_produces_valid_stmt(node.expression) then
    return cg.expr_stmt(expr, indent)
  end
  return cg.discard_stmt(expr, indent)
end

local destructure_counter = 0

fresh_tmp = function()
  destructure_counter = destructure_counter + 1
  return "_ljs_d" .. destructure_counter
end

local function is_simple_expr(expr)
  return expr:match("^[_%a][_%w]*$") ~= nil
end

local function is_simple_object_pattern(pattern)
  for _, prop in ipairs(pattern.properties) do
    if prop.type == ast.TYPE_REST_ELEMENT then
      return false
    end
    if prop.computed then
      return false
    end
    if prop.value.type ~= ast.TYPE_IDENTIFIER then
      return false
    end
  end
  return true
end

local label_counter = 0

local function fresh_label()
  label_counter = label_counter + 1
  return "_ljs_lbl" .. label_counter
end

local function emit_binding(target, access, indent, ctx, out, kind)
  if target.type == ast.TYPE_IDENTIFIER then
    local is_fwd = resolve_var_fwd(ctx, target.name, kind)
    if is_fwd then
      out[#out + 1] = cg.expr_stmt(cg.binop("=", cg.mangle_ident(target.name), access), indent)
    else
      out[#out + 1] = cg.local_decl(target.name, access, indent)
    end
  elseif target.type == ast.TYPE_ASSIGNMENT_PATTERN then
    local inner = target.left
    if inner.type == ast.TYPE_IDENTIFIER and is_anon_fn_def(target.right) then
      ctx.inferred_name = inner.name
    end
    local default_expr = emit(target.right, indent, ctx)
    ctx.inferred_name = nil
    local var_name
    if inner.type == ast.TYPE_IDENTIFIER then
      var_name = cg.mangle_ident(inner.name)
      local _ = resolve_var_fwd(ctx, inner.name, kind)
    else
      var_name = fresh_tmp()
    end
    if inner.type == ast.TYPE_IDENTIFIER then
      local iis_fwd
      if kind == "var" then
        iis_fwd = fwd_check_deep(ctx, inner.name) ~= nil
      else
        local iexisting = fwd_check(ctx, inner.name)
        iis_fwd = iexisting == "__fwd_func"
          or iexisting == "__fwd_var"
          or iexisting == "__hoisted_var"
      end
      if iis_fwd then
        out[#out + 1] = cg.expr_stmt(cg.binop("=", var_name, access), indent)
      else
        out[#out + 1] = cg.local_decl(var_name, access, indent)
      end
    else
      out[#out + 1] = cg.local_decl(var_name, access, indent)
    end
    out[#out + 1] = cg.if_stmt(
      "_ljs_is_undef(" .. var_name .. ")",
      cg.expr_stmt(cg.binop("=", var_name, default_expr), indent + 1),
      nil,
      nil,
      indent
    )
    if inner.type ~= ast.TYPE_IDENTIFIER then
      emit_destructure(inner, var_name, indent, ctx, out, kind)
    end
  elseif target.type == ast.TYPE_OBJECT_PATTERN or target.type == ast.TYPE_ARRAY_PATTERN then
    if is_simple_expr(access) then
      emit_destructure(target, access, indent, ctx, out, kind)
    else
      local tmp = fresh_tmp()
      out[#out + 1] = cg.local_decl(tmp, access, indent)
      emit_destructure(target, tmp, indent, ctx, out, kind)
    end
  end
end

local function resolve_obj_key(prop_node, indent, ctx)
  if prop_node.computed then
    return cg.call("_ljs_tostring", { emit(prop_node.key, indent, ctx) })
  elseif prop_node.key.type == ast.TYPE_IDENTIFIER then
    -- Numeric identifier names (e.g. {0: v}) must resolve to the 1-based
    -- integer Lua key so that destructuring finds the value.
    local num = tonumber(prop_node.key.name)
    if num and math.floor(num) == num then
      return cg.call("_ljs_index", { cg.string(prop_node.key.name) })
    end
    return cg.string(prop_node.key.name)
  else
    -- Numeric literal keys must resolve to the 1-based integer Lua key
    -- (matching object storage and the +1 member access convention).
    if prop_node.key.type == ast.TYPE_NUMBER_LITERAL then
      return cg.call("_ljs_index", { cg.string(tostring(prop_node.key.value)) })
    end
    return emit(prop_node.key, indent, ctx)
  end
end

local function emit_simple_obj_prop(prop_node, rhs, indent, ctx, out, emit_fn, kind)
  local key_str = resolve_obj_key(prop_node, indent, ctx)
  local access = cg.member_index(cg.call("_ljs_to_object", { rhs }), key_str)
  emit_fn(prop_node.value, access, indent, ctx, out, kind)
end

emit_destructure = function(pattern, rhs, indent, ctx, out, kind)
  if pattern.type == ast.TYPE_OBJECT_PATTERN then
    out[#out + 1] = cg.expr_stmt(cg.call("_ljs_require_object_coercible", { rhs }), indent)
    local simple = is_simple_object_pattern(pattern) and is_simple_expr(rhs)
    if simple and #pattern.properties == 1 then
      emit_simple_obj_prop(pattern.properties[1], rhs, indent, ctx, out, emit_binding, kind)
    else
      local boxed = fresh_tmp()
      out[#out + 1] = cg.local_decl(boxed, cg.call("_ljs_to_object", { rhs }), indent)
      for _, prop_node in ipairs(pattern.properties) do
        if prop_node.type == ast.TYPE_REST_ELEMENT then
          local collected = {}
          for _, p in ipairs(pattern.properties) do
            if p.type == ast.TYPE_PROPERTY then
              collected[#collected + 1] = resolve_obj_key(p, indent, ctx)
            end
          end
          local keys_expr = cg.array(collected)
          local rest_val = cg.call("_ljs_rest", { boxed, keys_expr })
          if analysis.is_pattern(prop_node.argument) then
            local rest_tmp = fresh_tmp()
            out[#out + 1] = cg.local_decl(rest_tmp, rest_val, indent)
            emit_destructure(prop_node.argument, rest_tmp, indent, ctx, out, kind)
          else
            local rest_name = prop_node.argument.name
            local is_fwd = resolve_var_fwd(ctx, rest_name, kind)
            if is_fwd then
              out[#out + 1] =
                cg.expr_stmt(cg.binop("=", cg.mangle_ident(rest_name), rest_val), indent)
            else
              out[#out + 1] = cg.local_decl(rest_name, rest_val, indent)
            end
          end
        else
          local key_str = resolve_obj_key(prop_node, indent, ctx)
          local access = cg.member_index(boxed, key_str)
          emit_binding(prop_node.value, access, indent, ctx, out, kind)
        end
      end
    end
  elseif pattern.type == ast.TYPE_ARRAY_PATTERN then
    out[#out + 1] = cg.expr_stmt(cg.call("_ljs_require_object_coercible", { rhs }), indent)
    local count = pattern.count or #pattern.elements
    for i = 1, count do
      local elem = pattern.elements[i]
      if elem == nil then
        -- hole: skip
      elseif elem.type == ast.TYPE_REST_ELEMENT then
        local rest_tmp = fresh_tmp()
        local rest_val = cg.iife({
          cg.local_inline("_r", cg.array({ cg.call("table.unpack", { rhs, tostring(i) }) })),
          "_r.n = #" .. rhs .. " - " .. tostring(i - 1),
          cg.return_inline(cg.call("_ljs_arr_lit", { cg.call("_ljs_unpack", { "_r" }) })),
        })
        if analysis.is_pattern(elem.argument) then
          out[#out + 1] = cg.local_decl(rest_tmp, rest_val, indent)
          emit_destructure(elem.argument, rest_tmp, indent, ctx, out, kind)
        else
          local rest_name = elem.argument.name
          local is_fwd = resolve_var_fwd(ctx, rest_name, kind)
          if is_fwd then
            out[#out + 1] =
              cg.expr_stmt(cg.binop("=", cg.mangle_ident(rest_name), rest_val), indent)
          else
            out[#out + 1] = cg.local_decl(rest_name, rest_val, indent)
          end
        end
      else
        local access = cg.member_index(rhs, tostring(i))
        emit_binding(elem, access, indent, ctx, out, kind)
      end
    end
  end
end

local emit_assign_binding
local member_ref
local build_member_ref
local emit_member_ref_inits
local ref_lhs
local emit_ref_inits
local emit_ref_assign
local emit_ref_inits_raw
local emit_ref_box

local function emit_assign_target(target, access, indent, ctx, out)
  if target.type == ast.TYPE_IDENTIFIER then
    local can_assign, strict_ref = check_assign(ctx, target, target.name)
    if strict_ref then
      out[#out + 1] = cg.expr_stmt(
        cg.call("_ljs_strict_write", { cg.string(target.name), cg.mangle_ident(target.name) }),
        indent
      )
      out[#out + 1] = cg.expr_stmt(cg.binop("=", cg.mangle_ident(target.name), access), indent)
    elseif can_assign then
      out[#out + 1] = cg.expr_stmt(cg.binop("=", cg.mangle_ident(target.name), access), indent)
    end
  elseif target.type == ast.TYPE_MEMBER_EXPRESSION then
    local is_proto = analysis.is_proto_member(target)
    if is_proto then
      local obj = emit(target.object, indent, ctx)
      out[#out + 1] = cg.expr_stmt(cg.call("_ljs_set_proto", { obj, access }), indent)
    else
      local r = build_member_ref(target, indent, ctx)
      emit_member_ref_inits(r, indent, out)
      out[#out + 1] = cg.expr_stmt(emit_ref_assign(r, access, ctx.strict), indent)
    end
  elseif target.type == ast.TYPE_ASSIGNMENT_PATTERN then
    local inner = target.left
    if inner.type == ast.TYPE_IDENTIFIER and is_anon_fn_def(target.right) then
      ctx.inferred_name = inner.name
    end
    local default_expr = emit(target.right, indent, ctx)
    ctx.inferred_name = nil
    local var_name
    if inner.type == ast.TYPE_IDENTIFIER then
      var_name = cg.mangle_ident(inner.name)
      local ican_assign, istrict_ref = check_assign(ctx, inner, inner.name)
      if istrict_ref then
        out[#out + 1] = cg.expr_stmt(
          cg.call("_ljs_strict_write", { cg.string(inner.name), var_name }),
          indent
        )
        out[#out + 1] = cg.expr_stmt(cg.binop("=", var_name, access), indent)
      elseif ican_assign then
        out[#out + 1] = cg.expr_stmt(cg.binop("=", var_name, access), indent)
      end
    elseif inner.type == ast.TYPE_MEMBER_EXPRESSION then
      var_name = fresh_tmp()
      out[#out + 1] = cg.local_decl(var_name, access, indent)
      -- Build member ref and apply default BEFORE writing to member,
      -- so the final value (with default) reaches the target in one write.
      local is_proto = analysis.is_proto_member(inner)
      if is_proto then
        local obj = emit(inner.object, indent, ctx)
        out[#out + 1] = cg.if_stmt(
          "_ljs_is_undef(" .. var_name .. ")",
          cg.expr_stmt(cg.binop("=", var_name, default_expr), indent + 1),
          nil,
          nil,
          indent
        )
        out[#out + 1] = cg.expr_stmt(cg.call("_ljs_set_proto", { obj, var_name }), indent)
      else
        local r = build_member_ref(inner, indent, ctx)
        emit_member_ref_inits(r, indent, out)
        out[#out + 1] = cg.if_stmt(
          "_ljs_is_undef(" .. var_name .. ")",
          cg.expr_stmt(cg.binop("=", var_name, default_expr), indent + 1),
          nil,
          nil,
          indent
        )
        out[#out + 1] = cg.expr_stmt(emit_ref_assign(r, var_name, ctx.strict), indent)
      end
      -- Default already applied above; skip the generic if_stmt.
      var_name = nil
    else
      var_name = fresh_tmp()
      out[#out + 1] = cg.local_decl(var_name, access, indent)
      emit_assign_binding(inner, var_name, indent, ctx, out)
    end
    if var_name then
      out[#out + 1] = cg.if_stmt(
        "_ljs_is_undef(" .. var_name .. ")",
        cg.expr_stmt(cg.binop("=", var_name, default_expr), indent + 1),
        nil,
        nil,
        indent
      )
    end
  elseif target.type == ast.TYPE_OBJECT_PATTERN or target.type == ast.TYPE_ARRAY_PATTERN then
    if is_simple_expr(access) then
      emit_assign_binding(target, access, indent, ctx, out)
    else
      local tmp = fresh_tmp()
      out[#out + 1] = cg.local_decl(tmp, access, indent)
      emit_assign_binding(target, tmp, indent, ctx, out)
    end
  end
end

emit_assign_binding = function(pattern, rhs, indent, ctx, out)
  if pattern.type == ast.TYPE_OBJECT_PATTERN then
    out[#out + 1] = cg.expr_stmt(cg.call("_ljs_require_object_coercible", { rhs }), indent)
    local simple = is_simple_object_pattern(pattern) and is_simple_expr(rhs)
    if simple and #pattern.properties == 1 then
      emit_simple_obj_prop(pattern.properties[1], rhs, indent, ctx, out, emit_assign_target)
    else
      local boxed = fresh_tmp()
      out[#out + 1] = cg.local_decl(boxed, cg.call("_ljs_to_object", { rhs }), indent)
      for _, prop_node in ipairs(pattern.properties) do
        if prop_node.type == ast.TYPE_REST_ELEMENT then
          local collected = {}
          for _, p in ipairs(pattern.properties) do
            if p.type == ast.TYPE_PROPERTY then
              collected[#collected + 1] = resolve_obj_key(p, indent, ctx)
            end
          end
          local keys_expr = cg.array(collected)
          local rest_val = cg.call("_ljs_rest", { boxed, keys_expr })
          if analysis.is_pattern(prop_node.argument) then
            local rest_tmp = fresh_tmp()
            out[#out + 1] = cg.local_decl(rest_tmp, rest_val, indent)
            emit_assign_binding(prop_node.argument, rest_tmp, indent, ctx, out)
          else
            emit_assign_target(prop_node.argument, rest_val, indent, ctx, out)
          end
        else
          local key_str = resolve_obj_key(prop_node, indent, ctx)
          local access = cg.member_index(boxed, key_str)
          emit_assign_target(prop_node.value, access, indent, ctx, out)
        end
      end
    end
  elseif pattern.type == ast.TYPE_ARRAY_PATTERN then
    out[#out + 1] = cg.expr_stmt(cg.call("_ljs_require_object_coercible", { rhs }), indent)
    local boxed = fresh_tmp()
    out[#out + 1] = cg.local_decl(boxed, cg.call("_ljs_to_object", { rhs }), indent)
    local count = pattern.count or #pattern.elements
    for i = 1, count do
      local elem = pattern.elements[i]
      if elem == nil then
        -- hole: skip
      elseif elem.type == ast.TYPE_REST_ELEMENT then
        local rest_val = cg.iife({
          cg.local_inline("_r", cg.array({ cg.call("table.unpack", { boxed, tostring(i) }) })),
          "_r.n = #" .. boxed .. " - " .. tostring(i - 1),
          cg.return_inline(cg.call("_ljs_arr_lit", { cg.call("_ljs_unpack", { "_r" }) })),
        })
        if analysis.is_pattern(elem.argument) then
          local rest_tmp = fresh_tmp()
          out[#out + 1] = cg.local_decl(rest_tmp, rest_val, indent)
          emit_assign_binding(elem.argument, rest_tmp, indent, ctx, out)
        else
          emit_assign_target(elem.argument, rest_val, indent, ctx, out)
        end
      else
        local access = cg.member_index(boxed, tostring(i))
        emit_assign_target(elem, access, indent, ctx, out)
      end
    end
  end
end

local function push_for_loop_scope(node, decl_name, pattern_lhs, var_name, member_lhs, ctx)
  fwd_push(ctx)
  if var_name then
    fwd_declare(
      ctx,
      var_name,
      node.left.type == ast.TYPE_VARIABLE_DECLARATION and node.left.kind or "let"
    )
  elseif pattern_lhs and node.left.type == ast.TYPE_VARIABLE_DECLARATION then
    local names = extract_binding_names(decl_name)
    for _, n in ipairs(names) do
      fwd_declare(ctx, n, "let")
    end
  end
end

local function compute_for_loop_prefix(
  node,
  decl_name,
  pattern_lhs,
  var_name,
  member_lhs,
  iter_tmp,
  idx_tmp,
  indent,
  ctx
)
  local is_var = node.left.type == ast.TYPE_VARIABLE_DECLARATION and node.left.kind == "var"
  local prefix
  if pattern_lhs then
    local val_tmp = fresh_tmp()
    local out = {}
    out[#out + 1] = cg.local_decl(val_tmp, cg.member_index(iter_tmp, idx_tmp), indent + 1)
    if node.left.type == ast.TYPE_VARIABLE_DECLARATION then
      local names = extract_binding_names(decl_name)
      if #names > 0 then
        if is_var then
          local hoisted = {}
          local fresh = {}
          for _, n in ipairs(names) do
            if fwd_is_hoisted_var(ctx, n) then
              hoisted[#hoisted + 1] = n
            else
              fresh[#fresh + 1] = n
            end
          end
          if #fresh > 0 then
            out[#out + 1] = cg.local_decl(cg.join(fresh), nil, indent + 1)
          end
          for _, n in ipairs(hoisted) do
            out[#out + 1] =
              cg.expr_stmt(cg.binop("=", cg.mangle_ident(n), "_ljs_undefined"), indent + 1)
          end
        else
          out[#out + 1] = cg.local_decl(cg.join(names), nil, indent + 1)
        end
      end
    end
    emit_assign_binding(decl_name, val_tmp, indent + 1, ctx, out)
    prefix = table.concat(out)
  else
    if member_lhs then
      local obj = emit(node.left.object, indent + 1, ctx)
      local is_proto = analysis.is_proto_member(node.left)
      if is_proto then
        prefix = cg.expr_stmt(
          cg.call("_ljs_set_proto", { obj, cg.member_index(iter_tmp, idx_tmp) }),
          indent + 1
        )
      else
        local prop
        if node.left.computed then
          prop = emit(node.left.property, indent + 1, ctx)
        else
          prop = cg.string(node.left.property.name)
        end
        prefix = cg.expr_stmt(
          cg.binop("=", cg.member_index(obj, prop), cg.member_index(iter_tmp, idx_tmp)),
          indent + 1
        )
      end
    elseif is_var and fwd_is_hoisted_var(ctx, var_name) then
      prefix = cg.expr_stmt(
        cg.binop("=", cg.mangle_ident(var_name), cg.member_index(iter_tmp, idx_tmp)),
        indent + 1
      )
    elseif node.left.type ~= ast.TYPE_VARIABLE_DECLARATION then
      local can_assign, strict_ref = check_assign(ctx, node.left, var_name)
      if strict_ref then
        prefix = cg.expr_stmt(
          cg.call("_ljs_strict_write", { cg.string(var_name), cg.mangle_ident(var_name) }),
          indent + 1
        ) .. "\n" .. cg.expr_stmt(
          cg.binop("=", cg.mangle_ident(var_name), cg.member_index(iter_tmp, idx_tmp)),
          indent + 1
        )
      elseif can_assign then
        prefix = cg.expr_stmt(
          cg.binop("=", cg.mangle_ident(var_name), cg.member_index(iter_tmp, idx_tmp)),
          indent + 1
        )
      else
        prefix = ""
      end
    else
      prefix = cg.local_decl(var_name, cg.member_index(iter_tmp, idx_tmp), indent + 1)
    end
  end
  return prefix
end

gen.VariableDeclaration = function(node, indent, ctx)
  local out = {}
  for _, decl in ipairs(node.declarations) do
    if node.kind == "const" and not decl.init then
      error("SyntaxError: Missing initializer in const declaration", 0)
    end
    local name_type = decl.name.type
    if name_type == ast.TYPE_OBJECT_PATTERN or name_type == ast.TYPE_ARRAY_PATTERN then
      if decl.init then
        local init_expr = emit(decl.init, indent, ctx)
        if is_simple_expr(init_expr) then
          emit_destructure(decl.name, init_expr, indent, ctx, out, node.kind)
        else
          local tmp = fresh_tmp()
          out[#out + 1] = cg.local_decl(tmp, init_expr, indent)
          emit_destructure(decl.name, tmp, indent, ctx, out, node.kind)
        end
      end
    else
      local is_fwd, existing = resolve_var_fwd(ctx, decl.name.name, node.kind)
      local init = decl.init
      if not init then
        if node.kind == "var" and (is_fwd or existing ~= nil) then
          -- pass
        elseif is_fwd then
          out[#out + 1] =
            cg.expr_stmt(cg.binop("=", cg.mangle_ident(decl.name.name), "_ljs_undefined"), indent)
        else
          out[#out + 1] = cg.local_decl(decl.name.name, "_ljs_undefined", indent)
        end
      elseif
        init.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
        or init.type == ast.TYPE_FUNCTION_EXPRESSION
      then
        local is_unique = init.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION
          or (init.type == ast.TYPE_FUNCTION_EXPRESSION and init.is_method)
        local fn = emit_fn(init, indent, ctx, nil, is_unique, cg.mangle_ident(decl.name.name))
        local wrapper = (init.type == ast.TYPE_FUNCTION_EXPRESSION and not init.is_method)
            and "_ljs_ctor"
          or init.type == ast.TYPE_ARROW_FUNCTION_EXPRESSION and "_ljs_arrow_fn"
          or "_ljs_fn"
        local inferred_name
        if init.type == ast.TYPE_FUNCTION_EXPRESSION and init.name then
          inferred_name = cg.string(init.name)
        else
          inferred_name = cg.string(decl.name.name)
        end
        local len = tostring(expected_arg_count(init.params))
        if not is_fwd then
          out[#out + 1] = cg.local_decl(decl.name.name, nil, indent)
        end
        out[#out + 1] = cg.expr_stmt(
          cg.binop(
            "=",
            cg.mangle_ident(decl.name.name),
            cg.call(wrapper, { fn, inferred_name, len })
          ),
          indent
        )
      else
        if is_fwd then
          local expr_ctx = {}
          for k, v in pairs(ctx) do
            expr_ctx[k] = v
          end
          expr_ctx.force_expr = true
          if init.type == ast.TYPE_CLASS_EXPRESSION and not init.name then
            expr_ctx.inferred_name = decl.name.name
          end
          out[#out + 1] = cg.expr_stmt(
            cg.binop("=", cg.mangle_ident(decl.name.name), emit(init, indent, expr_ctx)),
            indent
          )
        else
          local expr_ctx = {}
          for k, v in pairs(ctx) do
            expr_ctx[k] = v
          end
          expr_ctx.force_expr = true
          if init.type == ast.TYPE_CLASS_EXPRESSION and not init.name then
            expr_ctx.inferred_name = decl.name.name
          end
          out[#out + 1] = cg.local_decl(decl.name.name, emit(init, indent, expr_ctx), indent)
        end
      end
    end
  end
  return table.concat(out)
end

gen.ReturnStatement = function(node, indent, ctx)
  if node.argument then
    local expr_ctx = {}
    for k, v in pairs(ctx) do
      expr_ctx[k] = v
    end
    expr_ctx.force_expr = true
    local expr = emit(node.argument, indent, expr_ctx)
    return cg.return_stmt(expr, indent)
  else
    return cg.return_stmt("_ljs_undefined", indent)
  end
end

-- error(msg, 0) — level 0 prevents pcall from adding position info to the message,
-- matching JS throw semantics (the thrown value IS the error).
gen.ThrowStatement = function(node, indent, ctx)
  return cg.expr_stmt(cg.call("error", { emit(node.argument, indent, ctx), "0" }), indent)
end

-- Declarations use the same split pattern as VariableDeclaration for the
-- Lua 5.5 closure upvalue workaround.
gen.FunctionDeclaration = function(node, indent, ctx)
  local fn = emit_fn(node, indent, ctx, nil, nil, cg.mangle_ident(node.name))
  local len = tostring(expected_arg_count(node.params))
  return cg.expr_stmt(
    cg.binop(
      "=",
      cg.mangle_ident(node.name),
      cg.call("_ljs_ctor", { fn, cg.string(node.name), len })
    ),
    indent
  )
end

--- Shared lowering logic for ClassDeclaration and ClassExpression.
-- Extracts the common class compilation into a single function; callers format
-- the result as either a statement (declaration) or expression (IIFE).
-- @param node (table) ClassDeclaration or ClassExpression AST node
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context
-- @param opts (table) { class_name: string, raw_name: string, extra_scope: table|nil }
-- @return (table) { class_name, ctor_init_expr, stmts }
local function lower_class(node, indent, ctx, opts)
  local class_name = opts.class_name
  local raw_name = opts.raw_name
  local extra_scope = opts.extra_scope
  local has_super = node.superClass ~= nil
  local super_code = has_super and emit(node.superClass, indent, ctx) or nil

  -- Per §15.7.14 ClassDefinitionEvaluation:
  --   * constructor / instance-method HomeObject = Class.prototype (steps 15, 26)
  --   * static-method HomeObject                  = Class itself  (step 26)
  -- HasSuperBinding (§9.1.1.3.4) holds for EVERY method/constructor regardless
  -- of `extends`, so each method gets its own super_stack entry while it is
  -- being emitted. SuperCall (super()) additionally needs the parent
  -- constructor, which is only valid in derived constructors.
  local proto_home = cg.member_dot(class_name, "prototype")
  local static_home = class_name
  local parent_ctor = has_super and super_code or nil

  local constructor_method = nil
  local methods = {}
  local statics = {}

  for _, m in ipairs(node.body) do
    if m.kind == "constructor" then
      constructor_method = m
    elseif m.static then
      statics[#statics + 1] = m
    else
      methods[#methods + 1] = m
    end
  end

  local ctor_fn
  -- super.x in a constructor references Class.prototype (its [[HomeObject]]).
  -- The constructor closure is created as part of the class local's
  -- initializer, so it cannot capture that local unless the caller forward-
  -- declares the class name. Only super-PROPERTY needs this (super() uses the
  -- parent constructor, which is already in scope).
  local needs_name_fwd = false
  if constructor_method then
    -- super.x may appear in the body or in a parameter default; both are
    -- emitted inside the constructor closure and reference Class.prototype.
    -- A direct eval in the ctor also references Class.prototype (the super
    -- binding is threaded as _ljs_super_home), so the class name must be
    -- capturable by the closure in that case too.
    local ctor = constructor_method.value
    needs_name_fwd = analysis.uses_super_property(ctor.body)
      or analysis.uses_super_property(ctor.params)
      or analysis.body_has_direct_eval(ctor.body)
      or analysis.body_has_direct_eval(ctor.params)
    local prev_derived_ctor = ctx.in_derived_ctor
    ctx.in_derived_ctor = has_super
    ctx.super_stack[#ctx.super_stack + 1] = { home = proto_home, parent_ctor = parent_ctor }
    ctor_fn = emit_fn(constructor_method.value, indent, ctx, extra_scope, true)
    ctx.super_stack[#ctx.super_stack] = nil
    ctx.in_derived_ctor = prev_derived_ctor
  elseif has_super then
    local params = { "_ljs_this", "..." }
    local body_code =
      cg.expr_stmt(cg.call("_ljs_call_this", { super_code, "_ljs_arrow_this", "..." }), indent + 1)
    body_code = cg.local_decl("_ljs_arrow_this", "_ljs_this", indent + 1) .. body_code
    ctor_fn = cg.fn_expr(cg.join(params), body_code, indent)
  else
    ctor_fn = cg.fn_expr("_ljs_this", "", indent)
  end

  local stmts = {}

  if has_super then
    stmts[#stmts + 1] = cg.binop(
      "=",
      cg.member_dot(class_name, "prototype"),
      cg.call("_ljs_object_create", { cg.nil_val(), cg.member_dot(super_code, "prototype") })
    )
    stmts[#stmts + 1] = cg.binop(
      "=",
      cg.member_dot(cg.member_dot(class_name, "prototype"), "constructor"),
      class_name
    )
  end

  for _, m in ipairs(methods) do
    ctx.super_stack[#ctx.super_stack + 1] = { home = proto_home, parent_ctor = nil }
    local m_fn = emit_fn(m.value, indent, ctx, extra_scope, true)
    ctx.super_stack[#ctx.super_stack] = nil
    local m_name = method_key(m)
    local m_len = tostring(expected_arg_count(m.value.params))
    stmts[#stmts + 1] = cg.binop(
      "=",
      cg.member_index(cg.member_dot(class_name, "prototype"), m_name),
      cg.call("_ljs_fn", { m_fn, m_name, m_len })
    )
  end

  for _, m in ipairs(statics) do
    ctx.super_stack[#ctx.super_stack + 1] = { home = static_home, parent_ctor = nil }
    local m_fn = emit_fn(m.value, indent, ctx, extra_scope, true)
    ctx.super_stack[#ctx.super_stack] = nil
    local m_name = method_key(m)
    local m_len = tostring(expected_arg_count(m.value.params))
    stmts[#stmts + 1] = cg.binop(
      "=",
      cg.member_index(class_name, m_name),
      cg.call("_ljs_fn", { m_fn, m_name, m_len })
    )
  end

  return {
    class_name = class_name,
    ctor_init_expr = cg.call("_ljs_ctor", { ctor_fn, cg.string(raw_name), "0" }),
    stmts = stmts,
    needs_name_fwd = needs_name_fwd,
  }
end

gen.ClassDeclaration = function(node, indent, ctx)
  fwd_declare(ctx, node.name, "let")
  local result = lower_class(node, indent, ctx, {
    class_name = cg.mangle_ident(node.name),
    raw_name = node.name,
    extra_scope = nil,
  })
  local out
  if result.needs_name_fwd then
    -- local Class; Class = ctor — so the constructor closure can capture
    -- Class (its [[HomeObject]] is Class.prototype) as an upvalue.
    out = cg.local_decl(result.class_name, nil, indent)
      .. cg.expr_stmt(cg.binop("=", result.class_name, result.ctor_init_expr), indent)
  else
    out = cg.local_decl(result.class_name, result.ctor_init_expr, indent)
  end
  for _, s in ipairs(result.stmts) do
    out = out .. cg.expr_stmt(s, indent)
  end
  return out
end

gen.ClassExpression = function(node, indent, ctx)
  local extra_scope = node.name and { cg.mangle_ident(node.name) } or nil
  local result = lower_class(node, indent, ctx, {
    class_name = cg.mangle_ident(node.name or "_ljs_class"),
    raw_name = node.name or ctx.inferred_name or "_ljs_class",
    extra_scope = extra_scope,
  })
  local iife_stmts = {}
  if result.needs_name_fwd then
    iife_stmts[#iife_stmts + 1] = cg.local_inline(result.class_name, cg.nil_val())
    iife_stmts[#iife_stmts + 1] = cg.binop("=", result.class_name, result.ctor_init_expr)
  else
    iife_stmts[#iife_stmts + 1] = cg.local_inline(result.class_name, result.ctor_init_expr)
  end
  for _, s in ipairs(result.stmts) do
    iife_stmts[#iife_stmts + 1] = s
  end
  iife_stmts[#iife_stmts + 1] = cg.return_inline(result.class_name)
  return cg.iife(iife_stmts)
end

gen.FunctionExpression = function(node, indent, ctx)
  local callee_ref
  local fn_name_self_ref = node.name and analysis.references_identifier(node.body, node.name)
  local params_ref_args = analysis.params_reference_arguments(node.params)
  if analysis.body_references_arguments(node.body) or params_ref_args or fn_name_self_ref then
    callee_ref = fresh_tmp()
  end
  local fn = emit_fn(node, indent, ctx, nil, node.is_method, callee_ref)
  local len = tostring(expected_arg_count(node.params))
  if node.is_method then
    if callee_ref then
      return cg.iife({
        cg.local_inline(callee_ref, "nil"),
        cg.binop("=", callee_ref, cg.call("_ljs_fn", { fn, cg.string(node.name), len })),
        cg.return_inline(callee_ref),
      })
    end
    return cg.call("_ljs_fn", { fn, cg.string(node.name), len })
  end
  local name = node.name and cg.string(node.name)
    or (ctx.inferred_name and cg.string(ctx.inferred_name) or "nil")
  if callee_ref then
    return cg.iife({
      cg.local_inline(callee_ref, "nil"),
      cg.binop("=", callee_ref, cg.call("_ljs_ctor", { fn, name, len })),
      cg.return_inline(callee_ref),
    })
  end
  return cg.call("_ljs_ctor", { fn, name, len })
end

gen.ArrowFunctionExpression = function(node, indent, ctx)
  local fn = emit_fn(node, indent, ctx, nil, true)
  local len = tostring(expected_arg_count(node.params))
  local name = ctx.inferred_name and cg.string(ctx.inferred_name) or "nil"
  return cg.call("_ljs_arrow_fn", { fn, name, len })
end

-- === Control flow ===

gen.BlockStatement = function(node, indent, ctx)
  fwd_push(ctx)
  local code = emit_body(node.body, indent + 1, ctx)
  fwd_pop(ctx)
  return cg.do_block(code, indent)
end

emit_block_body = function(block_node, indent, ctx)
  fwd_push(ctx)
  local code = emit_body(block_node.body, indent + 1, ctx)
  fwd_pop(ctx)
  return code
end

local function emit_body_returning_last(block_node, indent, ctx)
  local stmts = block_node.body
  fwd_push(ctx)
  local code
  if #stmts > 0 and stmts[#stmts].type == ast.TYPE_EXPRESSION_STATEMENT then
    local prefix = prefix_of(stmts)
    code = emit_body(prefix, indent + 1, ctx)
    local last_expr = emit(stmts[#stmts].expression, indent + 1, ctx)
    code = code .. cg.return_expr(last_expr, indent + 1)
  else
    code = emit_body(stmts, indent + 1, ctx)
  end
  fwd_pop(ctx)
  return cg.do_block(code, indent)
end

local function emit_catch_body_cptn(block_node, indent, ctx)
  local stmts = block_node.body
  if #stmts > 0 and stmts[#stmts].type == ast.TYPE_EXPRESSION_STATEMENT then
    local prefix = prefix_of(stmts)
    local code = emit_body(prefix, indent + 1, ctx)
    local last_expr = emit(stmts[#stmts].expression, indent + 1, ctx)
    code = code .. cg.expr_stmt(cg.binop("=", "_ljs_err", last_expr), indent + 1)
    return code
  end
  local code = emit_block_body(block_node, indent, ctx)
  code = code .. cg.expr_stmt(cg.binop("=", "_ljs_err", "nil"), indent + 1)
  return code
end

emit_controlled_body = function(node, indent, ctx)
  if node.type == ast.TYPE_BLOCK_STATEMENT then
    return emit_block_body(node, indent, ctx)
  end
  return emit(node, indent, ctx)
end

gen.IfStatement = function(node, indent, ctx)
  local test, body, elseifs, else_body = collect_if_chain(node, indent, ctx)
  return cg.if_stmt(test, body, elseifs, else_body, indent)
end

local function get_continue_label(ctx)
  if
    ctx._current_loop_label
    and ctx._label_targets
    and ctx._label_targets[ctx._current_loop_label]
  then
    return ctx._label_targets[ctx._current_loop_label].cont
  end
  return "_continue"
end

local function get_loop_labels(ctx)
  if ctx._current_loop_label then
    return { ctx._current_loop_label }
  end
  return {}
end

local function emit_loop_body(body_node, indent, ctx)
  local cont_label = get_continue_label(ctx)
  local loop_labels = get_loop_labels(ctx)
  local need_continue = has_continue_for(body_node, loop_labels)
  local prev = ctx._current_loop_label
  local prev_cont = ctx._current_continue_label
  ctx._current_loop_label = nil
  ctx._current_continue_label = cont_label
  local body = emit_controlled_body(body_node, indent, ctx)
  ctx._current_loop_label = prev
  ctx._current_continue_label = prev_cont
  return body, need_continue, cont_label
end

local function wrap_continue_body(body, need_continue, cont_label, indent)
  if need_continue then
    return cg.do_block(body, indent + 1) .. cg.label(cont_label, indent + 1)
  end
  return body
end

gen.WhileStatement = function(node, indent, ctx)
  local test_code = emit_test(node.test, indent, ctx)
  local body, need_cont, cont_label = emit_loop_body(node.body, indent, ctx)
  body = wrap_continue_body(body, need_cont, cont_label, indent)
  return cg.while_stmt(test_code, body, indent)
end

-- JS do..while → Lua repeat..until. `until` takes an exit condition, so the
-- test is negated: JS `do {} while(cond)` → Lua `repeat until not cond`.
gen.DoWhileStatement = function(node, indent, ctx)
  local test_code = emit(node.test, indent, ctx)
  local body, need_cont, cont_label = emit_loop_body(node.body, indent, ctx)
  body = wrap_continue_body(body, need_cont, cont_label, indent)
  local negated = cg.unop("not", cg.call("_ljs_to_boolean", { test_code }))
  return cg.repeat_until(negated, body, indent)
end

gen.ForOfStatement = function(node, indent, ctx)
  local decl_name, pattern_lhs, var_name, member_lhs = prepare_for_loop_lhs(node)
  local iterable = emit(node.right, indent, ctx)
  local iter_tmp = fresh_tmp()
  local idx_tmp = fresh_tmp()
  push_for_loop_scope(node, decl_name, pattern_lhs, var_name, member_lhs, ctx)
  local body, need_cont, cont_label = emit_loop_body(node.body, indent, ctx)
  local prefix = compute_for_loop_prefix(
    node,
    decl_name,
    pattern_lhs,
    var_name,
    member_lhs,
    iter_tmp,
    idx_tmp,
    indent,
    ctx
  )
  body = prefix .. body
  body = wrap_continue_body(body, need_cont, cont_label, indent)
  fwd_pop(ctx)
  return cg.local_decl(iter_tmp, cg.call("_ljs_iter_string", { iterable }), indent)
    .. cg.numeric_for(idx_tmp, "1", cg.member_dot(iter_tmp, "length"), body, indent)
end

-- JS for..in → _ljs_for_in_keys(). Iterates own + enumerable keys via
-- _ljs_for_in_keys. Does not walk prototype chain.
gen.ForInStatement = function(node, indent, ctx)
  local decl_name, pattern_lhs, var_name, member_lhs = prepare_for_loop_lhs(node)
  push_for_loop_scope(node, decl_name, pattern_lhs, var_name, member_lhs, ctx)
  local iter_tmp = fresh_tmp()
  local idx_tmp = fresh_tmp()
  local body, need_cont, cont_label = emit_loop_body(node.body, indent, ctx)
  local prefix = compute_for_loop_prefix(
    node,
    decl_name,
    pattern_lhs,
    var_name,
    member_lhs,
    iter_tmp,
    idx_tmp,
    indent,
    ctx
  )
  body = prefix .. body
  body = wrap_continue_body(body, need_cont, cont_label, indent)
  fwd_pop(ctx)
  local keys_expr = cg.call("_ljs_for_in_keys", { emit(node.right, indent, ctx) })
  return cg.local_decl(iter_tmp, keys_expr, indent)
    .. cg.numeric_for(idx_tmp, "1", "#" .. iter_tmp, body, indent)
end

-- C-style for → init statement + while loop. The init is emitted as a separate
-- statement BEFORE the while so it runs once; the update runs at the END of
-- each loop iteration body (before the continue label, if present).
gen.ForStatement = function(node, indent, ctx)
  local parts = {}
  fwd_push(ctx)
  if node.init then
    parts[#parts + 1] = emit(node.init, indent, ctx)
  end
  local test_code = node.test and emit_test(node.test, indent, ctx) or "true"
  local body, has_cont, cont_label = emit_loop_body(node.body, indent, ctx)
  body = wrap_continue_body(body, has_cont, cont_label, indent)
  if node.update and (has_cont or not body_ends_unconditionally(node.body)) then
    local stmt_fn = gen_stmt[node.update.type]
    if stmt_fn then
      body = body .. stmt_fn(node.update, indent + 1, ctx)
    else
      body = body .. cg.expr_stmt(emit(node.update, indent + 1, ctx), indent + 1)
    end
  end
  fwd_pop(ctx)
  parts[#parts + 1] = cg.while_stmt(test_code, body, indent)
  return table.concat(parts)
end

-- Switch lowering: chained if/elseif with fallthrough via `_ljs_matched` flag,
-- wrapped in `for _ = 1, 1 do ... end` so that `break` exits the switch
-- without breaking the enclosing loop. Each case sets `_ljs_matched = true`;
-- subsequent cases check `_ljs_matched or _ljs_sw == test` for fallthrough.
gen.SwitchStatement = function(node, indent, ctx)
  local disc = emit(node.discriminant, indent, ctx)
  local parts = {}
  parts[#parts + 1] = cg.local_decl("_ljs_sw", disc, indent)
  parts[#parts + 1] = cg.local_decl("_ljs_matched", "false", indent)
  fwd_push(ctx)
  local lex_names = {}
  for _, case in ipairs(node.cases) do
    for _, stmt in ipairs(case.consequent) do
      if stmt.type == ast.TYPE_VARIABLE_DECLARATION and stmt.kind ~= "var" then
        for _, decl in ipairs(stmt.declarations) do
          local names = extract_binding_names(decl.name)
          for _, n in ipairs(names) do
            lex_names[#lex_names + 1] = n
          end
        end
      end
    end
  end
  local fwd_decls = ""
  if #lex_names > 0 then
    table.sort(lex_names)
    local seen = {}
    local unique = {}
    for _, n in ipairs(lex_names) do
      if not seen[n] then
        seen[n] = true
        unique[#unique + 1] = n
      end
    end
    fwd_decls = cg.local_decl(table.concat(unique, ", "), nil, indent + 1)
    for _, n in ipairs(unique) do
      fwd_set(ctx, n, "__fwd_var")
    end
  end
  local cases_body = {}
  for _, case in ipairs(node.cases) do
    local case_body = cg.expr_stmt("_ljs_matched = true", indent + 2)
    for _, stmt in ipairs(case.consequent) do
      case_body = case_body .. emit(stmt, indent + 2, ctx)
    end
    if case.test then
      local test_code = emit(case.test, indent, ctx)
      local test_expr = cg.binop("or", "_ljs_matched", cg.binop("==", "_ljs_sw", test_code))
      cases_body[#cases_body + 1] = cg.if_stmt(test_expr, case_body, nil, nil, indent + 1)
    else
      cases_body[#cases_body + 1] = cg.if_stmt("true", case_body, nil, nil, indent + 1)
    end
  end
  fwd_pop(ctx)
  parts[#parts + 1] = cg.numeric_for("_", "1", "1", fwd_decls .. table.concat(cases_body), indent)
  return table.concat(parts)
end

gen.LabelledStatement = function(node, indent, ctx)
  ctx._label_targets = ctx._label_targets or {}

  local is_iteration = ast.labelled_body_is_iteration(node.body)

  if is_iteration then
    if ctx._pending_iteration_label then
      ctx._label_targets[node.label] = ctx._label_targets[ctx._pending_iteration_label]
      local body_code = emit(node.body, indent, ctx)
      return body_code
    end
    local prefix = fresh_label()
    local targets = { brk = prefix .. "_brk", cont = prefix .. "_cont" }
    ctx._label_targets[node.label] = targets
    ctx._pending_iteration_label = node.label
    local prev_loop_label = ctx._current_loop_label
    ctx._current_loop_label = node.label
    local body_code = emit(node.body, indent, ctx)
    ctx._current_loop_label = prev_loop_label
    ctx._pending_iteration_label = nil
    return body_code .. cg.label(targets.brk, indent)
  end

  local prefix = fresh_label()
  local targets = { brk = prefix .. "_brk" }
  ctx._label_targets[node.label] = targets
  local body_code = emit(node.body, indent, ctx)
  ctx._label_targets[node.label] = nil
  return body_code .. cg.label(targets.brk, indent)
end

gen.BreakStatement = function(node, indent, ctx)
  if node.label then
    local targets = ctx._label_targets and ctx._label_targets[node.label]
    if targets then
      return cg.goto_stmt(targets.brk, indent)
    end
  end
  return cg.break_stmt(indent)
end

gen.ContinueStatement = function(node, indent, ctx)
  if node.label then
    local targets = ctx._label_targets and ctx._label_targets[node.label]
    if targets then
      return cg.goto_stmt(targets.cont, indent)
    end
  end
  return cg.goto_stmt(ctx._current_continue_label or "_continue", indent)
end

-- === Exception handling ===

-- try/catch/finally lowering via pcall. Three patterns:
--   1) try+finally (no catch): pcall + finally + conditional rethrow
--   2) try+catch+finally: pcall into (ok, err) + catch if not ok + finally
--   3) try+catch (no finally): pcall into (ok, err) + catch if not ok
-- The pcall wraps the try body in an anonymous function to delimit its scope.
gen.TryStatement = function(node, indent, ctx)
  local rethrow = not not ctx._in_try_pcall
  local cptn = not not ctx._completion_value
  local cf = detect_control_flow(node.block) or {}
  local block = (next(cf) ~= nil) and transform_control_flow(node.block) or node.block

  local prev = ctx._in_try_pcall
  ctx._in_try_pcall = true
  local try_body
  if cptn then
    try_body = emit_body_returning_last(block, indent + 1, ctx)
  else
    try_body = emit(block, indent + 1, ctx)
  end
  ctx._in_try_pcall = prev

  local param = node.handler and node.handler.param
  local param_name = param and param.name
  local param_is_pattern = param and analysis.is_pattern(param)
  local cf_catch = {}
  if node.handler and node.finalizer then
    cf_catch = detect_control_flow(node.handler.body) or {}
  end
  local catch_block_node = node.handler and node.handler.body or nil
  if node.handler and node.finalizer and next(cf_catch) ~= nil then
    catch_block_node = transform_control_flow(node.handler.body)
  end
  local catch_body = ""
  if node.handler then
    fwd_push(ctx)
    if param_name then
      fwd_declare(ctx, param_name, "let")
    end
    local emit_node = catch_block_node or node.handler.body
    local body_code
    local prev2 = ctx._in_try_pcall
    if node.finalizer then
      ctx._in_try_pcall = true
    end
    if cptn then
      body_code = emit_catch_body_cptn(emit_node, indent + 1, ctx)
    else
      body_code = emit_block_body(emit_node, indent + 1, ctx)
    end
    if node.finalizer then
      ctx._in_try_pcall = prev2
    end
    if param_is_pattern then
      local dstr_out = {}
      emit_destructure(param, "_ljs_err", indent + 2, ctx, dstr_out, "let")
      local dstr_code = table.concat(dstr_out)
      catch_body = dstr_code .. body_code
    elseif param_name then
      local local_decl = cg.local_decl(param_name, "_ljs_err", indent + 2)
      catch_body = local_decl .. maybe_insert_semi(local_decl, body_code, indent + 2)
    else
      catch_body = body_code
    end
    fwd_pop(ctx)
  end

  local finalizer_body = ""
  if node.finalizer then
    finalizer_body = emit(node.finalizer, indent, ctx)
  end

  local pcall_fn = cg.fn_expr("", try_body, indent + 1)
  local pcall_expr = cg.call("pcall", { pcall_fn })

  -- Base pcall for the try block
  local pcall_line = cg.local_decl(cg.join({ "_ljs_ok", "_ljs_err" }), pcall_expr, indent)

  if not node.finalizer then
    -- No finally: standard try/catch logic
    local cf_check = sentinel_handler(indent + 1, "_ljs_err", cf, rethrow, ctx)
    local catch_inner = ""
    if node.handler then
      catch_inner = catch_body
    else
      catch_inner = cg.expr_stmt(cg.call("error", { "_ljs_err", "0" }), indent + 2)
    end
    local catch_block =
      cg.if_stmt(cg.unop("not", "_ljs_ok"), cf_check .. catch_inner, nil, nil, indent)
    if cptn then
      return pcall_line .. catch_block .. emit_cptn_return(indent)
    end
    return pcall_line .. catch_block
  end

  -- With finally: we must ensure finally runs even if catch throws.
  -- We'll use a 'handler' pcall if catch is present.
  local sentinel_test = cg.binop(
    "and",
    cg.binop("==", cg.call("type", { "_ljs_err" }), cg.string("table")),
    cg.call("rawget", { "_ljs_err", cg.string("_ljs_cf") })
  )
  local handler_body = ""
  if node.handler then
    handler_body = cg.if_stmt(
      cg.binop("and", cg.unop("not", "_ljs_ok"), cg.unop("not", cg.paren(sentinel_test))),
      catch_body,
      nil,
      nil,
      indent + 1
    )
  end

  -- Wrap catch + try result in ANOTHER pcall if we have a finally
  local wrapper_fn = cg.fn_expr("", handler_body, indent + 1)
  local wrapper_pcall = cg.call("pcall", { wrapper_fn })
  local wrapper_line = cg.local_decl("_ljs_ok_wrap, _ljs_err_wrap", wrapper_pcall, indent)

  -- The finally block runs now
  local result = pcall_line .. wrapper_line .. finalizer_body

  -- Now handle re-throwing or control flow
  -- We need to check both the original try pcall and the wrapper pcall.
  -- If original was a sentinel, it's in `_ljs_err`.
  -- If wrapper failed, the error is in `_ljs_err_wrap`.

  -- First, check for sentinels from the try block.
  local cf_check = sentinel_handler(indent, "_ljs_err", cf, rethrow, ctx)

  -- Then check for sentinels from the catch body (in _ljs_err_wrap).
  local cf_catch_check = ""
  if node.handler and next(cf_catch) ~= nil then
    cf_catch_check = sentinel_handler(indent, "_ljs_err_wrap", cf_catch, rethrow, ctx)
  end

  -- Then handle errors from catch (or rethrow original error if catch didn't run)
  local final_rethrow = cg.if_stmt(
    cg.unop("not", "_ljs_ok_wrap"),
    cg.expr_stmt(cg.call("error", { "_ljs_err_wrap", "0" }), indent + 1),
    nil,
    nil,
    indent
  )

  -- If there was no catch, we still need to rethrow the original error if it wasn't a sentinel.
  if not node.handler then
    final_rethrow = final_rethrow
      .. cg.if_stmt(
        cg.unop("not", "_ljs_ok"),
        cg.expr_stmt(cg.call("error", { "_ljs_err", "0" }), indent + 1),
        nil,
        nil,
        indent
      )
  end

  return result
    .. cf_check
    .. cf_catch_check
    .. final_rethrow
    .. (cptn and emit_cptn_return(indent) or "")
end

-- === Expressions ===

local SIMPLE_OPS = {
  ["+"] = "_ljs_add",
  ["-"] = "_ljs_sub",
  ["*"] = "_ljs_mul",
  ["/"] = "_ljs_div",
  ["**"] = "_ljs_pow",
  ["&"] = "_ljs_band",
  ["|"] = "_ljs_bor",
  ["^"] = "_ljs_bxor",
  ["<<"] = "_ljs_shl",
  [">>"] = "_ljs_shr",
  [">>>"] = "_ljs_usr",
  ["<"] = "_ljs_lt",
  [">"] = "_ljs_gt",
  ["<="] = "_ljs_le",
  [">="] = "_ljs_ge",
  ["instanceof"] = "_ljs_instanceof",
}

local COMPOUND_OPS = {
  ["+="] = "_ljs_add",
  ["-="] = "_ljs_sub",
  ["*="] = "_ljs_mul",
  ["/="] = "_ljs_div",
  ["**="] = "_ljs_pow",
  ["&="] = "_ljs_band",
  ["|="] = "_ljs_bor",
  ["^="] = "_ljs_bxor",
  ["<<="] = "_ljs_shl",
  [">>="] = "_ljs_shr",
  [">>>="] = "_ljs_usr",
}

--- Emit a compound assignment (e.g., `b += 5`) as a Lua expression.
--- Returns an IIFE that evaluates the compound op, assigns to the LHS, and
--- returns the assigned value. Used when a destructuring pattern LHS of `=`
--- has a compound assignment as RHS — the normal emit path produces a statement
--- string which cannot be used as an expression value.
--- Handles member expression LHS (via member_ref) and simple identifier LHS.
local function emit_compound_expr(node, indent, ctx)
  local lhs = node.left
  local can_assign = true
  local strict_ref = false
  if lhs.type == ast.TYPE_IDENTIFIER then
    can_assign, strict_ref = check_assign(ctx, lhs, lhs.name)
  end
  local refs = { build_member_ref(lhs, indent, ctx) }
  local inner_ref = refs[#refs]
  local inner_val = ref_lhs(inner_ref)
  if inner_ref.name then
    local binding = scope_resolve(ctx, lhs, inner_ref.name)
    if not binding and not DEFAULT_GLOBALS[inner_ref.name] then
      inner_val = cg.call("_ljs_ref", { cg.string(inner_ref.name), inner_val })
    end
  end
  local right_val
  if
    node.right.type == ast.TYPE_BINARY_EXPRESSION
    and (COMPOUND_OPS[node.right.operator] or node.right.operator == "%=")
  then
    right_val = emit_compound_expr(node.right, indent, ctx)
  else
    right_val = emit(node.right, indent, ctx)
  end
  local value
  local helper = COMPOUND_OPS[node.operator]
  if helper then
    value = cg.call(helper, { inner_val, right_val })
  else
    value = cg.call("_ljs_mod", {
      cg.call("_ljs_to_number", { inner_val }),
      cg.call("_ljs_to_number", { right_val }),
    })
  end
  local vtmp = fresh_tmp()
  local stmts = {}
  emit_ref_inits(refs, stmts)
  stmts[#stmts + 1] = cg.local_inline(vtmp, value)
  if strict_ref then
    stmts[#stmts + 1] =
      cg.expr_stmt(cg.call("_ljs_strict_write", { cg.string(lhs.name), inner_val }), indent)
  end
  if strict_ref or can_assign then
    for i = #refs, 1, -1 do
      stmts[#stmts + 1] = emit_ref_assign(refs[i], vtmp, ctx.strict)
    end
  end
  stmts[#stmts + 1] = cg.return_inline(vtmp)
  return cg.iife(stmts)
end

gen.BinaryExpression = function(node, indent, ctx)
  local op = node.operator
  if
    op == "="
    and (node.left.type == ast.TYPE_ARRAY_PATTERN or node.left.type == ast.TYPE_OBJECT_PATTERN)
  then
    local right
    if
      node.right.type == ast.TYPE_BINARY_EXPRESSION
      and (COMPOUND_OPS[node.right.operator] or node.right.operator == "%=")
    then
      right = emit_compound_expr(node.right, indent, ctx)
    else
      right = emit(node.right, indent, ctx)
    end
    local tmp = fresh_tmp()
    local out = {}
    out[#out + 1] = cg.local_inline(tmp, right)
    emit_assign_binding(node.left, tmp, indent, ctx, out)
    out[#out + 1] = cg.return_inline(tmp)
    return cg.iife(out)
  end
  if op == "=" and node.right.type == ast.TYPE_BINARY_EXPRESSION then
    local right_op = node.right.operator
    if right_op == "=" then
      local targets = { node.left }
      local current = node.right
      while current.type == ast.TYPE_BINARY_EXPRESSION and current.operator == "=" do
        targets[#targets + 1] = current.left
        current = current.right
      end
      local can_assign = {}
      local strict_ref = {}
      for i, lhs in ipairs(targets) do
        if lhs.type == ast.TYPE_IDENTIFIER then
          can_assign[i], strict_ref[i] = check_assign(ctx, lhs, lhs.name)
        else
          can_assign[i] = true
          strict_ref[i] = false
        end
      end
      local stmts = {}
      local refs = {}
      local is_pattern = {}
      local refs_init = {}
      for i, lhs in ipairs(targets) do
        if lhs.type == ast.TYPE_OBJECT_PATTERN or lhs.type == ast.TYPE_ARRAY_PATTERN then
          is_pattern[i] = true
        else
          is_pattern[i] = false
          local r = build_member_ref(lhs, indent, ctx)
          refs[i] = r
          refs_init[#refs_init + 1] = r
        end
      end
      emit_ref_inits_raw(refs_init, stmts)
      local value
      if
        current.type == ast.TYPE_BINARY_EXPRESSION
        and (COMPOUND_OPS[current.operator] or current.operator == "%=")
      then
        value = emit_compound_expr(current, indent, ctx)
      else
        value = emit(current, indent, ctx)
      end
      local tmp = fresh_tmp()
      stmts[#stmts + 1] = cg.local_inline(tmp, value)
      -- Assign innermost-first. For each target, box (ToObject) then PutValue,
      -- matching spec: each PutValue calls ToObject on its base just before writing.
      for i = #targets, 1, -1 do
        if strict_ref[i] then
          stmts[#stmts + 1] = cg.expr_stmt(
            cg.call(
              "_ljs_strict_write",
              { cg.string(targets[i].name), cg.mangle_ident(targets[i].name) }
            ),
            indent
          )
          stmts[#stmts + 1] = cg.binop("=", cg.mangle_ident(targets[i].name), tmp)
        elseif not can_assign[i] then
          -- skip
        elseif is_pattern[i] then
          emit_assign_binding(targets[i], tmp, indent, ctx, stmts)
        else
          local r = refs[i]
          if r.base_code then
            stmts[#stmts + 1] = cg.binop("=", r.tmp, cg.call("_ljs_to_object", { r.tmp }))
          end
          if r.key_tmp then
            stmts[#stmts + 1] = cg.binop("=", r.key_tmp, cg.call("_ljs_index", { r.key_tmp }))
          end
          stmts[#stmts + 1] = emit_ref_assign(r, tmp, ctx.strict)
        end
      end
      stmts[#stmts + 1] = cg.return_inline(tmp)
      return cg.iife(stmts)
    elseif COMPOUND_OPS[right_op] or right_op == "%=" then
      -- a = b += 5  or  a = b %= 5
      -- Per §13.15.2: evaluate LHS refs outer→inner, compute value,
      -- then PutValue inner→outer (reverse of evaluation order)
      local targets = { node.left, node.right.left }
      local can_assign = {}
      local strict_ref = {}
      for i, lhs in ipairs(targets) do
        if lhs.type == ast.TYPE_IDENTIFIER then
          can_assign[i], strict_ref[i] = check_assign(ctx, lhs, lhs.name)
        else
          can_assign[i] = true
          strict_ref[i] = false
        end
      end
      local refs = {}
      for _, lhs in ipairs(targets) do
        refs[#refs + 1] = build_member_ref(lhs, indent, ctx)
      end
      local inner_val = ref_lhs(refs[#refs])
      do
        local inner_ref = refs[#refs]
        if inner_ref.name then
          local binding = scope_resolve(ctx, targets[#targets], inner_ref.name)
          if not binding and not DEFAULT_GLOBALS[inner_ref.name] then
            inner_val = cg.call("_ljs_ref", { cg.string(inner_ref.name), inner_val })
          end
        end
      end
      local right_val = emit(node.right.right, indent, ctx)
      local value
      local helper = COMPOUND_OPS[right_op]
      if helper then
        value = cg.call(helper, { inner_val, right_val })
      else
        value = cg.call("_ljs_mod", {
          cg.call("_ljs_to_number", { inner_val }),
          cg.call("_ljs_to_number", { right_val }),
        })
      end
      local tmp = fresh_tmp()
      local stmts = {}
      emit_ref_inits_raw(refs, stmts)
      -- Box inner refs with immediate ToObject then _ljs_index (needed for compound GetValue)
      for i = #refs, 2 do
        if refs[i].base_code then
          stmts[#stmts + 1] = cg.binop("=", refs[i].tmp, cg.call("_ljs_to_object", { refs[i].tmp }))
        end
        if refs[i].key_tmp then
          stmts[#stmts + 1] =
            cg.binop("=", refs[i].key_tmp, cg.call("_ljs_index", { refs[i].key_tmp }))
        end
      end
      stmts[#stmts + 1] = cg.local_inline(tmp, value)
      -- Assign inner target(s) first (PutValue for compound)
      for i = #refs, 2, -1 do
        if strict_ref[i] then
          stmts[#stmts + 1] = cg.expr_stmt(
            cg.call("_ljs_strict_write", { cg.string(targets[i].name), ref_lhs(refs[i]) }),
            indent
          )
          stmts[#stmts + 1] = emit_ref_assign(refs[i], tmp, ctx.strict)
        elseif can_assign[i] then
          stmts[#stmts + 1] = emit_ref_assign(refs[i], tmp, ctx.strict)
        end
      end
      -- Box outer ref (deferred ToObject then _ljs_index for simple = PutValue)
      if refs[1].base_code then
        stmts[#stmts + 1] = cg.binop("=", refs[1].tmp, cg.call("_ljs_to_object", { refs[1].tmp }))
      end
      if refs[1].key_tmp then
        stmts[#stmts + 1] =
          cg.binop("=", refs[1].key_tmp, cg.call("_ljs_index", { refs[1].key_tmp }))
      end
      -- Assign outer target (PutValue for simple =)
      if strict_ref[1] then
        stmts[#stmts + 1] = cg.expr_stmt(
          cg.call("_ljs_strict_write", { cg.string(targets[1].name), ref_lhs(refs[1]) }),
          indent
        )
        stmts[#stmts + 1] = emit_ref_assign(refs[1], tmp, ctx.strict)
      elseif can_assign[1] then
        stmts[#stmts + 1] = emit_ref_assign(refs[1], tmp, ctx.strict)
      end
      stmts[#stmts + 1] = cg.return_inline(tmp)
      return cg.iife(stmts)
    end
  end
  local ident_can_assign = true
  local ident_strict_ref = false
  local ident_lhs = node.left.type == ast.TYPE_IDENTIFIER
  if ident_lhs then
    if op == "=" or COMPOUND_OPS[op] or op == "%=" then
      ident_can_assign, ident_strict_ref = check_assign(ctx, node.left, node.left.name)
    end
  end
  if op == "=" and node.left.type == ast.TYPE_MEMBER_EXPRESSION then
    local lhs = node.left
    local is_proto = analysis.is_proto_member(lhs)
    if is_proto then
      local obj = emit(lhs.object, indent, ctx)
      local value = emit(node.right, indent, ctx)
      return cg.call("_ljs_set_proto", { obj, value })
    end
    -- Computed member LHS with non-literal key: use deferred ToObject to
    -- preserve JS evaluation order (base → key → ToObject → assign).
    if
      lhs.computed
      and lhs.property.type ~= ast.TYPE_STRING_LITERAL
      and lhs.property.type ~= ast.TYPE_NUMBER_LITERAL
    then
      local refs = { build_member_ref(lhs, indent, ctx) }
      local right_val = emit(node.right, indent, ctx)
      local tmp = fresh_tmp()
      local stmts = {}
      emit_ref_inits_raw(refs, stmts)
      stmts[#stmts + 1] = cg.local_inline(tmp, right_val)
      emit_ref_box(refs, stmts)
      stmts[#stmts + 1] = emit_ref_assign(refs[1], tmp, ctx.strict)
      if ctx.force_expr then
        stmts[#stmts + 1] = cg.return_inline(tmp)
      end
      return cg.iife(stmts)
    end
    -- Member `=`: defer ToObject until after RHS, per §13.15.2.
    local refs = { build_member_ref(node.left, indent, ctx) }
    local right_val = emit(node.right, indent, ctx)
    local tmp = fresh_tmp()
    local stmts = {}
    emit_ref_inits_raw(refs, stmts)
    stmts[#stmts + 1] = cg.local_inline(tmp, right_val)
    emit_ref_box(refs, stmts)
    stmts[#stmts + 1] = emit_ref_assign(refs[1], tmp, ctx.strict)
    if ctx.force_expr then
      stmts[#stmts + 1] = cg.return_inline(tmp)
      return cg.iife(stmts)
    else
      return table.concat(stmts, "\n")
    end
  end
  local expr_ctx = {}
  for k, v in pairs(ctx) do
    expr_ctx[k] = v
  end
  expr_ctx.force_expr = true
  local left
  local left_read
  local is_assign_op = op == "=" or COMPOUND_OPS[op] or op == "%="
  if ident_lhs and is_assign_op then
    left = cg.ident(node.left.name)
    left_read = emit(node.left, indent, expr_ctx)
  else
    left = emit(node.left, indent, expr_ctx)
    left_read = left
  end
  if op == "=" and ident_lhs and is_anon_fn_def(node.right) then
    expr_ctx.inferred_name = node.left.name
  end
  local right = emit(node.right, indent, expr_ctx)
  expr_ctx.inferred_name = nil
  local helper = SIMPLE_OPS[op]
  if helper then
    return cg.call(helper, { left, right })
  end
  local compound_helper = COMPOUND_OPS[op]
  if compound_helper then
    if not ident_can_assign then
      return emit_compound_expr(node, indent, ctx)
    end
    if ctx.force_expr or node.left.type == ast.TYPE_MEMBER_EXPRESSION then
      return emit_compound_expr(node, indent, ctx)
    else
      return cg.binop("=", left, cg.call(compound_helper, { left_read, right }))
    end
  end
  if op == "%=" then
    if not ident_can_assign then
      return emit_compound_expr(node, indent, ctx)
    end
    if ctx.force_expr or node.left.type == ast.TYPE_MEMBER_EXPRESSION then
      return emit_compound_expr(node, indent, ctx)
    else
      return cg.binop(
        "=",
        left,
        cg.call(
          "_ljs_mod",
          { cg.call("_ljs_to_number", { left_read }), cg.call("_ljs_to_number", { right }) }
        )
      )
    end
  end
  if op == "=" then
    if not ident_can_assign then
      local tmp = fresh_tmp()
      if ident_strict_ref then
        return cg.iife({
          cg.local_inline(tmp, right),
          cg.expr_stmt(cg.call("_ljs_strict_write", { cg.string(node.left.name), left }), indent),
          cg.binop("=", left, tmp),
          cg.return_inline(tmp),
        })
      end
      return cg.iife({
        cg.local_inline(tmp, right),
        cg.return_inline(tmp),
      })
    end
    if ctx.force_expr then
      local tmp = fresh_tmp()
      return cg.iife({
        cg.local_inline(tmp, right),
        cg.binop("=", left, tmp),
        cg.return_inline(tmp),
      })
    else
      return cg.binop("=", left, right)
    end
  elseif op == "===" then
    return cg.call("_ljs_strict_eq", { left, right })
  elseif op == "!==" then
    return cg.unop("not", cg.call("_ljs_strict_eq", { left, right }))
  -- Equality with helper
  elseif op == "==" then
    return cg.call("_ljs_eq", { left, right })
  elseif op == "!=" then
    return cg.unop("not", cg.call("_ljs_eq", { left, right }))
  -- Logical (IIFE short-circuit)
  elseif op == "&&" then
    return cg.iife({
      cg.local_inline("_ljs_v", left),
      cg.inline_if_return(cg.call("_ljs_to_boolean", { "_ljs_v" }), right, "_ljs_v"),
    })
  elseif op == "||" then
    return cg.iife({
      cg.local_inline("_ljs_v", left),
      cg.inline_if_return(cg.call("_ljs_to_boolean", { "_ljs_v" }), "_ljs_v", right),
    })
  elseif op == "??" then
    return cg.iife({
      cg.local_inline("_ljs_v", left),
      cg.inline_if_return(cg.call("_ljs_is_nilish", { "_ljs_v" }), right, "_ljs_v"),
    })
  elseif op == "||=" or op == "&&=" or op == "??=" then
    local is_simple_ident = node.left.type == ast.TYPE_IDENTIFIER
    local can_assign = true
    local strict_ref = false
    if is_simple_ident then
      can_assign, strict_ref = check_assign(ctx, node.left, node.left.name)
    end

    local skip_condition
    if op == "||=" then
      skip_condition = function(v)
        return cg.call("_ljs_to_boolean", { v })
      end
    elseif op == "&&=" then
      skip_condition = function(v)
        return cg.unop("not", cg.call("_ljs_to_boolean", { v }))
      end
    else
      skip_condition = function(v)
        return cg.unop("not", cg.call("_ljs_is_nilish", { v }))
      end
    end

    if is_simple_ident then
      local lhs = cg.ident(node.left.name)
      local lhs_read = emit(node.left, indent, expr_ctx)
      if is_anon_fn_def(node.right) then
        expr_ctx.inferred_name = node.left.name
      end
      local right_val = emit(node.right, indent, expr_ctx)
      expr_ctx.inferred_name = nil
      if not can_assign then
        local stmts = {
          cg.local_inline("_ljs_v", lhs_read),
        }
        stmts[#stmts + 1] = cg.if_return(skip_condition("_ljs_v"), "_ljs_v")
        if strict_ref then
          stmts[#stmts + 1] = cg.expr_stmt(
            cg.call("_ljs_strict_write", { cg.string(node.left.name), lhs_read }),
            indent
          )
        end
        stmts[#stmts + 1] = cg.local_inline("_ljs_v", right_val)
        stmts[#stmts + 1] = cg.binop("=", lhs, "_ljs_v")
        stmts[#stmts + 1] = cg.return_inline("_ljs_v")
        return cg.iife(stmts)
      end
      local stmts = {
        cg.local_inline("_ljs_v", lhs_read),
      }
      stmts[#stmts + 1] = cg.if_return(skip_condition("_ljs_v"), "_ljs_v")
      stmts[#stmts + 1] = cg.local_inline("_ljs_v", right_val)
      stmts[#stmts + 1] = cg.binop("=", lhs, "_ljs_v")
      if ctx.force_expr then
        stmts[#stmts + 1] = cg.return_inline("_ljs_v")
      end
      return cg.iife(stmts)
    else
      local refs = { build_member_ref(node.left, indent, ctx) }
      local inner_ref = refs[#refs]
      local inner_val = ref_lhs(inner_ref)
      if inner_ref.name then
        local binding = scope_resolve(ctx, node.left, inner_ref.name)
        if not binding and not DEFAULT_GLOBALS[inner_ref.name] then
          inner_val = cg.call("_ljs_ref", { cg.string(inner_ref.name), inner_val })
        end
      end
      local right_val = emit(node.right, indent, expr_ctx)
      local stmts = {}
      emit_ref_inits(refs, stmts)
      stmts[#stmts + 1] = cg.local_inline("_ljs_v", inner_val)
      stmts[#stmts + 1] = cg.if_return(skip_condition("_ljs_v"), "_ljs_v")
      stmts[#stmts + 1] = cg.local_inline("_ljs_v", right_val)
      if can_assign then
        for i = #refs, 1, -1 do
          stmts[#stmts + 1] = emit_ref_assign(refs[i], "_ljs_v", ctx.strict)
        end
      end
      stmts[#stmts + 1] = cg.return_inline("_ljs_v")
      return cg.iife(stmts)
    end
  -- in operator
  elseif op == "in" then
    local key_code
    if node.left.type == ast.TYPE_STRING_LITERAL then
      local sv = node.left.value
      local n = tonumber(sv)
      if n and math.floor(n) == n and n >= 0 and tostring(n) == sv then
        key_code = cg.call("_ljs_index", { left })
      else
        key_code = left
      end
    elseif node.left.type == ast.TYPE_NUMBER_LITERAL then
      key_code = cg.binop("+", cg.paren(left), "1")
    else
      key_code = cg.call("_ljs_index", { left })
    end
    local right_expr = right:sub(1, 1) == "{" and cg.paren(right) or right
    return cg.call("_ljs_has_property", { right_expr, key_code })
  -- Arithmetic special: modulo
  elseif op == "%" then
    return cg.call(
      "_ljs_mod",
      { cg.call("_ljs_to_number", { left }), cg.call("_ljs_to_number", { right }) }
    )
  else
    return cg.binop(op, left, right)
  end
end

gen.UnaryExpression = function(node, indent, ctx)
  if
    node.operator == "-"
    and node.argument.type == ast.TYPE_NUMBER_LITERAL
    and node.argument.value == 0
  then
    return cg.paren(cg.binop("/", cg.unop("-", "1"), "math.huge"))
  end
  local expr = emit(node.argument, indent, ctx)
  if node.operator == "!" then
    return cg.unop("not", cg.call("_ljs_to_boolean", { expr }))
  elseif node.operator == "~" then
    return cg.call("_ljs_bnot", { expr })
  elseif node.operator == "+" then
    return cg.call("_ljs_to_number", { expr })
  end
  return cg.call("_ljs_neg", { expr })
end

--- Compute the Lua key for a MemberExpression.
-- Computed string keys are used as-is. Computed non-string keys (numbers) get
-- +1 to convert JS 0-based indices to Lua 1-based. Non-computed keys become
-- Lua string keys via cg.string().
-- @param node (table) MemberExpression AST node
-- @param indent (number) Current indentation level
-- @param ctx (table) Transpilation context
-- @return (string) Lua expression for the key
local function member_key(node, indent, ctx)
  if node.computed then
    if node.property.type == ast.TYPE_STRING_LITERAL then
      local sv = node.property.value
      local n = tonumber(sv)
      if n and math.floor(n) == n and n >= 0 and tostring(n) == sv then
        return cg.call("_ljs_index", { emit(node.property, indent, ctx) })
      end
      return emit(node.property, indent, ctx)
    end
    if node.property.type == ast.TYPE_NUMBER_LITERAL then
      return cg.binop("+", cg.paren(emit(node.property, indent, ctx)), "1")
    end
    return cg.call("_ljs_index", { emit(node.property, indent, ctx) })
  end
  return cg.string(node.property.name)
end

member_ref = function(node, indent, ctx)
  if node.type ~= ast.TYPE_MEMBER_EXPRESSION then
    return nil, nil, nil
  end
  local obj
  if node.object.type == ast.TYPE_SUPER_EXPRESSION then
    -- GetSuperBase (spec §9.1.1.3.5): home.[[GetPrototypeOf]](), lazy.
    obj = super_base_expr(ctx)
  else
    obj = emit(node.object, indent, ctx)
  end
  if node.computed then
    local key = member_key(node, indent, ctx)
    local raw_key = emit(node.property, indent, ctx)
    return obj, nil, key, obj, raw_key -- 5th value = raw key without _ljs_index
  end
  return obj, node.property.name, nil, obj -- 4th value = raw base_code for deferred ToObject
end

build_member_ref = function(lhs, indent, ctx)
  local obj_code, prop_name, key_code, base_code, raw_key_code = member_ref(lhs, indent, ctx)
  if not obj_code then
    return { name = lhs.name }
  end
  local entry = { tmp = fresh_tmp(), obj_code = obj_code }
  if key_code then
    entry.key_tmp = fresh_tmp()
    entry.key_code = raw_key_code or key_code -- use raw key when available (defer _ljs_index)
  else
    entry.prop_name = prop_name
  end
  if base_code then
    entry.base_code = base_code
  end
  -- Mark super[key] / super.prop in derived constructors so that the
  -- uninitialized-this check can be emitted before key evaluation.
  if
    lhs.type == ast.TYPE_MEMBER_EXPRESSION
    and lhs.object.type == ast.TYPE_SUPER_EXPRESSION
    and ctx.in_derived_ctor
  then
    entry.is_super_derived = true
  end
  return entry
end

emit_member_ref_inits = function(r, indent, out)
  if r.obj_code then
    out[#out + 1] = cg.local_decl(r.tmp, r.obj_code, indent)
  end
  if r.key_tmp then
    out[#out + 1] = cg.local_decl(r.key_tmp, r.key_code, indent)
  end
  if r.base_code then
    out[#out + 1] = cg.expr_stmt(cg.binop("=", r.tmp, cg.call("_ljs_to_object", { r.tmp })), indent)
  end
  -- Apply _ljs_index (ToPropertyKey) after ToObject, matching spec order.
  if r.key_tmp then
    out[#out + 1] =
      cg.expr_stmt(cg.binop("=", r.key_tmp, cg.call("_ljs_index", { r.key_tmp })), indent)
  end
end

ref_lhs = function(r)
  if r.name then
    return cg.mangle_ident(r.name)
  end
  if r.key_tmp then
    return cg.member_index(r.tmp, r.key_tmp)
  end
  return cg.member_dot(r.tmp, r.prop_name)
end

emit_ref_inits = function(refs, stmts)
  for _, r in ipairs(refs) do
    -- For super[key] / super.prop in derived constructors, check that
    -- this is initialized before evaluating the key expression (§13.3.7.1).
    if r.is_super_derived then
      stmts[#stmts + 1] =
        "if not _ljs_this_init then _ljs_ref_error(\"Must call super() before accessing 'this'\") end"
    end
    if r.obj_code then
      stmts[#stmts + 1] = cg.local_inline(r.tmp, r.obj_code)
    end
    if r.key_tmp then
      stmts[#stmts + 1] = cg.local_inline(r.key_tmp, r.key_code)
    end
  end
  -- After all ref inits, box the object for member refs.
  -- _ljs_to_object is deferred so key evaluation happens first,
  -- matching spec order: evaluate base → evaluate key → ToObject → ToPropertyKey.
  for _, r in ipairs(refs) do
    if r.base_code then
      stmts[#stmts + 1] = cg.binop("=", r.tmp, cg.call("_ljs_to_object", { r.tmp }))
    end
    if r.key_tmp then
      stmts[#stmts + 1] = cg.binop("=", r.key_tmp, cg.call("_ljs_index", { r.key_tmp }))
    end
  end
end

--- Saves raw base and key without applying ToObject.
--- Used in simple `=` assignment paths where ToObject must be deferred until after RHS.
emit_ref_inits_raw = function(refs, stmts)
  for _, r in ipairs(refs) do
    if r.is_super_derived then
      stmts[#stmts + 1] =
        "if not _ljs_this_init then _ljs_ref_error(\"Must call super() before accessing 'this'\") end"
    end
    if r.obj_code then
      stmts[#stmts + 1] = cg.local_inline(r.tmp, r.obj_code)
    end
    if r.key_tmp then
      stmts[#stmts + 1] = cg.local_inline(r.key_tmp, r.key_code)
    end
  end
end

--- Applies _ljs_to_object and _ljs_index to all refs that have base_code/key_tmp.
--- Called AFTER RHS evaluation in simple `=` assignment paths.
--- Spec order for PutValue: ToObject → ToPropertyKey.
emit_ref_box = function(refs, stmts)
  for _, r in ipairs(refs) do
    if r.base_code then
      stmts[#stmts + 1] = cg.binop("=", r.tmp, cg.call("_ljs_to_object", { r.tmp }))
    end
    if r.key_tmp then
      stmts[#stmts + 1] = cg.binop("=", r.key_tmp, cg.call("_ljs_index", { r.key_tmp }))
    end
  end
end

--- Emit a property write. In strict mode, uses _ljs_put_strict to throw
--- on non-writable / no-setter properties. For identifier refs, always uses
--- direct Lua assignment (no descriptor check needed).
emit_ref_assign = function(r, value, strict)
  if strict and not r.name then
    local key
    if r.key_tmp then
      key = r.key_tmp
    else
      key = cg.string(r.prop_name)
    end
    return cg.call("_ljs_put_strict", { r.tmp, key, value })
  end
  return cg.binop("=", ref_lhs(r), value)
end

local function delete_key_and_obj(arg, indent, ctx)
  if arg.type ~= ast.TYPE_MEMBER_EXPRESSION then
    return nil, nil
  end
  local obj = emit(arg.object, indent, ctx)
  local key = member_key(arg, indent, ctx)
  local raw_key = arg.computed and emit(arg.property, indent, ctx) or nil
  local needs_defer = arg.computed
    and arg.property.type ~= ast.TYPE_STRING_LITERAL
    and arg.property.type ~= ast.TYPE_NUMBER_LITERAL
  if not needs_defer then
    obj = cg.call("_ljs_to_object", { obj })
  end
  return obj, key, needs_defer, raw_key
end

gen.DeleteExpression = function(node, indent, ctx)
  -- delete super.prop / delete super[expr] — always throws ReferenceError (§13.5.1.2 step 4.b)
  local arg = node.argument
  if arg.type == ast.TYPE_MEMBER_EXPRESSION and arg.object.type == ast.TYPE_SUPER_EXPRESSION then
    if arg.computed then
      -- Evaluate key for side effects, then throw ReferenceError
      local key_expr = emit(arg.property, indent, ctx)
      return cg.iife({
        cg.local_inline(fresh_tmp(), key_expr),
        cg.return_inline(cg.call("_ljs_ref_error", { "\"Unsupported reference to 'super'\"" })),
      })
    end
    return cg.call("_ljs_ref_error", { "\"Unsupported reference to 'super'\"" })
  end
  local base_or_obj, key, needs_defer, raw_key = delete_key_and_obj(node.argument, indent, ctx)
  if base_or_obj then
    local fn = ctx.strict and "_ljs_delete_strict" or "_ljs_delete"
    if needs_defer then
      local base_tmp = fresh_tmp()
      local key_tmp = fresh_tmp()
      return cg.iife({
        cg.local_inline(base_tmp, base_or_obj),
        cg.local_inline(key_tmp, raw_key),
        cg.binop("=", base_tmp, cg.call("_ljs_to_object", { base_tmp })),
        cg.binop("=", key_tmp, cg.call("_ljs_index", { key_tmp })),
        cg.return_inline(cg.call(fn, { base_tmp, key_tmp })),
      })
    end
    return cg.call(fn, { base_or_obj, key })
  end
  local arg = node.argument
  if arg.type == ast.TYPE_CHAIN_EXPRESSION then
    local stmts = {}
    stmts[#stmts + 1] = cg.local_inline("_t", emit(arg.expression, indent, ctx))
    local n = #arg.chain
    for i = 1, n do
      local elem = arg.chain[i]
      local is_optional = elem.kind:sub(1, 9) == "optional-"
      local actual_kind = is_optional and elem.kind:sub(10) or elem.kind
      if is_optional then
        stmts[#stmts + 1] = cg.if_return(cg.call("_ljs_is_nilish", { "_t" }), "true")
      end
      if i == n and actual_kind == "member" then
        local key = member_key(elem, indent, ctx)
        local raw_key = elem.computed and emit(elem.property, indent, ctx) or nil
        if elem.computed then
          local key_tmp = fresh_tmp()
          stmts[#stmts + 1] = cg.local_inline(key_tmp, raw_key or key)
          stmts[#stmts + 1] = cg.binop("=", "_t", cg.call("_ljs_to_object", { "_t" }))
          stmts[#stmts + 1] = cg.binop("=", key_tmp, cg.call("_ljs_index", { key_tmp }))
          local fn = ctx.strict and "_ljs_delete_strict" or "_ljs_delete"
          stmts[#stmts + 1] = cg.return_inline(cg.call(fn, { "_t", key_tmp }))
        else
          local obj = cg.call("_ljs_to_object", { "_t" })
          local fn = ctx.strict and "_ljs_delete_strict" or "_ljs_delete"
          stmts[#stmts + 1] = cg.return_inline(cg.call(fn, { obj, key }))
        end
      elseif actual_kind == "member" then
        if elem.computed then
          local key = member_key(elem, indent, ctx)
          local key_tmp = fresh_tmp()
          stmts[#stmts + 1] = cg.local_inline(key_tmp, key)
          stmts[#stmts + 1] = cg.binop("=", "_t", cg.call("_ljs_to_object", { "_t" }))
          stmts[#stmts + 1] = cg.local_inline("_t", cg.member_index("_t", key_tmp))
        else
          local obj = cg.call("_ljs_to_object", { "_t" })
          stmts[#stmts + 1] = cg.local_inline("_t", cg.member_dot(obj, elem.property.name))
        end
      end
    end
    return cg.iife(stmts)
  end
  if arg.type == ast.TYPE_UNDEFINED_LITERAL then
    return "false"
  end
  if arg.type == ast.TYPE_IDENTIFIER then
    if arg.name == "NaN" or arg.name == "Infinity" then
      return "false"
    end
    if scope_resolve(ctx, arg, arg.name) then
      return "false"
    end
  end
  return "true"
end

gen.TypeofExpression = function(node, indent, ctx)
  local saved = ctx.no_ref_check
  if node.argument.type == ast.TYPE_IDENTIFIER then
    ctx.no_ref_check = true
  end
  local arg = emit(node.argument, indent, ctx)
  ctx.no_ref_check = saved
  return cg.call("_ljs_typeof", { arg })
end

gen.VoidExpression = function(node, indent, ctx)
  local expr = emit(node.argument, indent, ctx)
  return cg.iife({ cg.local_inline("_", expr), cg.return_inline("_ljs_undefined") })
end

-- Expression-context ++/--: wrapped in IIFE to return the value.
-- Prefix returns the new value; postfix saves old value, increments, returns old.
gen.UpdateExpression = function(node, indent, ctx)
  local can_assign = true
  local strict_ref = false
  local is_ident = node.argument.type == ast.TYPE_IDENTIFIER
  if is_ident then
    can_assign, strict_ref = check_assign(ctx, node.argument, node.argument.name)
  end

  -- Computed member expression with non-literal key: use deferred ToObject
  -- to preserve JS evaluation order (base → key → ToObject → read/write).
  local is_computed_member = node.argument.type == ast.TYPE_MEMBER_EXPRESSION
    and node.argument.computed
    and node.argument.property.type ~= ast.TYPE_STRING_LITERAL
    and node.argument.property.type ~= ast.TYPE_NUMBER_LITERAL

  if is_computed_member then
    local refs = { build_member_ref(node.argument, indent, ctx) }
    local inner_ref = refs[#refs]
    local inner_val = ref_lhs(inner_ref)
    local val
    if node.operator == "++" then
      val = cg.binop("+", cg.call("_ljs_to_number", { inner_val }), "1")
    else
      val = cg.call("_ljs_sub", { inner_val, "1" })
    end
    if not can_assign then
      if node.prefix then
        return val
      end
      return cg.call("_ljs_to_number", { inner_val })
    end
    local stmts = {}
    emit_ref_inits(refs, stmts)
    if node.prefix then
      local vtmp = fresh_tmp()
      stmts[#stmts + 1] = cg.local_inline(vtmp, val)
      stmts[#stmts + 1] = emit_ref_assign(inner_ref, vtmp, ctx.strict)
      stmts[#stmts + 1] = cg.return_inline(vtmp)
    else
      local old_tmp = fresh_tmp()
      stmts[#stmts + 1] = cg.local_inline(old_tmp, cg.call("_ljs_to_number", { inner_val }))
      stmts[#stmts + 1] = emit_ref_assign(inner_ref, val, ctx.strict)
      stmts[#stmts + 1] = cg.return_inline(old_tmp)
    end
    return cg.iife(stmts)
  end

  -- Strict mode: member expression (non-computed or computed-literal) update
  -- must use _ljs_put_strict to throw on non-writable
  if ctx.strict and node.argument.type == ast.TYPE_MEMBER_EXPRESSION and not is_ident then
    local refs = { build_member_ref(node.argument, indent, ctx) }
    local inner_ref = refs[#refs]
    local inner_val = ref_lhs(inner_ref)
    local val
    if node.operator == "++" then
      val = cg.binop("+", cg.call("_ljs_to_number", { inner_val }), "1")
    else
      val = cg.call("_ljs_sub", { inner_val, "1" })
    end
    if not can_assign then
      if node.prefix then
        return val
      end
      return cg.call("_ljs_to_number", { inner_val })
    end
    local stmts = {}
    emit_ref_inits(refs, stmts)
    if node.prefix then
      local vtmp = fresh_tmp()
      stmts[#stmts + 1] = cg.local_inline(vtmp, val)
      stmts[#stmts + 1] = emit_ref_assign(inner_ref, vtmp, true)
      stmts[#stmts + 1] = cg.return_inline(vtmp)
    else
      local old_tmp = fresh_tmp()
      stmts[#stmts + 1] = cg.local_inline(old_tmp, cg.call("_ljs_to_number", { inner_val }))
      stmts[#stmts + 1] = emit_ref_assign(inner_ref, val, true)
      stmts[#stmts + 1] = cg.return_inline(old_tmp)
    end
    return cg.iife(stmts)
  end

  local arg = emit(node.argument, indent, ctx)
  local arg_target = arg
  if is_ident then
    arg_target = cg.ident(node.argument.name)
  end
  local val
  if node.operator == "++" then
    val = cg.binop("+", cg.call("_ljs_to_number", { arg }), "1")
  else
    val = cg.call("_ljs_sub", { arg, "1" })
  end
  if strict_ref then
    local arg_name = node.argument.name
    local stmts = {}
    stmts[#stmts + 1] =
      cg.expr_stmt(cg.call("_ljs_strict_write", { cg.string(arg_name), arg_target }), indent)
    if node.prefix then
      local vtmp = fresh_tmp()
      stmts[#stmts + 1] = cg.local_inline(vtmp, val)
      stmts[#stmts + 1] = cg.binop("=", arg_target, vtmp)
      stmts[#stmts + 1] = cg.return_inline(vtmp)
    else
      local old_tmp = fresh_tmp()
      stmts[#stmts + 1] = cg.local_inline(old_tmp, cg.call("_ljs_to_number", { arg }))
      stmts[#stmts + 1] = cg.binop("=", arg_target, val)
      stmts[#stmts + 1] = cg.return_inline(old_tmp)
    end
    return cg.iife(stmts)
  end
  if not can_assign then
    if node.prefix then
      return val
    end
    return cg.call("_ljs_to_number", { arg })
  end
  if node.prefix then
    return cg.iife({ cg.binop("=", arg_target, val), cg.return_inline(arg_target) })
  end
  return cg.iife({
    cg.local_inline("_t", cg.call("_ljs_to_number", { arg })),
    cg.binop("=", arg_target, val),
    cg.return_inline("_t"),
  })
end

gen.ConditionalExpression = function(node, indent, ctx)
  local test_code = emit_test(node.test, indent, ctx)
  local expr_ctx = {}
  for k, v in pairs(ctx) do
    expr_ctx[k] = v
  end
  expr_ctx.force_expr = true
  local cons_code = emit(node.consequent, indent, expr_ctx)
  local alt_code = emit(node.alternate, indent, expr_ctx)
  return cg.iife({ cg.inline_if_return(test_code, cons_code, alt_code) })
end

gen.SequenceExpression = function(node, indent, ctx)
  local stmts = {}
  for i = 1, #node.expressions - 1 do
    local expr = emit(node.expressions[i], indent, ctx)
    if expr_produces_valid_stmt(node.expressions[i]) then
      stmts[#stmts + 1] = expr
    else
      stmts[#stmts + 1] = cg.local_inline("_", expr)
    end
  end
  stmts[#stmts + 1] = cg.return_inline(emit(node.expressions[#node.expressions], indent, ctx))
  return cg.iife(stmts)
end

-- Call emission: four dispatch paths checked in order:
--   1) super() → direct parent constructor call with current instance
--   2) super.method() → _ljs_super_call with parent prototype
--   3) obj.method() → _ljs_call_member (passes obj as _ljs_this)
--   4) fn() → _ljs_call (passes nil as _ljs_this)
local function emit_spread_args(nodes, indent, ctx)
  local args = {}
  local spread_ctx = {}
  for k, v in pairs(ctx) do
    spread_ctx[k] = v
  end
  spread_ctx.force_expr = true
  for _, n in ipairs(nodes) do
    if n.type == ast.TYPE_SPREAD_ELEMENT then
      args[#args + 1] = emit(n.argument, indent, spread_ctx)
      args[#args + 1] = "true"
    else
      args[#args + 1] = emit(n, indent, spread_ctx)
      args[#args + 1] = "false"
    end
  end
  return args
end

local CONSOLE_METHODS = { log = true, error = true, warn = true, info = true }

local function console_helper_name(node, ctx)
  local callee = node.callee
  if callee.type ~= ast.TYPE_MEMBER_EXPRESSION then
    return nil
  end
  if callee.computed then
    return nil
  end
  if callee.object.type ~= ast.TYPE_IDENTIFIER or callee.object.name ~= "console" then
    return nil
  end
  if scope_resolve(ctx, node, "console") then
    return nil
  end
  local method = callee.property.name
  if not CONSOLE_METHODS[method] then
    return nil
  end
  return "_ljs_console_" .. method
end

gen.CallExpression = function(node, indent, ctx)
  local has_spread = analysis.has_spread_element(node.arguments)

  if has_spread then
    local spread_args = emit_spread_args(node.arguments, indent, ctx)
    local build_call = cg.call("_ljs_spread_build", spread_args)
    local unpack_call = cg.call("_ljs_unpack", { "_s" })

    if node.callee.type == ast.TYPE_SUPER_EXPRESSION then
      local super_parent = super_ctor_expr(ctx)
      local call_code = cg.call("_ljs_call_this", { super_parent, "_ljs_arrow_this", unpack_call })
      if ctx.in_derived_ctor then
        local result_tmp = fresh_tmp()
        return cg.iife({
          cg.local_inline("_s", build_call),
          cg.local_inline(result_tmp, call_code),
          cg.binop("=", "_ljs_this_init", "true"),
          cg.return_inline(result_tmp),
        })
      end
      return cg.iife({
        cg.local_inline("_s", build_call),
        cg.return_inline(call_code),
      })
    end

    if
      node.callee.type == ast.TYPE_MEMBER_EXPRESSION
      and node.callee.object.type == ast.TYPE_SUPER_EXPRESSION
    then
      local proto = super_base_expr(ctx)
      local key_expr = member_key(node.callee, indent, ctx)
      return cg.iife({
        cg.local_inline("_s", build_call),
        cg.return_inline(
          cg.call("_ljs_super_call", { proto, key_expr, "_ljs_arrow_this", unpack_call })
        ),
      })
    end

    if node.callee.type == ast.TYPE_MEMBER_EXPRESSION then
      local helper = console_helper_name(node, ctx)
      if helper then
        return cg.iife({
          cg.local_inline("_s", build_call),
          cg.return_inline(cg.call(helper, { unpack_call })),
        })
      end

      local obj_expr = emit(node.callee.object, indent, ctx)
      local key_expr = member_key(node.callee, indent, ctx)
      return cg.iife({
        cg.local_inline("_s", build_call),
        cg.return_inline(cg.call("_ljs_call_member", { obj_expr, key_expr, unpack_call })),
      })
    end

    return cg.iife({
      cg.local_inline("_s", build_call),
      cg.return_inline(cg.call("_ljs_call", { emit(node.callee, indent, ctx), unpack_call })),
    })
  end

  local args = {}
  local arg_ctx = {}
  for k, v in pairs(ctx) do
    arg_ctx[k] = v
  end
  arg_ctx.force_expr = true
  for _, a in ipairs(node.arguments) do
    args[#args + 1] = emit(a, indent, arg_ctx)
  end

  if
    node.callee.type == ast.TYPE_IDENTIFIER
    and node.callee.name == "eval"
    and not scope_resolve(ctx, node, "eval")
  then
    local scope_names = collect_eval_scope(ctx, node)
    local arrow_this_guard = "(_ljs_arrow_this ~= nil and _ljs_arrow_this or _ljs_undefined)"
    -- Direct eval inside a method/constructor inherits the caller's super
    -- binding (spec §19.2.1.1 step 10: inMethod = HasSuperBinding()). Thread
    -- the [[HomeObject]] expr through the scope snapshot so the inner
    -- transpile can resolve super.x against it.
    local super_entry = ctx.super_stack[#ctx.super_stack]
    local in_super = super_entry ~= nil
    local super_home_expr = in_super and super_entry.home or nil
    if scope_names then
      local all_fields = {}
      local mutable = {}
      for name, kind in pairs(scope_names) do
        local mangled = cg.mangle_ident(name)
        all_fields[#all_fields + 1] = { key = mangled, value = mangled }
        if kind ~= "const" then
          mutable[#mutable + 1] = mangled
        end
      end
      all_fields[#all_fields + 1] = { key = "_ljs_arrow_this", value = arrow_this_guard }
      if in_super then
        all_fields[#all_fields + 1] = { key = "_ljs_super_home", value = super_home_expr }
      end
      local scope_table = cg.object(all_fields)
      if #mutable > 0 then
        local eval_args = { "eval" }
        for _, a in ipairs(args) do
          eval_args[#eval_args + 1] = a
        end
        if #args == 0 then
          eval_args[#eval_args + 1] = "nil"
        end
        eval_args[#eval_args + 1] = "_ljs_scope_snap"
        if ctx.strict then
          eval_args[#eval_args + 1] = "true"
        end
        local stmts = {}
        stmts[#stmts + 1] = cg.local_inline("_ljs_scope_snap", scope_table)
        stmts[#stmts + 1] = cg.local_inline("_ljs_result", cg.call("_ljs_call", eval_args))
        for _, m in ipairs(mutable) do
          stmts[#stmts + 1] = cg.binop("=", m, cg.member_dot("_ljs_scope_snap", m))
        end
        stmts[#stmts + 1] = cg.return_inline("_ljs_result")
        return cg.iife(stmts)
      end
      local call_args = { "eval" }
      for _, a in ipairs(args) do
        call_args[#call_args + 1] = a
      end
      if #args == 0 then
        call_args[#call_args + 1] = "nil"
      end
      call_args[#call_args + 1] = scope_table
      if ctx.strict then
        call_args[#call_args + 1] = "true"
      end
      return cg.call("_ljs_call", call_args)
    elseif ctx.strict then
      local strict_fields = { { key = "_ljs_arrow_this", value = arrow_this_guard } }
      if in_super then
        strict_fields[#strict_fields + 1] = { key = "_ljs_super_home", value = super_home_expr }
      end
      local call_args = { "eval" }
      for _, a in ipairs(args) do
        call_args[#call_args + 1] = a
      end
      if #args == 0 then
        call_args[#call_args + 1] = "nil"
      end
      call_args[#call_args + 1] = cg.object(strict_fields)
      call_args[#call_args + 1] = "true"
      return cg.call("_ljs_call", call_args)
    elseif in_super then
      -- Sloppy eval with no captured scope but inside a method: still build a
      -- minimal snapshot so the super binding propagates to the inner code.
      local snap_fields = { { key = "_ljs_arrow_this", value = arrow_this_guard } }
      snap_fields[#snap_fields + 1] = { key = "_ljs_super_home", value = super_home_expr }
      local call_args = { "eval" }
      for _, a in ipairs(args) do
        call_args[#call_args + 1] = a
      end
      if #args == 0 then
        call_args[#call_args + 1] = "nil"
      end
      call_args[#call_args + 1] = cg.object(snap_fields)
      return cg.call("_ljs_call", call_args)
    end
  end

  if node.callee.type == ast.TYPE_SUPER_EXPRESSION then
    local super_parent = super_ctor_expr(ctx)
    local call_args = { super_parent, "_ljs_arrow_this" }
    for _, a in ipairs(args) do
      call_args[#call_args + 1] = a
    end
    if ctx.in_derived_ctor then
      local result_tmp = fresh_tmp()
      return cg.iife({
        cg.local_inline(result_tmp, cg.call("_ljs_call_this", call_args)),
        cg.binop("=", "_ljs_this_init", "true"),
        cg.return_inline(result_tmp),
      })
    end
    return cg.call("_ljs_call_this", call_args)
  end

  if
    node.callee.type == ast.TYPE_MEMBER_EXPRESSION
    and node.callee.object.type == ast.TYPE_SUPER_EXPRESSION
  then
    local proto = super_base_expr(ctx)
    local key_expr = member_key(node.callee, indent, ctx)
    local call_args = { proto, key_expr, "_ljs_arrow_this" }
    for _, a in ipairs(args) do
      call_args[#call_args + 1] = a
    end
    return cg.call("_ljs_super_call", call_args)
  end

  if node.callee.type == ast.TYPE_MEMBER_EXPRESSION then
    local helper = console_helper_name(node, ctx)
    if helper then
      local call_args = {}
      for _, a in ipairs(args) do
        call_args[#call_args + 1] = a
      end
      return cg.call(helper, call_args)
    end

    local obj_expr = emit(node.callee.object, indent, ctx)
    local key_expr = member_key(node.callee, indent, ctx)
    local call_args = { obj_expr, key_expr }
    for _, a in ipairs(args) do
      call_args[#call_args + 1] = a
    end
    return cg.call("_ljs_call_member", call_args)
  end

  local call_args = { emit(node.callee, indent, ctx) }
  for _, a in ipairs(args) do
    call_args[#call_args + 1] = a
  end
  return cg.call("_ljs_call", call_args)
end

gen.NewExpression = function(node, indent, ctx)
  if analysis.has_spread_element(node.arguments) then
    local spread_args = emit_spread_args(node.arguments, indent, ctx)
    return cg.iife({
      cg.local_inline("_s", cg.call("_ljs_spread_build", spread_args)),
      cg.return_inline(
        cg.call("_ljs_new", { emit(node.callee, indent, ctx), cg.call("_ljs_unpack", { "_s" }) })
      ),
    })
  end
  local args = { emit(node.callee, indent, ctx) }
  for _, a in ipairs(node.arguments) do
    args[#args + 1] = emit(a, indent, ctx)
  end
  return cg.call("_ljs_new", args)
end

gen.MemberExpression = function(node, indent, ctx)
  local obj
  local is_super = node.object.type == ast.TYPE_SUPER_EXPRESSION
  if is_super then
    -- GetSuperBase (spec §9.1.1.3.5): home.[[GetPrototypeOf]](), lazy.
    obj = super_base_expr(ctx)
  else
    obj = emit(node.object, indent, ctx)
  end
  local is_proto = analysis.is_proto_member(node)
  -- For super[key] in derived constructors, check _ljs_this_init before
  -- evaluating the key expression (spec §13.3.7.1 steps 1-2 before step 3).
  local this_guard = is_super and ctx.in_derived_ctor
  if node.computed then
    local key = member_key(node, indent, ctx)
    -- Optimization: skip IIFE for literal keys (can't throw, so eval order
    -- doesn't matter). String/number literals produce no side effects.
    if
      node.property.type == ast.TYPE_STRING_LITERAL
      or node.property.type == ast.TYPE_NUMBER_LITERAL
    then
      obj = cg.call("_ljs_to_object", { obj })
      if this_guard then
        return cg.iife({
          "if not _ljs_this_init then _ljs_ref_error(\"Must call super() before accessing 'this'\") end",
          cg.return_inline(
            is_proto and cg.call("_ljs_get_proto", { obj }) or cg.member_index(obj, key)
          ),
        })
      end
      if is_proto then
        return cg.call("_ljs_get_proto", { obj })
      end
      return cg.member_index(obj, key)
    end
    -- Non-trivial key expression: defer ToObject to preserve JS evaluation
    -- order (this check → base → key → ToObject).  An IIFE saves the raw
    -- base and key into temps, applies ToObject on the base temp, then
    -- returns the access.
    local base_tmp = fresh_tmp()
    local key_tmp = fresh_tmp()
    local stmts = {}
    if this_guard then
      stmts[#stmts + 1] =
        "if not _ljs_this_init then _ljs_ref_error(\"Must call super() before accessing 'this'\") end"
    end
    stmts[#stmts + 1] = cg.local_inline(base_tmp, obj)
    stmts[#stmts + 1] = cg.local_inline(key_tmp, key)
    stmts[#stmts + 1] = cg.binop("=", base_tmp, cg.call("_ljs_to_object", { base_tmp }))
    if is_proto then
      stmts[#stmts + 1] = cg.return_inline(cg.call("_ljs_get_proto", { base_tmp }))
    else
      stmts[#stmts + 1] = cg.return_inline(cg.member_index(base_tmp, key_tmp))
    end
    return cg.iife(stmts)
  end
  obj = cg.call("_ljs_to_object", { obj })
  if this_guard then
    return cg.iife({
      "if not _ljs_this_init then _ljs_ref_error(\"Must call super() before accessing 'this'\") end",
      cg.return_inline(
        is_proto and cg.call("_ljs_get_proto", { obj }) or cg.member_dot(obj, node.property.name)
      ),
    })
  end
  if is_proto then
    return cg.call("_ljs_get_proto", { obj })
  end
  return cg.member_dot(obj, node.property.name)
end

gen.ChainExpression = function(node, indent, ctx)
  local stmts = {}
  local base_expr = emit(node.expression, indent, ctx)
  stmts[#stmts + 1] = cg.local_inline("_t", base_expr)

  local function chain_key(elem)
    if not elem.computed then
      return cg.string(elem.property.name)
    end
    local prop = elem.property
    if prop.type == ast.TYPE_STRING_LITERAL then
      return emit(prop, indent, ctx)
    end
    if prop.type == ast.TYPE_NUMBER_LITERAL then
      return cg.binop("+", cg.paren(emit(prop, indent, ctx)), "1")
    end
    return cg.call("_ljs_index", { emit(prop, indent, ctx) })
  end

  local function chain_access(elem)
    if elem.computed then
      local key = chain_key(elem)
      local obj = cg.call("_ljs_to_object", { "_t" })
      return cg.member_index(obj, key)
    end
    local obj = cg.call("_ljs_to_object", { "_t" })
    return cg.member_dot(obj, elem.property.name)
  end

  local n = #node.chain
  local i = 1
  while i <= n do
    local elem = node.chain[i]
    local is_optional = elem.kind:sub(1, 9) == "optional-"
    local actual_kind = is_optional and elem.kind:sub(10) or elem.kind

    if is_optional then
      stmts[#stmts + 1] = cg.if_return(cg.call("_ljs_is_nilish", { "_t" }), "_ljs_undefined")
    end

    if actual_kind == "member" then
      local next_elem = node.chain[i + 1]
      local next_is_call = next_elem
        and (next_elem.kind == "call" or next_elem.kind == "optional-call")
      if next_is_call then
        local key = chain_key(elem)
        local obj = cg.call("_ljs_to_object", { "_t" })
        local call_args = { obj, key }
        for _, a in ipairs(next_elem.arguments) do
          call_args[#call_args + 1] = emit(a, indent, ctx)
        end
        stmts[#stmts + 1] = cg.return_inline(cg.call("_ljs_call_member", call_args))
        i = i + 2
      else
        local access = chain_access(elem)
        if i == n then
          stmts[#stmts + 1] = cg.return_inline(access)
        else
          stmts[#stmts + 1] = cg.local_inline("_t", access)
        end
        i = i + 1
      end
    elseif actual_kind == "call" then
      local call_args = { "_t" }
      for _, a in ipairs(elem.arguments) do
        call_args[#call_args + 1] = emit(a, indent, ctx)
      end
      stmts[#stmts + 1] = cg.return_inline(cg.call("_ljs_call", call_args))
      i = i + 1
    end
  end

  return cg.iife(stmts)
end

-- === Objects and arrays ===

gen.ObjectExpression = function(node, indent, ctx)
  local has_spread = false
  for _, prop in ipairs(node.properties) do
    if prop.type == ast.TYPE_SPREAD_ELEMENT then
      has_spread = true
      break
    end
  end
  -- A shorthand method's [[HomeObject]] is the object literal itself (spec
  -- §9.1.1.3.5 GetSuperBase = home.[[GetPrototypeOf]]()). The object must be
  -- bound to a local (_r) BEFORE the method closures are created so they
  -- capture it as an upvalue; this forces the IIFE path when any method uses
  -- super OR contains a direct eval (eval'd code may resolve super against
  -- the method's HomeObject, spec §19.2.1.1 step 10). super may also appear
  -- in a parameter default value, which is emitted inside the same closure, so
  -- params are checked alongside the body.
  local function method_needs_home(value)
    if not value.is_method then
      return false
    end
    return analysis.uses_super(value.body)
      or analysis.uses_super(value.params)
      or analysis.body_has_direct_eval(value.body)
      or analysis.body_has_direct_eval(value.params)
  end
  local force_r_path = false
  for _, prop in ipairs(node.properties) do
    if prop.type ~= ast.TYPE_SPREAD_ELEMENT and method_needs_home(prop.value) then
      force_r_path = true
      break
    end
  end
  local obj_ctx = {}
  for k, v in pairs(ctx) do
    obj_ctx[k] = v
  end
  obj_ctx.force_expr = true

  -- Emit a property value, pushing { home = "_r" } for shorthand methods that
  -- reference super (or contain direct eval, whose code may use super) so
  -- GetSuperBase resolves to _ljs_get_proto(_r).
  local function emit_prop_value(value)
    local push_super = method_needs_home(value)
    if push_super then
      ctx.super_stack[#ctx.super_stack + 1] = { home = "_r", parent_ctor = nil }
    end
    local code = emit(value, indent, obj_ctx)
    if push_super then
      ctx.super_stack[#ctx.super_stack] = nil
    end
    return code
  end

  if has_spread then
    local stmts = {}
    stmts[#stmts + 1] = cg.local_inline("_r", cg.call("_ljs_object", { cg.object({}) }))
    for _, prop in ipairs(node.properties) do
      if prop.type == ast.TYPE_SPREAD_ELEMENT then
        stmts[#stmts + 1] =
          cg.call("_ljs_object_spread", { "_r", emit(prop.argument, indent, obj_ctx) })
      else
        local key_expr
        if prop.computed then
          key_expr = emit(prop.key, indent, obj_ctx)
        elseif prop.key.type == ast.TYPE_IDENTIFIER then
          key_expr = cg.string(prop.key.name)
        else
          key_expr = cg.string(prop.key.value)
        end
        if is_anon_fn_def(prop.value) and not prop.computed then
          local prop_name
          if prop.key.type == ast.TYPE_IDENTIFIER then
            prop_name = prop.key.name
          elseif prop.key.type == ast.TYPE_STRING_LITERAL then
            prop_name = prop.key.value
          end
          if prop_name then
            obj_ctx.inferred_name = prop_name
          end
        end
        stmts[#stmts + 1] = cg.call("rawset", { "_r", key_expr, emit_prop_value(prop.value) })
        obj_ctx.inferred_name = nil
      end
    end
    stmts[#stmts + 1] = cg.return_inline("_r")
    return cg.iife(stmts)
  end
  local fields = {}
  for _, prop in ipairs(node.properties) do
    local key
    if prop.key.type == ast.TYPE_IDENTIFIER then
      -- Numeric identifier names (e.g. {1: value}) are stored at 1-based
      -- integer Lua keys so that member access with +1 offset finds them.
      local num = tonumber(prop.key.name)
      if num and math.floor(num) == num then
        key = cg.bracket_key(tostring(num + 1))
      elseif
        prop.key.name:find("%$")
        or LUA_RESERVED[prop.key.name]
        or not prop.key.name:find("^[%a_]")
      then
        key = cg.bracket_key(cg.string(prop.key.name))
      else
        key = prop.key.name
      end
    else
      -- Numeric literal keys use 1-based integer Lua keys (matching array
      -- convention) so that member access with +1 offset finds the value.
      if prop.key.type == ast.TYPE_NUMBER_LITERAL then
        key = cg.bracket_key(tostring(tonumber(prop.key.value) + 1))
      else
        key = cg.bracket_key(cg.string(prop.key.value))
      end
    end
    if is_anon_fn_def(prop.value) and not prop.computed then
      local prop_name
      if prop.key.type == ast.TYPE_IDENTIFIER then
        prop_name = prop.key.name
      elseif prop.key.type == ast.TYPE_STRING_LITERAL then
        prop_name = prop.key.value
      end
      if prop_name then
        obj_ctx.inferred_name = prop_name
      end
    end
    fields[#fields + 1] = { key = key, value = emit_prop_value(prop.value) }
    obj_ctx.inferred_name = nil
  end
  if force_r_path then
    -- Forward-declare _r, then assign so method closures capture it. The
    -- closures are created while evaluating _ljs_object_ordered, at which
    -- point _r (the local) already exists; they read it lazily at call time.
    local key_strs = {}
    for _, prop in ipairs(node.properties) do
      if prop.key.type == ast.TYPE_IDENTIFIER then
        key_strs[#key_strs + 1] = cg.string(prop.key.name)
      else
        key_strs[#key_strs + 1] = cg.string(prop.key.value)
      end
    end
    local stmts = {}
    stmts[#stmts + 1] = cg.local_inline("_r", cg.nil_val())
    stmts[#stmts + 1] =
      cg.binop("=", "_r", cg.call("_ljs_object_ordered", { cg.array(key_strs), cg.object(fields) }))
    stmts[#stmts + 1] = cg.return_inline("_r")
    return cg.iife(stmts)
  end
  if #fields > 0 then
    local key_strs = {}
    for _, prop in ipairs(node.properties) do
      if prop.key.type == ast.TYPE_IDENTIFIER then
        key_strs[#key_strs + 1] = cg.string(prop.key.name)
      else
        key_strs[#key_strs + 1] = cg.string(prop.key.value)
      end
    end
    return cg.call("_ljs_object_ordered", { cg.array(key_strs), cg.object(fields) })
  end
  return cg.call("_ljs_object", { cg.object(fields) })
end

gen.ArrayExpression = function(node, indent, ctx)
  local count = node.count or #node.elements
  local has_spread = false
  for i = 1, count do
    local e = node.elements[i]
    if e ~= nil and e.type == ast.TYPE_SPREAD_ELEMENT then
      has_spread = true
      break
    end
  end
  if not has_spread then
    local args = {}
    local elem_ctx = {}
    for k, v in pairs(ctx) do
      elem_ctx[k] = v
    end
    elem_ctx.force_expr = true
    for i = 1, count do
      local e = node.elements[i]
      if e ~= nil then
        args[#args + 1] = emit(e, indent, elem_ctx)
      else
        args[#args + 1] = "nil"
      end
    end
    return cg.call("_ljs_arr_lit", args)
  end
  local spread_args = {}
  for i = 1, count do
    local e = node.elements[i]
    if e == nil then
      spread_args[#spread_args + 1] = "nil"
      spread_args[#spread_args + 1] = "false"
    elseif e.type == ast.TYPE_SPREAD_ELEMENT then
      spread_args[#spread_args + 1] = emit(e.argument, indent, ctx)
      spread_args[#spread_args + 1] = "true"
    else
      spread_args[#spread_args + 1] = emit(e, indent, ctx)
      spread_args[#spread_args + 1] = "false"
    end
  end
  return cg.iife({
    cg.local_inline("_s", cg.call("_ljs_spread_build", spread_args)),
    cg.return_inline(cg.call("_ljs_arr_lit", { cg.call("_ljs_unpack", { "_s" }) })),
  })
end

-- === Statement-context emission ===
-- gen_stmt handlers produce cheaper code than the expression-context gen handlers.
-- Used when an expression appears as the sole child of an ExpressionStatement,
-- avoiding IIFE wrapping where a direct statement will do.

-- Statement-context ++/--: direct assignment, no IIFE needed.
gen_stmt.UpdateExpression = function(node, indent, ctx)
  if node.argument.type == ast.TYPE_IDENTIFIER then
    local can_assign, strict_ref = check_assign(ctx, node.argument, node.argument.name)
    if strict_ref then
      -- Generate a runtime check; if var is resolvable (e.g., through eval scope),
      -- the update proceeds. Otherwise throws ReferenceError.
      local arg_name = node.argument.name
      local arg = cg.mangle_ident(arg_name)
      local val
      if node.operator == "++" then
        val = cg.binop("+", cg.call("_ljs_to_number", { arg }), "1")
      else
        val = cg.call("_ljs_sub", { arg, "1" })
      end
      return cg.expr_stmt(cg.call("_ljs_strict_write", { cg.string(arg_name), arg }), indent)
        .. "\n"
        .. cg.expr_stmt(cg.binop("=", arg, val), indent)
    elseif not can_assign then
      return ""
    end
  end

  -- Computed member expression with non-literal key: use deferred ToObject
  -- to preserve JS evaluation order.
  local is_computed_member = node.argument.type == ast.TYPE_MEMBER_EXPRESSION
    and node.argument.computed
    and node.argument.property.type ~= ast.TYPE_STRING_LITERAL
    and node.argument.property.type ~= ast.TYPE_NUMBER_LITERAL

  if is_computed_member then
    local refs = { build_member_ref(node.argument, indent, ctx) }
    local inner_ref = refs[#refs]
    local inner_val = ref_lhs(inner_ref)
    local val
    if node.operator == "++" then
      val = cg.binop("+", cg.call("_ljs_to_number", { inner_val }), "1")
    else
      val = cg.call("_ljs_sub", { inner_val, "1" })
    end
    local stmts = {}
    emit_ref_inits(refs, stmts)
    stmts[#stmts + 1] = cg.expr_stmt(emit_ref_assign(inner_ref, val, ctx.strict), indent)
    return table.concat(stmts, "\n")
  end

  -- Strict mode: member expression (non-computed or computed-literal) update
  -- must use _ljs_put_strict to throw on non-writable
  if ctx.strict and node.argument.type == ast.TYPE_MEMBER_EXPRESSION then
    local refs = { build_member_ref(node.argument, indent, ctx) }
    local inner_ref = refs[#refs]
    local inner_val = ref_lhs(inner_ref)
    local val
    if node.operator == "++" then
      val = cg.binop("+", cg.call("_ljs_to_number", { inner_val }), "1")
    else
      val = cg.call("_ljs_sub", { inner_val, "1" })
    end
    local stmts = {}
    emit_ref_inits(refs, stmts)
    stmts[#stmts + 1] = cg.expr_stmt(emit_ref_assign(inner_ref, val, true), indent)
    return table.concat(stmts, "\n")
  end

  local arg = emit(node.argument, indent, ctx)
  local arg_target = arg
  if node.argument.type == ast.TYPE_IDENTIFIER then
    arg_target = cg.ident(node.argument.name)
  end
  if node.operator == "++" then
    return cg.expr_stmt(
      cg.binop("=", arg_target, cg.binop("+", cg.call("_ljs_to_number", { arg }), "1")),
      indent
    )
  end
  return cg.expr_stmt(cg.binop("=", arg_target, cg.call("_ljs_sub", { arg, "1" })), indent)
end

gen_stmt.ConditionalExpression = function(node, indent, ctx)
  return cg.expr_stmt(emit(node, indent, ctx), indent)
end

-- Statement-context delete: just rawset, no need for the `and true` wrapper.
gen_stmt.DeleteExpression = function(node, indent, ctx)
  -- delete super.prop / delete super[expr] — always throws ReferenceError (§13.5.1.2 step 4.b)
  local arg = node.argument
  if arg.type == ast.TYPE_MEMBER_EXPRESSION and arg.object.type == ast.TYPE_SUPER_EXPRESSION then
    if arg.computed then
      -- Evaluate key for side effects, then throw ReferenceError
      local key_expr = emit(arg.property, indent, ctx)
      return cg.discard_stmt(key_expr, indent)
        .. cg.expr_stmt(
          cg.call("_ljs_ref_error", { "\"Unsupported reference to 'super'\"" }),
          indent
        )
    end
    return cg.expr_stmt(
      cg.call("_ljs_ref_error", { "\"Unsupported reference to 'super'\"" }),
      indent
    )
  end
  local base_or_obj, key, needs_defer, raw_key = delete_key_and_obj(node.argument, indent, ctx)
  if base_or_obj then
    local fn = ctx.strict and "_ljs_delete_strict" or "_ljs_delete"
    if needs_defer then
      local base_tmp = fresh_tmp()
      local key_tmp = fresh_tmp()
      local stmts = {
        cg.local_inline(base_tmp, base_or_obj) .. "\n",
        cg.local_inline(key_tmp, raw_key) .. "\n",
        cg.expr_stmt(cg.binop("=", base_tmp, cg.call("_ljs_to_object", { base_tmp })), indent),
        cg.expr_stmt(cg.binop("=", key_tmp, cg.call("_ljs_index", { key_tmp })), indent),
        cg.expr_stmt(cg.call(fn, { base_tmp, key_tmp }), indent),
      }
      return table.concat(stmts)
    end
    return cg.expr_stmt(cg.call(fn, { base_or_obj, key }), indent)
  end
  return ""
end

gen_stmt.TypeofExpression = function(node, indent, ctx)
  if node.argument.type == ast.TYPE_IDENTIFIER then
    return ""
  end
  local expr = emit(node.argument, indent, ctx)
  if expr == "" then
    return ""
  end
  if expr_produces_valid_stmt(node.argument) then
    return cg.expr_stmt(expr, indent)
  end
  return cg.discard_stmt(expr, indent)
end

gen_stmt.VoidExpression = function(node, indent, ctx)
  local expr = emit(node.argument, indent, ctx)
  if expr_produces_valid_stmt(node.argument) then
    return cg.expr_stmt(expr, indent)
  end
  return cg.discard_stmt(expr, indent)
end

gen_stmt.BinaryExpression = function(node, indent, ctx)
  local op = node.operator
  if
    op == "="
    and (node.left.type == ast.TYPE_ARRAY_PATTERN or node.left.type == ast.TYPE_OBJECT_PATTERN)
  then
    local right
    if
      node.right.type == ast.TYPE_BINARY_EXPRESSION
      and (COMPOUND_OPS[node.right.operator] or node.right.operator == "%=")
    then
      right = emit_compound_expr(node.right, indent, ctx)
    else
      right = emit(node.right, indent, ctx)
    end
    local tmp = fresh_tmp()
    local out = {}
    out[#out + 1] = cg.local_decl(tmp, right, indent)
    emit_assign_binding(node.left, tmp, indent, ctx, out)
    return table.concat(out)
  end
  local expr = emit(node, indent, ctx)
  if expr_produces_valid_stmt(node) then
    return cg.expr_stmt(expr, indent)
  end
  return cg.discard_stmt(expr, indent)
end

gen_stmt.SequenceExpression = function(node, indent, ctx)
  local parts = {}
  for i = 1, #node.expressions do
    local expr = node.expressions[i]
    local stmt_fn = gen_stmt[expr.type]
    if stmt_fn then
      parts[#parts + 1] = stmt_fn(expr, indent, ctx)
    elseif expr_produces_valid_stmt(expr) then
      parts[#parts + 1] = cg.expr_stmt(emit(expr, indent, ctx), indent)
    else
      parts[#parts + 1] = cg.discard_stmt(emit(expr, indent, ctx), indent)
    end
  end
  return table.concat(parts)
end

-- === Top-level preamble and emit ===

local _preamble_cache = nil

--- Build the runtime preamble (helpers + stdlib). Result is cached after first call.
-- Helpers are loaded from src/ljs/runtime/helpers/<group>.lua in HELPER_GROUPS order.
-- Idempotent; safe to call for multi-file output (emit preamble once, then per-file emit).
-- @return (string) Complete Lua preamble source
function M.preamble()
  if _preamble_cache then
    return _preamble_cache
  end
  local helpers_str = ""
  for _, group in ipairs(HELPER_GROUPS) do
    helpers_str = helpers_str .. read_runtime("helpers/" .. group)
  end
  _preamble_cache = read_runtime("proto")
    .. "local _ljs_undefined = {}\n"
    .. "local _ljs_null = {}\n"
    .. "local _ljs_global = {}\n"
    .. "local _ljs_arrow_this = _ljs_global\n"
    .. "local TypeError, RangeError\n"
    .. "setmetatable(_ljs_object_prototype, { __index = function(t, k) return _ljs_undefined end })\n\n"
    .. read_runtime("number_tostring")
    .. helpers_str
    .. read_runtime("object")
    .. read_runtime("function")
    .. read_runtime("number")
    .. read_runtime("string")
    .. read_runtime("boolean")
    .. read_runtime("symbol")
    .. read_runtime("array")
    .. read_runtime("error")
    .. read_runtime("object_tostring")
    .. read_runtime("console")
    .. read_runtime("json_lib")
    .. read_runtime("json")
    .. read_runtime("helpers/regexp")
    .. read_runtime("math")
    .. read_runtime("date")
    .. read_runtime("globals")
  return _preamble_cache
end

--- Emit Lua source for an AST (user code only, no preamble).
-- @param ast (table) AST from parser.parse()
-- @param opts (table|nil) Options table; opts.mode = "script" (default) or "eval"
-- @return (string) Lua source code (user code only)
function M.emit(ast, opts)
  destructure_counter = 0
  label_counter = 0
  opts = opts or {}
  local scope_tree = opts._scope_tree or scope_mod.build(ast)
  -- Direct eval inside a method/constructor inherits the caller's super
  -- binding (spec §19.2.1.1 step 10). opts.eval_super_home is the name under
  -- which the [[HomeObject]] expr was stored in the scope snapshot; the
  -- generated code resolves it through the env metatable at runtime.
  local super_stack
  if opts.eval_super_home then
    super_stack = { { home = opts.eval_super_home, parent_ctor = nil } }
  else
    super_stack = {}
  end
  local ctx = {
    eval_mode = (opts.mode == "eval"),
    super_stack = super_stack,
    fwd = {},
    scope_tree = scope_tree,
    scope_map = scope_tree.scope_map,
    _label_targets = {},
    runtime_ref_check = opts.runtime_ref_check or false,
    strict = ast.strict or false,
  }
  return emit(ast, 0, ctx)
end

-- ============================================================================
-- Section 5: Semantic Analysis
-- ============================================================================

function M.run_semantic(ast, opts)
  opts = opts or {}
  local cfg = opts.semantic_config or {}
  local mode = cfg.mode or "off"

  if mode == "off" then
    mode = "error"
  end

  local scope = require("ljs.scope")
  local analysis = require("ljs.analysis")
  local root = scope.build(ast)

  opts._scope_tree = root

  if mode == "runtime" then
    opts.runtime_ref_check = true
    return true
  end

  if mode == "error" then
    local ok, err = pcall(analysis.check_tdz, root)
    if not ok then
      return false, { message = err, line = 0, col = 0 }
    end
  end

  if opts.semantic == true or (cfg.mode and cfg.mode ~= "off") then
    local globals = cfg.globals or analysis.DEFAULT_GLOBALS
    local undeclared = analysis.check_undeclared(root, { globals = globals })
    if #undeclared > 0 and mode == "error" then
      local first = undeclared[1]
      return false,
        {
          message = "ReferenceError: " .. first.name .. " is not defined",
          line = first.node.line or 0,
          col = first.node.col or 0,
        }
    end
    for _, u in ipairs(undeclared) do
      io.stderr:write("warning: " .. u.name .. " is not defined\n")
    end
  end

  return true
end

-- ============================================================================
-- Section 6: Public API
-- ============================================================================

--- Transpile a parsed JS AST into Lua source code.
-- @param ast (table) AST from parser.parse()
-- @param opts (table|nil) Options table; opts.mode = "script" (default) or "eval"
-- @return (string|nil) Lua source code, or nil on semantic error
-- @return (table|nil) Error {message, line, col}, or nil on success
function M.transpile(ast, opts)
  local semantic_ok, semantic_err = M.run_semantic(ast, opts)
  if not semantic_ok then
    return nil, semantic_err
  end
  return M.preamble() .. M.emit(ast, opts)
end

--- Parse JS source and transpile to Lua in one step.
-- @param source (string) JavaScript source code
-- @param opts (table|nil) Options table; opts.mode = "script" (default) or "eval"
-- @return (string|nil) Lua source code, or nil on error
-- @return (table|nil) ParseError {message, line, col}, or nil on success
function M.transpile_source(source, opts)
  local parser = require("ljs.parser")
  local ast, err = parser.parse(source)
  if not ast then
    return nil, err
  end
  return M.transpile(ast, opts)
end

-- ============================================================================
-- Section 6: Module return
-- ============================================================================

return M
