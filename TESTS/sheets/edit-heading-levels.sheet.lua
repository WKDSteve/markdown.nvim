-- Feature markdown.heading-shift (TESTS/sheets/features.lua): <C-Right> and <C-Left> on a heading and on a selection,
-- <S-Right> and <S-Left> for all, <leader><C-Right> with the text formatted, and one undo for one key.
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
end]]

return {
  id = "markdown.edit-heading-levels",
  feature = "markdown.heading-shift",
  title = "markdown.nvim: the keys that raise and lower headings",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    { lua = SETUP, note = "the real setup, a folder of its own" },
    {
      lua = [[_G.doc("levels.md", { "# Top", "text", "## One", "## Two", "### Deep" })]],
      note = "three levels of headings",
    },
    { keys = [[3G]], note = "the heading One" },
    { keys = [[<C-Right>]], note = "one level deeper" },
    {
      wait = [[_G.is({ "# Top", "text", "### One", "## Two", "### Deep" })]],
      timeout = 5000,
      note = "only this heading",
    },
    { keys = [[<C-Left>]], note = "and back" },
    {
      wait = [[_G.is({ "# Top", "text", "## One", "## Two", "### Deep" })]],
      timeout = 5000,
      note = "as before",
    },
    { keys = [[Vj<C-Right>]], note = "two headings selected, deeper" },
    {
      wait = [[_G.is({ "# Top", "text", "### One", "### Two", "### Deep" })]],
      timeout = 5000,
      note = "both, nothing else",
    },
    { keys = [[u]], note = "undo" },
    {
      wait = [[_G.is({ "# Top", "text", "## One", "## Two", "### Deep" })]],
      timeout = 5000,
      note = "one undo takes both back",
    },
    { keys = [[<S-Right>]], note = "every heading deeper" },
    {
      wait = [[_G.is({ "## Top", "text", "### One", "### Two", "#### Deep" })]],
      timeout = 5000,
      note = "all four, the text line stays",
    },
    { keys = [[<S-Left>]], note = "and back" },
    {
      wait = [[_G.is({ "# Top", "text", "## One", "## Two", "### Deep" })]],
      timeout = 5000,
      note = "as before",
    },
    { keys = [[1G<C-Left>]], note = "shallower at the top level" },
    {
      wait = [[_G.is({ "Top", "text", "## One", "## Two", "### Deep" })]],
      timeout = 5000,
      note = "a level 1 heading becomes text (protect_h1 = false)",
    },
    { keys = [[u]], note = "undo" },
    {
      wait = [[_G.is({ "# Top", "text", "## One", "## Two", "### Deep" })]],
      timeout = 5000,
      note = "as before",
    },
    {
      lua = [[_G.doc("format.md", { "# Top", "## **bold  text**.", "## next" })]],
      note = "a heading with markers in its text",
    },
    { keys = [[2G<leader><C-Right>]], note = "deeper, and its text formatted" },
    {
      wait = [[_G.is({ "# Top", "### Bold text.", "## next" })]],
      timeout = 5000,
      note = "level and text of this heading only",
    },
  },
}
