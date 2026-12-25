-- Feature markdown.refs (TESTS/sheets/features.lua): :Markdown toc writes and refreshes the table of contents; after a
-- heading was renamed, saving brings it and the links to that heading along; saving also turns the backslashes of a
-- path into slashes.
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
---The entries of the table of contents.
_G.toc = function()
  local out = {}
  for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    out[#out + 1] = line:match("^%s*%- (%[.*%]%(#.*%))$")
  end
  return out
end]]

return {
  id = "markdown.edit-toc-refs",
  feature = "markdown.refs",
  title = "markdown.nvim: table of contents, links and paths follow on save",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    { lua = SETUP, note = "the real setup, a folder of its own" },
    {
      lua = [[_G.doc("toc.md", { "# T", "", "## Alpha one", "see [b](#beta)", "", "## Beta", "y" })]],
      note = "two sections, one links to the other",
    },
    { keys = [[:Markdown toc<CR>]], note = "insert the table of contents" },
    {
      expect = [[_G.toc()[1] == "[Alpha one](#alpha-one)" and _G.toc()[2] == "[Beta](#beta)" and #_G.toc() == 2]],
      note = "one line for each section",
    },
    { keys = [[:write<CR>]], note = "save" },
    { keys = [[/^## Beta<CR>:substitute/Beta/Gamma ray/<CR>]], note = "rename a heading" },
    { expect = [[_G.toc()[2] == "[Beta](#beta)"]], note = "nothing follows yet" },
    { keys = [[:write<CR>]], note = "save" },
    {
      wait = [[_G.toc()[2] == "[Gamma ray](#gamma-ray)"]],
      timeout = 5000,
      note = "the table of contents follows",
    },
    {
      expect = [[vim.tbl_contains(_G.file("toc.md"), "see [b](#gamma-ray)")]],
      note = "so does the link in the text, in the file too",
    },
    {
      keys = [[Go<CR>## Delta<Esc>:Markdown toc<CR>]],
      note = "another section, and the table of contents again",
    },
    {
      wait = [[#_G.toc() == 3 and _G.toc()[3] == "[Delta](#delta)"]],
      timeout = 5000,
      note = "it has the new line and is there once",
    },
    {
      lua = [[_G.doc("links.md", { "[a](.\\sub\\new.md) [w](https://example.test/a\\b)" })]],
      note = "a link with backslashes and a web address",
    },
    { keys = [[:write<CR>]], note = "save" },
    {
      wait = [[_G.file("links.md")[1] == "[a](./sub/new.md) [w](https://example.test/a\\b)"]],
      timeout = 5000,
      note = "the path has slashes, the web address is left alone",
    },
  },
}
