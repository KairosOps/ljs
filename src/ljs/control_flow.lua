--- Codegen-only module for JS→Lua control-flow lowering via the sentinel pattern.
---
--- When JS `break`, `continue`, or `return` appears inside a `try` block, it
--- cannot be lowered to a plain Lua keyword because the try body runs inside
--- `pcall`.  Instead, each control-flow transfer is encoded as a sentinel
--- table thrown via `error()`:
---
---     { _ljs_cf = "break" | "continue" | "return",
---       _ljs_lbl = <label_or_nil>,
---       _ljs_v   = <return_value_or_nil> }
---
--- After `pcall` returns, the generated code inspects the error value and
--- re-emits the correct Lua control-flow (goto / break / return / re-throw).
---
--- This module is purely codegen — it calls `cg.*` to emit Lua source text.
--- Pure analysis functions (`detect_control_flow`, `body_ends_unconditionally`,
--- etc.) live in `analysis.lua`.
---
--- Exports: sentinel_handler.

local M = {}

local cg = require("ljs.codegen")

--- Generate the post-pcall sentinel-dispatch block.
---
--- Emits an `if type(err)=="table" and rawget(err,"_ljs_cf") then ... end`
--- that dispatches on the sentinel kind and, optionally, its label:
---
---   * **break**    → Lua `break` (outermost) or `goto ::label_brk::` (labeled / nested)
---   * **continue** → `goto ::_continue::` (outermost) or `goto ::label_cont::` (labeled)
---   * **return**   → `return rawget(err, "_ljs_v")`
---   * **rethrow**  → any unmatched sentinel is re-thrown so an outer pcall can catch it
---
--- @param indent   (number)  base indentation level for emitted code
--- @param err_var  (string?) name of the variable holding the pcall error (default "err")
--- @param cf       (table)   control-flow descriptor from `analysis.detect_control_flow`:
---                             break_, continue_, return_         — boolean flags
---                             break_unlabeled, continue_unlabeled — boolean
---                             break_labeled, continue_labeled     — set of label strings
--- @param rethrow  (boolean) when true, matched sentinels are re-thrown via `error()`
---                            instead of being resolved locally (used when an outer
---                            pcall/finally still needs to intercept them)
--- @param ctx      (table)   transpiler context; must contain `_label_targets` — a map
---                            from label string to `{ brk = "<goto_target>", cont = "<goto_target>" }`
--- @return         (string)  Lua source code for the sentinel-dispatch if-block
function M.sentinel_handler(indent, err_var, cf, rethrow, ctx)
  err_var = err_var or "err"
  local outer_test = cg.binop(
    "and",
    cg.binop("==", cg.call("type", { err_var }), cg.string("table")),
    cg.call("rawget", { err_var, cg.string("_ljs_cf") })
  )
  local inner_body = ""
  if cf.break_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("break")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      -- Unlabeled break: match only sentinels with no _ljs_lbl, emit Lua `break`
      if cf.break_unlabeled then
        local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop(
              "and",
              cg.binop("==", cf_val, cg.string("break")),
              cg.binop("==", lbl_val, cg.nil_val())
            ),
            cg.break_stmt(indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
      -- Labeled break: one branch per label, each emitting `goto ::<label>_brk::`
      if cf.break_labeled then
        local targets_map = ctx._label_targets or {}
        for label in pairs(cf.break_labeled) do
          local targets = targets_map[label]
          if targets then
            local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
            inner_body = inner_body
              .. cg.if_stmt(
                cg.binop(
                  "and",
                  cg.binop("==", cf_val, cg.string("break")),
                  cg.binop("==", lbl_val, cg.string(label))
                ),
                cg.goto_stmt(targets.brk, indent + 2),
                nil,
                nil,
                indent + 1
              )
          end
        end
      end
      -- Fallback: cf.break_ is true but neither labeled/unlabeled flag set
      -- (e.g. break inside switch, where the cf descriptor only has break_).
      -- Emit a plain break without label matching.
      if not cf.break_unlabeled and not cf.break_labeled then
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop("==", cf_val, cg.string("break")),
            cg.break_stmt(indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
    end
  end
  if cf.continue_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("continue")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      -- Unlabeled continue: match only sentinels with no _ljs_lbl, emit `goto ::_continue::`
      if cf.continue_unlabeled then
        local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop(
              "and",
              cg.binop("==", cf_val, cg.string("continue")),
              cg.binop("==", lbl_val, cg.nil_val())
            ),
            cg.goto_stmt("_continue", indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
      -- Labeled continue: one branch per label, each emitting `goto ::<label>_cont::`
      if cf.continue_labeled then
        local targets_map = ctx._label_targets or {}
        for label in pairs(cf.continue_labeled) do
          local targets = targets_map[label]
          if targets then
            local lbl_val = cg.call("rawget", { err_var, cg.string("_ljs_lbl") })
            inner_body = inner_body
              .. cg.if_stmt(
                cg.binop(
                  "and",
                  cg.binop("==", cf_val, cg.string("continue")),
                  cg.binop("==", lbl_val, cg.string(label))
                ),
                cg.goto_stmt(targets.cont, indent + 2),
                nil,
                nil,
                indent + 1
              )
          end
        end
      end
      -- Fallback: cf.continue_ is true but no labeled/unlabeled detail.
      -- Emit a plain goto _continue without label matching.
      if not cf.continue_unlabeled and not cf.continue_labeled then
        inner_body = inner_body
          .. cg.if_stmt(
            cg.binop("==", cf_val, cg.string("continue")),
            cg.goto_stmt("_continue", indent + 2),
            nil,
            nil,
            indent + 1
          )
      end
    end
  end
  -- Return: extract the stored return value from _ljs_v and emit Lua `return`
  if cf.return_ then
    local cf_val = cg.call("rawget", { err_var, cg.string("_ljs_cf") })
    if rethrow then
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("return")),
          cg.expr_stmt(cg.call("error", { err_var }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    else
      inner_body = inner_body
        .. cg.if_stmt(
          cg.binop("==", cf_val, cg.string("return")),
          cg.return_stmt(cg.call("rawget", { err_var, cg.string("_ljs_v") }), indent + 2),
          nil,
          nil,
          indent + 1
        )
    end
  end
  -- Catch-all rethrow: if we're inside a nested pcall (rethrow=true), any
  -- sentinel that didn't match above must be propagated outward with level 0
  -- to skip intermediate pcall handlers.
  if rethrow then
    inner_body = inner_body .. cg.expr_stmt(cg.call("error", { err_var, "0" }), indent + 1)
  end
  return cg.if_stmt(outer_test, inner_body, nil, nil, indent)
end

return M
