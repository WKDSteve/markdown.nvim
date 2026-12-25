-- Feature markdown.table-formats (TESTS/sheets/features.lua): a new table, the format key, text to a table and back, a
-- table read from a csv file and from a web page, a missing separator, a wider column, and table mode on and off. The
-- text around a table stays as it is.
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
_G.has = function(line) return vim.fn.search("\\V\\^" .. line, "nw") > 0 end
---The table lines from line `from` on.
_G.table_at = function(from)
  return vim.tbl_filter(function(l) return l:sub(1, 1) == "|" end, vim.api.nvim_buf_get_lines(0, from - 1, -1, false))
end
---The column of the second bar of line `n`.
_G.first_bar = function(n)
  return vim.api.nvim_buf_get_lines(0, n - 1, n, false)[1]:find("|", 2, true)
end]]

return {
  id = "markdown.edit-tables",
  feature = "markdown.table-formats",
  title = "markdown.nvim: commands that write and rewrite tables",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    { lua = SETUP, note = "the real setup, a folder of its own" },
    { lua = [[_G.doc("new.md", { "x", "" })]], note = "a line to write below" },
    { keys = [[G:Markdown table new 2 1<CR>]], note = "a new table" },
    {
      expect = [[_G.table_at(2)[1] == "| Column 1 | Column 2 |" and #_G.table_at(2) == 3]],
      note = "two columns, one row",
    },
    {
      lua = [[_G.doc("format.md", { "|a|bb|", "|-|-|", "|longer|x|" })]],
      note = "a crooked table",
    },
    { keys = [[<leader>mtf]], note = "format it" },
    {
      wait = [[_G.is({ "| a      | bb |", "|--------|----|", "| longer | x  |" })]],
      timeout = 5000,
      note = "the columns are as wide as their text",
    },
    { keys = [[u]], note = "undo" },
    { wait = [[_G.is({ "|a|bb|", "|-|-|", "|longer|x|" })]], timeout = 5000, note = "as before" },
    {
      lua = [[_G.doc("text.md", { "before", "a,b", "1,\"2,3\"", "after" })]],
      note = "comma separated lines in a text",
    },
    { keys = [[:2,3Markdown table tableize csv<CR>]], note = "make a table of them" },
    {
      wait = [[_G.is({ "before", "| a | b   |", "| - | --- |", "| 1 | 2,3 |", "after" })]],
      timeout = 5000,
      note = "a quoted comma stays in its cell, the lines around stay",
    },
    { keys = [[3G:Markdown table convert to=csv<CR>]], note = "and back to csv" },
    {
      wait = [[_G.is({ "before", "a,b", "1,\"2,3\"", "after" })]],
      timeout = 5000,
      note = "the same text",
    },
    {
      lua = [[vim.fn.writefile({ "x,y", "1,two" }, _G.dir .. "/in.csv")
      vim.fn.writefile({ "<table><tr><th>p</th><th>q</th></tr><tr><td>5</td><td>6</td></tr></table>" }, _G.dir .. "/in.html")]],
      note = "a csv file and a web page with a table",
    },
    { lua = [[_G.doc("import.md", { "top", "" })]], note = "a line to write below" },
    { keys = [[G:MDTableFromCSV in.csv<CR>]], note = "read the csv file" },
    {
      wait = [[_G.has("| 1 | two |") and _G.has("| x | y   |")]],
      timeout = 5000,
      note = "its table is in the text",
    },
    { keys = [[Go<Esc>:Markdown table import in.html<CR>]], note = "read the page" },
    {
      wait = [[_G.has("| 5 | 6 |") and _G.has("| 1 | two |")]],
      timeout = 5000,
      note = "its table is below, the first one is still there",
    },
    {
      lua = [[_G.doc("fix.md", { "| a | b |", "| 1 | 2 |" })]],
      note = "a table without the line below its head",
    },
    { keys = [[:MDTableFixMissingSeparator<CR>]], note = "add it" },
    {
      wait = [[_G.is({ "| a | b |", "|---|---|", "| 1 | 2 |" })]],
      timeout = 5000,
      note = "it is there",
    },
    { keys = [[gg:MDTableCol inc 4<CR>]], note = "the first column wider" },
    {
      wait = [[vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == "| a     | b |"]],
      timeout = 5000,
      note = "by four",
    },
    {
      lua = [[_G.doc("mode.md", { "| a | b |", "| - | - |", "| 1 | 2 |" })]],
      note = "a table to type in",
    },
    { keys = [[:Markdown table mode on<CR>]], note = "table mode" },
    { keys = [[3G02lcwlonger<Esc>]], note = "a longer cell" },
    {
      wait = [[_G.first_bar(1) == _G.first_bar(3) and _G.has("| longer |")]],
      timeout = 5000,
      note = "the column follows by itself",
    },
    { keys = [[:Markdown table mode off<CR>]], note = "off again" },
    { keys = [[3G02lcwx<Esc>]], note = "a shorter cell" },
    { steady = 800, note = "time for a format that must not come" },
    { expect = [[_G.first_bar(1) ~= _G.first_bar(3)]], note = "the table stays as typed" },
  },
}
