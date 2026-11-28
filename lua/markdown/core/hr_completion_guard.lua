---@module 'markdown.core.hr_completion_guard'
---@brief Keeps the completion menu shut while the cursor line is a thematic break.
---@description
--- Typing `---` to draw a horizontal rule leaves a completion menu open: blink.cmp does not count
--- `-` as a keyword character, so the keyword is empty and the word sources (buffer words, a
--- dictionary) list everything they have. The very next `<CR>`, meant to end the line, accepts the
--- first item instead.
---
--- While the cursor line is nothing but a thematic break (`---`, `***`, `___`, spaced or not, up to
--- three spaces of indent) this guard
---
---   * sets `vim.b.completion = false`, which blink.cmp reads in its `enabled()` check, so no new
---     menu opens (the value the buffer had before is put back when the line stops being a break,
---     the cursor leaves it or Insert mode ends);
---   * closes a menu that is already open: blink.cmp (`hide`), nvim-cmp (`close`) and Vim's own
---     popup menu (`<C-e>`, only while `pumvisible()`, never blind -- `<C-e>` without a menu
---     inserts the character below);
---   * closes a menu that opens anyway (a request still in flight from the keystroke before) on
---     blink's `User BlinkCmpMenuOpen` and nvim-cmp's `menu_opened`.
---
--- The decision is taken on `InsertCharPre` already, from the line as it will be after the typed
--- character, so the flag is set before blink's own `TextChangedI` handler runs for that key.
---
---   M.is_break(line)  – true when `line` is a thematic break
---   M.attach(buf)     – install the guard for a buffer (idempotent)
---   M.detach(buf)     – remove it and give the buffer its flag back

local M = {}

local api = vim.api

--- Buffers the guard is attached to, with their augroup id.
---@type table<integer, integer>
local attached = {}

--- Buffers where the guard currently holds `vim.b.completion`, with the value it found there
--- (`vim.NIL` stands for "was not set").
---@type table<integer, any>
local held = {}

---Whether `line` is a Markdown thematic break: up to three spaces of indent, then at least three
---of the same marker (`-`, `*` or `_`), with nothing but blanks between and after them.
---@param line string
---@return boolean
function M.is_break(line)
  local indent, rest = line:match("^( *)(.*)$")
  if #indent > 3 then return false end
  local marker = rest:sub(1, 1)
  if marker ~= "-" and marker ~= "*" and marker ~= "_" then return false end
  local n = 0
  for c in rest:gmatch(".") do
    if c == marker then
      n = n + 1
    elseif c ~= " " and c ~= "\t" then
      return false
    end
  end
  return n >= 3
end

---@internal
---Close every completion menu we know of. Vim's popup menu only gets its `<C-e>` while it is
---really visible: without a menu, `<C-e>` inserts the character below the cursor.
---@return nil
function M.hide_menus()
  local blink = package.loaded["blink.cmp"]
  if type(blink) == "table" and type(blink.hide) == "function" then pcall(blink.hide) end
  local cmp = package.loaded["cmp"]
  if type(cmp) == "table" and type(cmp.visible) == "function" then
    local ok, visible = pcall(cmp.visible)
    if ok and visible then pcall(cmp.close) end
  end
  if vim.fn.pumvisible() == 1 then
    api.nvim_feedkeys(api.nvim_replace_termcodes("<C-e>", true, false, true), "ni", false)
  end
end

---@internal
---Take hold of the buffer's completion flag (once; the first value found is the one put back).
---@param buf integer
local function hold(buf)
  if held[buf] == nil then
    local prev = vim.b[buf].completion
    held[buf] = prev == nil and vim.NIL or prev
  end
  vim.b[buf].completion = false
end

---@internal
---Give the buffer its completion flag back, if the guard holds it.
---@param buf integer
local function release(buf)
  local prev = held[buf]
  if prev == nil then return end
  held[buf] = nil
  if not api.nvim_buf_is_valid(buf) then return end
  if prev == vim.NIL then
    vim.b[buf].completion = nil
  else
    vim.b[buf].completion = prev
  end
end

