-- Feature markdown.heading-format (TESTS/sheets/features.lua): :Markdown headings format, :Markdown headline_spacing,
-- :MarkdownNvimUnderlineHeadings and :Markdown gaps with its question. What runs twice changes nothing the second time.
-- the text of the buffer as one string; a file of the project; an editor that opens one
local SETUP = [[vim.opt.shortmess:append("I")
vim.o.swapfile, vim.o.hidden, vim.o.cmdheight = false, true, 4
vim.g.mapleader = " "
-- the clipboard of the sheet is a table, never the machine's
_G.clip = {}
local function put(lines) _G.clip = lines end
local function get() return { _G.clip, "v" } end
vim.g.clipboard = { name = "sheet", copy = { ["+"] = put, ["*"] = put }, paste = { ["+"] = get, ["*"] = get } }
_G.notes = {}
vim.notify = function(text) _G.notes[#_G.notes + 1] = tostring(text) end
_G.said = function(part) return table.concat(_G.notes, "\n"):find(part, 1, true) ~= nil end
_G.dir = vim.fs.normalize(vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h"))) .. "/sheet"
vim.fn.mkdir(_G.dir, "p")
vim.cmd.cd(vim.fn.fnameescape(_G.dir))
require("markdown").setup({})
---Write `lines` to `name` below the project and open it.
_G.doc = function(name, lines)
  vim.fn.writefile(lines, _G.dir .. "/" .. name)
  vim.cmd.edit(name)
end
_G.is = function(want)
  return vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), want)
end
_G.file = function(name)
  local ok, lines = pcall(vim.fn.readfile, _G.dir .. "/" .. name)
  return ok and lines or nil
end
_G.asking = function()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local text = table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n")
    if vim.api.nvim_win_get_config(win).relative ~= "" and text:find("Fix heading-level gaps now?", 1, true) then
      return true
    end
  end
  return false
end]]

return {
  id = "markdown.edit-heading-text",
  feature = "markdown.heading-format",
  title = "markdown.nvim: commands that rewrite headings and what stands around them",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    { lua = SETUP, note = "the real setup, a folder of its own" },
    {
      lua = [[_G.doc("text.md", { "# *Top*:", "body *stays*", "##  some   **thing**." })]],
      note = "headings with markers and spaces",
    },
    { keys = [[:Markdown headings format<CR>]], note = "format them" },
    {
      wait = [[_G.is({ "# Top:", "body *stays*", "## Some thing." })]],
      timeout = 5000,
      note = "headings are clean, the body is not touched",
    },
    {
      lua = [[_G.doc("spacing.md", { "# T", "a", "## B", "b", "## C", "c" })]],
      note = "sections that stick together",
    },
    { keys = [[:Markdown headline_spacing<CR>]], note = "spread them" },
    {
      wait = [[_G.is({ "# T", "a", "## B", "b", "", "---", "", "## C", "c", "", "---", "" })]],
      timeout = 5000,
      note = "a rule between the sections",
    },
    { keys = [[:Markdown headline_spacing<CR>]], note = "once more" },
    {
      wait = [[_G.is({ "# T", "a", "## B", "b", "", "---", "", "## C", "c", "", "---", "" })]],
      timeout = 5000,
      note = "changes nothing",
    },
    { lua = [[_G.doc("under.md", { "# T", "a", "## Bee" })]], note = "two headings" },
    { keys = [[:MarkdownNvimUnderlineHeadings<CR>]], note = "underline them" },
    {
      wait = [[_G.is({ "# T", "=", "a", "## Bee", "===" })]],
      timeout = 5000,
      note = "as long as the text",
    },
    { keys = [[:MarkdownNvimUnderlineHeadings<CR>]], note = "once more" },
    {
      wait = [[_G.is({ "# T", "=", "a", "## Bee", "===" })]],
      timeout = 5000,
      note = "changes nothing",
    },
    { lua = [[_G.doc("gaps.md", { "# T", "### Skip", "## Fine" })]], note = "a level is skipped" },
    { input = ":Markdown gaps<CR>", note = "look for gaps" },
    { wait = [[_G.asking()]], timeout = 5000, note = "it asks whether to fix them" },
    { input = "<CR>", note = "No is the answer already chosen" },
    { wait = [[not _G.asking()]], timeout = 5000, note = "the question is gone" },
    { expect = [[_G.is({ "# T", "### Skip", "## Fine" })]], note = "nothing changed" },
    { input = ":Markdown gaps<CR>", note = "again" },
    { wait = [[_G.asking()]], timeout = 5000, note = "it asks" },
    { input = "y", note = "yes" },
    {
      wait = [[_G.is({ "# T", "## Skip", "## Fine" })]],
      timeout = 5000,
      note = "the heading is one level below its parent",
    },
  },
}
