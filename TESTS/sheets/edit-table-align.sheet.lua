-- Feature markdown.table-format (TESTS/sheets/features.lua): the key aligns the table at the cursor, keeps the colons of
-- the separator and an escaped pipe, counts wide characters by their width and leaves the other table alone.
return {
  id = "markdown.edit-table-align",
  feature = "markdown.table-format",
  title = "markdown.nvim: align the table at the cursor",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("align.md", { "|a|b|c|", "|:--|:-:|--:|", "|longer|x \\| y|1|", "|日本|z|22|", "", "|k|v|", "|-|-|", "|1|2|" })]],
      note = "two tables without any space",
    },
    { keys = [[3G<Space>mtf]], note = "the key in the first" },
    {
      wait = [[vim.fn.getline(1):match("^| a%s+|") ~= nil]],
      timeout = 5000,
      note = "it is aligned",
    },
    {
      expect = [[(function()
        local w = vim.fn.strdisplaywidth(vim.fn.getline(1))
        for i = 2, 4 do if vim.fn.strdisplaywidth(vim.fn.getline(i)) ~= w then return false end end
        return true
      end)()]],
      note = "every row is as wide on the screen, with wide characters too",
    },
    {
      expect = [[vim.fn.getline(2):match("^|:%-+|:%-+:|%-+:|$") ~= nil]],
      note = "left, centre, right as before",
    },
    {
      expect = [[vim.fn.getline(3):find("x \\| y", 1, true) ~= nil]],
      note = "the escaped pipe is text",
    },
    { expect = [[vim.fn.getline(6) == "|k|v|"]], note = "the other table is as typed" },
    { lua = [[_G.tick = vim.b.changedtick]], note = "remember the state" },
    { keys = [[3G<Space>mtf]], note = "the key again" },
    { expect = [[vim.b.changedtick == _G.tick]], note = "nothing to do" },
  },
}
