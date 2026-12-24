---@module 'markdown.commands.copy'
--- `:Markdown copy {html|plain|raw}`: the buffer, or the lines of a range, onto the clipboard.
--- `html` copies rich text -- HTML next to the Markdown as plain text, the way a browser copies out of a rendered
--- page. A paste into a ticket, a mail or a chat then keeps links, lists and tables instead of showing `[text](url)`.
--- `plain` copies plain text: each link written out as `text (url)`, the marks of headings, emphasis and code gone,
--- for fields and files that take plain text only.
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

--- The target of a link as written in its parentheses: without the brackets of `<target>` and without a title
--- (`(url "Title")`, `(url 'Title')`, `(url (Title))`).
---@param inner string what stands between the parentheses
---@return string
local function link_target(inner)
  local t = vim.trim(inner)
  local angled = t:match("^(%b<>)")
  if angled then return angled:sub(2, -2) end
  return t:match("^(%S+)%s+[\"'(]") or t
end

-- Text that the emphasis rules must not touch (a code span, an escaped character, a link target) waits in a
-- placeholder of control characters, which no Markdown rule matches, and is put back at the end of the line.
local HOLD_OPEN, HOLD_CLOSE = "\1", "\2"

---@param held string[]
---@param text string
---@return string
local function hold(held, text)
  held[#held + 1] = text
  return HOLD_OPEN .. #held .. HOLD_CLOSE
end

---@param text string
---@param held string[]
---@return string
local function release(text, held)
  -- A link's text can hold a code span or an escape, so a released piece can hold placeholders itself.
  for _ = 1, 4 do
    local n
    text, n = text:gsub(
      HOLD_OPEN .. "(%d+)" .. HOLD_CLOSE,
      function(i) return held[tonumber(i)] end
    )
    if n == 0 then break end
  end
  return text
end

---@param c string one character or ""
---@return boolean
local function is_word(c) return c ~= "" and c:match("[%w]") ~= nil end

--- `**a**`, `__a__`, `*a*`, `_a_`, `~~a~~` without their marks. A mark next to a space on its inside is no emphasis
--- (`a * b * c`, the marker of a list item `* a`), and an underscore inside a word is none either (`snake_case_name`).
--- The pattern itself asks for the non-space on both insides, so a mark it passes over is still free to open the next.
---@param text string
---@return string
local function strip_emphasis(text)
  for _, mark in ipairs({ "~~", "%*%*%*", "___", "%*%*", "__", "%*", "_" }) do
    local char = mark:sub(-1)
    local c = char == "*" and "%*" or char
    local edge, body = "[^%s" .. c .. "]", "[^" .. c .. "]"
    local underscore = char == "_"
    for _, inside in ipairs({ edge .. body .. "-" .. edge, edge }) do
      text = text:gsub("()" .. mark .. "(" .. inside .. ")" .. mark .. "()", function(s, inner, e)
        if underscore and (is_word(text:sub(s - 1, s - 1)) or is_word(text:sub(e, e))) then
          return nil
        end
        return inner
      end)
    end
  end
  return text
end

--- One line outside a fence as plain text: links written out, the marks of a heading, of emphasis, of a code span and
--- of an escape gone. The text of a link holds no bracket (`[a] and [b](u)` is the link `b`), the target may hold
--- balanced parentheses (`wiki/Foo_(bar)`), and what stands in a code span stays as it is.
---@param line string
---@return string
local function plain_line(line)
  local held = {}
  -- Code spans first: what they hold is literal, a link in one stays a link.
  line = line:gsub("(`+)(.-)%1", function(_, code) return hold(held, vim.trim(code)) end)
  line = line:gsub("\\(%p)", function(c) return hold(held, c) end)
  line = line:gsub("(!?)%[([^%[%]]*)%](%b())", function(_, text, paren)
    local target = link_target(paren:sub(2, -2))
    if target == "" then return nil end
    text = vim.trim(text)
    if text == "" or strip_angle(release(text, held)) == target then return hold(held, target) end
    return text .. " (" .. hold(held, target) .. ")"
  end)
  line = line:gsub("<(https?://[^%s>]+)>", function(url) return hold(held, url) end)

  local indent, rest = line:match("^(%s*)(.*)$")
  local hashes, title = rest:match("^(#+)%s+(.-)$")
  if not hashes then
    hashes, title = rest:match("^(#+)$"), ""
  end
  if hashes and #hashes <= 6 and #indent <= 3 then
    -- A closing run of `#` belongs to the heading, not to its title.
    title = title:gsub("%s+#+%s*$", ""):gsub("%s+$", "")
    line = indent .. strip_emphasis(title)
  else
    line = strip_emphasis(line)
  end
  return release(line, held)
end

--- The lines as plain text for a field or a file where Markdown means nothing. Every inline link is written out:
--- `[text](target)` becomes `text (target)`, or the target alone when the text is empty or the target itself; an
--- image `![alt](src)` the same, and an autolink `<https://…>` loses its brackets. A heading loses its `#`, emphasis
--- (`**`, `__`, `*`, `_`, `~~`) and a code span its marks, an escape `\*` its backslash. Lists, task boxes, quotes and
--- tables stay, they read as text. A fenced code block (``` or ~~~) loses its fence lines; what it holds stays as it is.
---@param lines string[]
---@return string[]
function M.plain_lines(lines)
  local out = {}
  local rules = require("markdown.util.fence")
  local fence, len = nil, 0 ---@type string|nil, integer|nil
  for _, line in ipairs(lines) do
    local was_open = fence ~= nil
    if fence then
      if rules.close(line, fence, len) then
        fence = nil
      else
        out[#out + 1] = line
      end
    else
      -- "```code``` and text" is a line with a code span, not the start of a block
      fence, len = rules.open(line)
    end
    if not was_open and not fence then out[#out + 1] = plain_line(line) end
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
  plain = "as plain text",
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
