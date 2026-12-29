-- Feature markdown.toc (TESTS/sheets/features.lua): the key inserts a table of contents, a count limits its levels, two
-- equal titles get two anchors, and a second press refreshes it in place.
return {
  id = "markdown.edit-toc-levels",
  feature = "markdown.toc",
  title = "markdown.nvim: the table of contents by key",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.toc = function()
        local out = {}
        for _, l in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do out[#out + 1] = l:match("%]%((#.*)%)$") end
        return table.concat(out, " ")
      end]],
      note = "reads the anchors",
    },
    {
      lua = [[_G.doc("toc.md", { "# T", "", "## Über uns", "x", "### Deep", "y", "## Note", "z", "## Note", "end" })]],
      note = "three levels, one title twice",
    },
    { keys = [[2<Space>toc]], note = "two levels" },
    {
      wait = [[_G.toc() == "#über-uns #note #note-1"]],
      timeout = 5000,
      note = "without Deep, the second Note has its own anchor",
    },
    { keys = [[3<Space>toc]], note = "three levels" },
    {
      wait = [[_G.toc() == "#über-uns #deep #note #note-1"]],
      timeout = 5000,
      note = "refreshed, there is one table only",
    },
    { keys = [[1G/^## Note<CR>dd]], note = "a section less" },
    { keys = [[3<Space>toc]], note = "again" },
    {
      wait = [[_G.toc() == "#über-uns #deep #note"]],
      timeout = 5000,
      note = "it has gone from the table",
    },
  },
}
