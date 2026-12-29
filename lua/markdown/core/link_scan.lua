---@module 'markdown.core.link_scan'
--- Extract link-like targets (markdown inline links and bare URLs) from lines,
--- a buffer, or a list of lines. Shared by the cursor handler (`ml`) and the
--- `:Markdown links show` command.
local M = {}

local api = vim.api

-- `Mkdn.Link` is declared in `markdown.@types`.

-- Conservative bare-URL character class (mirrors handler/url.lua).
local URL_PATTERN = "https?://[%w%-%_%.%/%?%%=&~#@:+,;]+"

local ok_lib_trim, lib_strings_core = pcall(require, "lib.lua.strings.core")

---@internal
---@param s string
---@return string
local function trim(s)
  if ok_lib_trim then return lib_strings_core.trim(s) end
  return (s:gsub("^%s*(.-)%s*$", "%1"))
end

--- The destination of an inline link from what its parentheses hold: an angle-bracketed
--- destination loses its brackets, a title (`"…"`, `'…'`, `(…)`) after it is not part of it.
---@internal
---@param inner string
---@return string
local function link_target(inner)
  local t = trim(inner)
  local angled = t:match("^(%b<>)")
  if angled then return angled:sub(2, -2) end
  return t:match("^(%S+)%s+[\"'(]") or t
end

--- Byte ranges of the code spans on a line: what a code span holds is literal, a link in one
--- is not a link.
---@param line string
---@return integer[][]
local function code_spans(line)
  local spans = {}
  local from = 1
  while true do
    local s, e = line:find("(`+).-%1", from)
    if not s then break end
    spans[#spans + 1] = { s, e }
    from = e + 1
  end
  return spans
end

M.code_spans = code_spans

---@internal
---@param ranges integer[][]
---@param pos integer
---@return boolean
local function inside(ranges, pos)
  for _, r in ipairs(ranges) do
    if pos >= r[1] and pos <= r[2] then return true end
  end
  return false
end

---@internal
---@param s string
---@return string
local function strip_trailing_punct(s) return (s:gsub("[%.,;:%)%]%}>]+$", "")) end

--- Extract all links from a single line of text.
---@param line string
---@param lnum integer
---@return Mkdn.Link[]
function M.from_line(line, lnum)
  local out = {}
  if not line or line == "" then return out end

  -- Markdown inline links: [text](target). Record covered byte ranges so the
  -- bare-URL pass does not re-report a URL that is already a link target.
  -- The text of a link holds no bracket (`[a] and [b](u)` is one link, `[b](u)`), and its
  -- parentheses are balanced (`(…/Foo_(bar))` keeps the inner pair).
  local code = code_spans(line)
  local covered = {}
  local from = 1
  while true do
    local s, e, text, paren = line:find("%[([^%[%]]*)%](%b())", from)
    if not s then break end
    -- An image link's span starts at its `!`, not at the `[`: the bang is
    -- part of the link a reader sees, and a cursor sitting on it means that
    -- image -- not "no link here".
    if s > 1 and line:sub(s - 1, s - 1) == "!" then s = s - 1 end
    local t = link_target(paren:sub(2, -2))
    if t ~= "" and not inside(code, s) then
      out[#out + 1] = {
        display = string.format("[%s](%s)", text, t),
        target = t,
        text = text,
        kind = "mdlink",
        lnum = lnum,
        col = s - 1,
        col_end = e - 1,
      }
    end
    covered[#covered + 1] = { s, e }
    from = e + 1
  end

  -- Raw HTML targets (`<img src>`, `<a href>`, ...). Reported before the
  -- bare-URL pass and added to `covered` for the same reason inline links
  -- are: `<img src="https://…">` is one link, not a link plus a loose URL.
  for _, link in ipairs(require("markdown.core.html_links").from_line(line, lnum)) do
    if not inside(code, link.col + 1) then
      out[#out + 1] = link
      covered[#covered + 1] = { link.col + 1, link.col_end + 1 }
    end
  end

  -- Bare URLs outside any covered markdown-link span.
  local us = 1
  while true do
    local s, e = line:find(URL_PATTERN, us)
    if not s then break end
    if not inside(covered, s) and not inside(code, s) then
      local url = strip_trailing_punct(line:sub(s, e))
      out[#out + 1] = {
        display = url,
        target = url,
        kind = "url",
        lnum = lnum,
        col = s - 1,
        col_end = e - 1,
      }
    end
    us = e + 1
  end

  return out
end

---The link of `line` that byte column `col` is on.
---@param line string
---@param col integer 0-based, as `nvim_win_get_cursor` gives it.
---@return Mkdn.Link|nil
function M.at(line, col)
  for _, link in ipairs(M.from_line(line, 0)) do
    if col >= link.col and col <= link.col_end then return link end
  end
  return nil
end

--- Extract links from a list of lines, skipping fenced code blocks.
---@param lines string[]
---@return Mkdn.Link[]
function M.from_lines(lines)
  local out = {}
  local fenced = require("markdown.util.fence").tracker()
  for i, line in ipairs(lines) do
    if not fenced(line) then
      local found = M.from_line(line, i)
      for _, lk in ipairs(found) do
        out[#out + 1] = lk
      end
    end
  end
  return out
end

--- Every target in `lines` that names something, for the question "who links to this file": the links of
--- `from_lines` without bare URLs, and what a line-wise `[text](target)` does not see -- a link whose text holds
--- brackets (a badge, `[![b](b.png)](t.md)`) or began on the line before, and a definition `[ref]: target`.
---@param lines string[]
---@return Mkdn.Link[]
function M.references(lines)
  local out = {}
  local fenced = require("markdown.util.fence").tracker()
  for i, line in ipairs(lines) do
    if not fenced(line) then
      local ends = {}
      for _, lk in ipairs(M.from_line(line, i)) do
        if lk.kind ~= "url" then
          out[#out + 1] = lk
          ends[lk.col_end + 1] = true
        end
      end

      ---@param s integer
      ---@param e integer
      ---@param inner string
      local function add(s, e, inner)
        local target = link_target(inner)
        if target == "" then return end
        out[#out + 1] = {
          display = line:sub(s, e),
          target = target,
          kind = "mdlink",
          lnum = i,
          col = s - 1,
          col_end = e - 1,
        }
      end

      local code = code_spans(line)
      local from = 1
      while true do
        local s, e, paren = line:find("%](%b())", from)
        if not s then break end
        if not ends[e] and not inside(code, s) then add(s, e, paren:sub(2, -2)) end
        from = s + 1
      end

      local s, e, label, inner = line:find("^[%s>]*%[([^%]]+)%]:%s*(%S.*)$")
      if s and label:sub(1, 1) ~= "^" then add(s, e, inner) end
    end
  end
  return out
end

--- Extract all links in a buffer (skips fenced code blocks).
---@param bufnr? integer
---@return Mkdn.Link[]
function M.from_buffer(bufnr)
  bufnr = bufnr or api.nvim_get_current_buf()
  local lines = api.nvim_buf_get_lines(bufnr, 0, -1, false)
  return M.from_lines(lines)
end

return M