---Whether the guard currently keeps completion off in `buf`.
---@param buf? integer  defaults to the current buffer
---@return boolean
function M.active(buf) return held[buf or api.nvim_get_current_buf()] ~= nil end

---@internal
---Hold or release the flag for `line`, the cursor line of `buf`.
---@param buf integer
---@param line string
---@return boolean is_break
local function decide(buf, line)
  if M.is_break(line) then
    hold(buf)
    return true
  end
  release(buf)
  return false
end

---@internal
---The current line as it will read once `char` is inserted at the cursor.
---@param char string
---@return string
local function line_after(char)
  local line = api.nvim_get_current_line()
  local col = api.nvim_win_get_cursor(0)[2]
  return line:sub(1, col) .. char .. line:sub(col + 1)
end

---@internal
---React to the cursor line as it is now: hold/release, and close a menu on a break.
---@param buf integer
local function check_now(buf)
  if api.nvim_get_current_buf() ~= buf then return end
  if decide(buf, api.nvim_get_current_line()) then M.hide_menus() end
end

---@internal
---@param buf? integer
---@return integer
local function resolve(buf)
  if buf == nil or buf == 0 then return api.nvim_get_current_buf() end
  return buf
end

local hooked = false
local cmp_hooked = false

---@internal
---Close a menu that opened on a guarded line anyway (a request still in flight from the previous
---keystroke). Installed once, for every attached buffer.
local function hook_engines()
  if not hooked then
    hooked = true
    api.nvim_create_autocmd("User", {
      group = api.nvim_create_augroup("MarkdownNvimHrCompletionGuardEngines", { clear = true }),
      pattern = "BlinkCmpMenuOpen",
      desc = "[markdown.nvim] hr completion guard: close a blink menu that opened on a thematic break",
      callback = function()
        if M.active() then M.hide_menus() end
      end,
    })
  end
  local cmp = package.loaded["cmp"]
  if type(cmp) == "table" and type(cmp.event) == "table" and not cmp_hooked then
    cmp_hooked = true
    pcall(cmp.event.on, cmp.event, "menu_opened", function()
      if M.active() then vim.schedule(M.hide_menus) end
    end)
  end
end

---Install the guard for a buffer. Calling it again for the same buffer does nothing.
---@param buf? integer  defaults to the current buffer
---@return nil
function M.attach(buf)
  local b = resolve(buf)
  if attached[b] or not api.nvim_buf_is_valid(b) then return end
  hook_engines()
  local group = api.nvim_create_augroup("MarkdownNvimHrCompletionGuard_" .. b, { clear = true })
  attached[b] = group

  api.nvim_create_autocmd("InsertCharPre", {
    group = group,
    buffer = b,
    desc = "[markdown.nvim] hr completion guard: decide before the completion engine sees the key",
    callback = function() decide(b, line_after(vim.v.char)) end,
  })
  api.nvim_create_autocmd({ "TextChangedI", "TextChangedP", "CursorMovedI", "InsertEnter" }, {
    group = group,
    buffer = b,
    desc = "[markdown.nvim] hr completion guard: no completion menu on a thematic break",
    callback = function() check_now(b) end,
  })
  api.nvim_create_autocmd("InsertLeave", {
    group = group,
    buffer = b,
    desc = "[markdown.nvim] hr completion guard: give the completion flag back",
    callback = function() release(b) end,
  })
  api.nvim_create_autocmd({ "BufWipeout", "BufDelete" }, {
    group = group,
    buffer = b,
    once = true,
    desc = "[markdown.nvim] hr completion guard: teardown",
    callback = function() M.detach(b) end,
  })
end

---Remove the guard from a buffer and give it its completion flag back.
---@param buf? integer  defaults to the current buffer
---@return nil
function M.detach(buf)
  local b = resolve(buf)
  release(b)
  local group = attached[b]
  attached[b] = nil
  if group then pcall(api.nvim_del_augroup_by_id, group) end
end

---Whether the guard is installed for `buf`.
---@param buf? integer  defaults to the current buffer
---@return boolean
function M.is_attached(buf) return attached[buf or api.nvim_get_current_buf()] ~= nil end

return M
