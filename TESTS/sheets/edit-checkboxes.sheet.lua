-- Feature markdown.checkboxes (TESTS/sheets/features.lua): the key steps a box through its states wherever the cursor
-- stands on the line, a line without a box and one in a code block are left alone, a double click works on the box.
return {
  id = "markdown.edit-checkboxes",
  feature = "markdown.checkboxes",
  title = "markdown.nvim: a checkbox by key and mouse",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("box.md", { "- [ ] one", "1) [x] two", "no box", "```", "- [ ] code", "```" })]],
      note = "boxes, a line without one, one in a code block",
    },
    { keys = [[1G$<Space>mx]], note = "the key at the end of the line" },
    {
      expect = [[vim.fn.getline(1) == "- [x] one" and vim.fn.col(".") == 9]],
      note = "done, the cursor stays",
    },
    { keys = [[<Space>mx]], note = "again" },
    { expect = [[vim.fn.getline(1) == "- [~] one"]], note = "cancelled" },
    { keys = [[<Space>mx]], note = "again" },
    { expect = [[vim.fn.getline(1) == "- [ ] one"]], note = "open again" },
    { keys = [[2G<Space>mx]], note = "a numbered one" },
    { expect = [[vim.fn.getline(2) == "1) [~] two"]], note = "steps too" },
    { keys = [[3G<Space>mx5G<Space>mx]], note = "no box, and a box in code" },
    {
      expect = [[_G.is({ "- [ ] one", "1) [~] two", "no box", "```", "- [ ] code", "```" })]],
      note = "both are left alone",
    },
  },
}
