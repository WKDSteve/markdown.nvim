-- Feature markdown.table-mode (TESTS/sheets/features.lua): with the mode on, a table is aligned while it is typed, with it
-- off it is left as typed.
return {
  id = "markdown.edit-table-mode",
  feature = "markdown.table-mode",
  title = "markdown.nvim: a table aligned while typing",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("mode.md", { "| a | b |", "| --- | --- |", "| x | y |" })]],
      note = "a small table",
    },
    {
      keys = [[:Markdown table mode on<CR>3G0fxalonger<Esc>]],
      note = "the mode on, a longer cell",
    },
    {
      wait = [[_G.is({ "| a       | b |", "| ------- | - |", "| xlonger | y |" })]],
      timeout = 5000,
      note = "every column is as wide as its widest cell",
    },
    { keys = [[:Markdown table mode off<CR>3G0fxD]], note = "the mode off, the row cut" },
    { lua = [[vim.wait(600)]], note = "longer than the mode waits" },
    {
      expect = [[vim.fn.getline(1) == "| a       | b |" and vim.fn.getline(3) == "| "]],
      note = "nothing is aligned any more",
    },
  },
}
