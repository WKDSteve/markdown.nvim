---@module 'markdown.commands.copy'
--- `:Markdown copy {html|plain|raw}`: the buffer, or the lines of a range, onto the clipboard.
--- `html` copies rich text -- HTML next to the Markdown as plain text, the way a browser copies out of a rendered
--- page. A paste into a ticket, a mail or a chat then keeps links, lists and tables instead of showing `[text](url)`.
--- `plain` copies the Markdown with each link written out as `text (url)`, for fields that take plain text only.
--- `raw` copies the lines as they are.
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

---@param text string
---@return string
local function strip_angle(text)
  local inner = text:match("^<(.+)>$")
  return inner or text
end

--- The lines with every inline Markdown link written out: `[text](target)` becomes `text (target)`, or the target
--- alone when the text is empty or the target itself; an image `![alt](src)` the same. An autolink `<https://…>`
--- loses its brackets. Fenced code blocks stay as they are (`core.link_scan` skips them).
---@param lines string[]
---@return string[]
function M.plain_lines(lines)
  local out = vim.deepcopy(lines)
  local by_line = {}
  for _, link in ipairs(require("markdown.core.link_scan").from_lines(lines)) do
    if link.kind == "mdlink" then
      by_line[link.lnum] = by_line[link.lnum] or {}
      table.insert(by_line[link.lnum], link)
    end
  end
  local in_fence = false
  for i, line in ipairs(out) do
    if line:match("^%s*[`~][`~][`~]") then in_fence = not in_fence end
    local links = by_line[i]
    if links then
      -- Right to left, so the byte columns of the links before stay valid.
      table.sort(links, function(a, b) return a.col > b.col end)
      for _, link in ipairs(links) do
        local text = vim.trim(link.text or "")
        local target = link.target
        local plain = (text == "" or strip_angle(text) == target) and target
          or ("%s (%s)"):format(text, target)
        line = line:sub(1, link.col) .. plain .. line:sub(link.col_end + 2)
      end
    end
    if not in_fence then line = line:gsub("<(https?://[^%s>]+)>", "%1") end
    out[i] = line
  end
  return out
end

---@param text string
---@param on_done fun(ok: boolean, err: string|nil)
local function copy_text(text, on_done)
  if require("markdown.util.clipboard").copy(text) then
    on_done(true, nil)
  else
    on_done(false, "no clipboard provider accepted the text (it is in the * register)")
  end
end

---@param lines string[]
---@param on_done fun(ok: boolean, err: string|nil)
local function copy_plain(lines, on_done)
  copy_text(table.concat(M.plain_lines(lines), "\n"), on_done)
end

---@param lines string[]
---@param on_done fun(ok: boolean, err: string|nil)
local function copy_raw(lines, on_done) copy_text(table.concat(lines, "\n"), on_done) end

local subcommands = {
  html = copy_html,
  plain = copy_plain,
  raw = copy_raw,
}

-- What the success message says each format put on the clipboard.
local copied_as = {
  html = "as rich text",
  plain = "with the links written out",
  raw = "as they are",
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
    notify.warn("copy: unknown format '" .. sub .. "' (supported: html, plain, raw)")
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
      notify.info(("copy: %d line(s) copied %s"):format(#lines, copied_as[sub]))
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
