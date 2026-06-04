--- Control flow codegen for the transpiler.
-- Generates post-pcall sentinel check code for try/catch/finally lowering.
--
-- Exports: sentinel_handler.
local M = {}

local cg = require("ljs.codegen")

--- Generate post-pcall sentinel check code.
-- Checks if pcall error is a control-flow sentinel and re-emits it.
-- @param indent (number) indentation level
-- @return (string) Lua code for sentinel handling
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
  if rethrow then
    inner_body = inner_body .. cg.expr_stmt(cg.call("error", { err_var, "0" }), indent + 1)
  end
  return cg.if_stmt(outer_test, inner_body, nil, nil, indent)
end

return M
