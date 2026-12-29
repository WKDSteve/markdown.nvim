-- Feature markdown.table-wrap (TESTS/sheets/features.lua): :MDTableWrap breaks a long cell onto more rows, :MDTableUnwrap
-- puts it together again, and the format command takes a width.
return {
  id = "markdown.edit-table-wrap",
  feature = "markdown.table-wrap",
  title = "markdown.nvim: a table no wider than asked",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.long = { "| Name | Description |", "| ---- | ----------- |", "| bb   | a somewhat long description that overflows the column width |" }
      _G.wide = function()
        local w = 0
        for _, l in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do w = math.max(w, vim.fn.strdisplaywidth(l)) end
        return w
      end
      _G.doc("wide.md", _G.long)]],
      note = "a table with one long cell",
    },
    { keys = [[3G:Markdown table format max=20<CR>]], note = "20 columns at most" },
    {
      wait = [[_G.wide() < 40 and vim.fn.line("$") > 4]],
      timeout = 5000,
      note = "the long cell has several rows",
    },
    {
      expect = [[vim.fn.getline(4):match("^|%s+|") ~= nil]],
      note = "the first column of the next row is empty",
    },
    { keys = [[3G:MDTableUnwrap<CR>]], note = "together again" },
    {
      wait = [[vim.fn.line("$") == 3 and vim.fn.getline(3):find("a somewhat long description that overflows the column width", 1, true) ~= nil]],
      timeout = 5000,
      note = "one row with the whole text",
    },
  },
}
