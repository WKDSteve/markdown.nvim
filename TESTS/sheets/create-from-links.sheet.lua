-- Feature markdown.links-create (TESTS/sheets/features.lua): :Markdown create fs makes the files and folders the links of
-- the buffer name and leaves an existing file alone; :Markdown links create puts links for a folder on the clipboard (a
-- table of this sheet, not the machine's).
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
_G.copied = function() return table.concat(_G.clip, "\n") end
---What lies in the project folder, sorted.
_G.names = function()
  local out = {}
  for name in vim.fs.dir(_G.dir) do out[#out + 1] = name end
  table.sort(out)
  return out
end]]

return {
  id = "markdown.create-from-links",
  feature = "markdown.links-create",
  title = "markdown.nvim: files made from links, links made from files",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    { lua = SETUP, note = "the real setup, a folder of its own" },
    {
      lua = [[vim.fn.writefile({ "mine" }, _G.dir .. "/old.md")
      vim.fn.mkdir(_G.dir .. "/tree/deep", "p")
      vim.fn.writefile({ "" }, _G.dir .. "/tree/one.md")
      vim.fn.writefile({ "" }, _G.dir .. "/tree/deep/two.md")]],
      note = "a file that exists, and a small tree",
    },
    {
      lua = [[_G.doc("make.md", { "[a](sub/new.md) [b](dir2/) [c](old.md) [d](https://example.test/x.md) [e](#here)" })]],
      note = "links to a new file, a new folder, an old file, the web and a heading",
    },
    { keys = [[:Markdown create fs<CR>]], note = "create what is missing" },
    { wait = [[_G.said("2 created, 1 already existed")]], timeout = 5000, note = "it counts" },
    {
      expect = [[_G.file("sub/new.md") ~= nil and vim.fn.isdirectory(_G.dir .. "/dir2") == 1]],
      note = "the file and the folder are there",
    },
    {
      expect = [[vim.deep_equal(_G.file("old.md"), { "mine" })]],
      note = "the old file has its content",
    },
    {
      expect = [[vim.deep_equal(_G.names(), { "dir2", "make.md", "old.md", "sub", "tree" })]],
      note = "nothing else was made",
    },
    { keys = [[:Markdown links create tree<CR>]], note = "links for a folder" },
    {
      wait = [[_G.copied():find("one.md", 1, true) ~= nil]],
      timeout = 5000,
      note = "are on the clipboard",
    },
    { expect = [[not _G.copied():find("two.md", 1, true)]], note = "without the folder below it" },
    { keys = [[:Markdown links create -r tree<CR>]], note = "with -r" },
    {
      wait = [[_G.copied():find("one.md", 1, true) ~= nil and _G.copied():find("deep/two.md", 1, true) ~= nil]],
      timeout = 5000,
      note = "the folder below it is in",
    },
  },
}
