---@module 'markdown.commands.copy'
--- `:Markdown copy html`: the buffer, or the lines of a range, onto the clipboard as rich text -- HTML next to the
--- Markdown as plain text, the way a browser copies out of a rendered page. A paste into a ticket, a mail or a chat
--- then keeps links, lists and tables instead of showing `[text](url)`.
---
--- The conversion is `lib.lua.markdown_html` and the clipboard write `lib.nvim.cross.copy_html_to_clipboard`
--- (lib.nvim); this is the command around them. Both are required with `pcall`, so an older lib.nvim without them
--- says so instead of failing.

local notify = require("markdown.util.notify").create("[markdown.commands.copy]")

local M = {}

---@param lines string[]
---@param on_done fun(ok: boolean, err: string|nil)
local function copy_html(lines, on_done)
  local ok_md, md = pcall(require, "lib.lua.markdown_html")
  local ok_clip, clip = pcall(require, "lib.nvim.cross.copy_html_to_clipboard")
  if not (ok_md and ok_clip) then
    on_done(
      false,
      "needs a newer lib.nvim (lib.lua.markdown_html, lib.nvim.cross.copy_html_to_clipboard)"
    )
    return
  end
  clip(md.to_html(lines), table.concat(lines, "\n"), on_done)
end

local subcommands = {
  html = copy_html,
}

--- Runs `:Markdown copy <format>` (default format: `html`) on the current buffer, or on the lines of `ctx`'s range.
---@param argv string[]
---@param ctx? { range?: integer, line1?: integer, line2?: integer }
---@return nil
function M.run(argv, ctx)
  argv = argv or {}
  local sub = argv[1] or "html"
  local fn = subcommands[sub]
  if not fn then
    notify.warn("copy: unknown format '" .. sub .. "' (supported: html)")
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local first, last = 0, -1
  if ctx and ctx.range and ctx.range > 0 then
    -- A range means Neovim filled both bounds; the ctx types them optional because a call without `-range` carries
    -- neither.
    first, last = assert(ctx.line1) - 1, assert(ctx.line2)
  end
  local lines = vim.api.nvim_buf_get_lines(bufnr, first, last, false)
  if vim.trim(table.concat(lines, "\n")) == "" then
    notify.warn("copy: nothing to copy, the lines are empty")
    return
  end

  fn(lines, function(ok, err)
    if ok then
      notify.info(("copy: %d line(s) copied as rich text"):format(#lines))
    else
      notify.warn("copy: " .. (err or "failed"))
    end
  end)
end

---@param arglead string
---@return string[]
function M.complete(arglead)
  local out = {}
  for name in pairs(subcommands) do
    if vim.startswith(name, arglead) then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

return M
