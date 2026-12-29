-- Feature markdown.link-sanitize (TESTS/sheets/features.lua): on save a bare path gets ./ in front, other targets stay, and
-- the command does it without a save.
return {
  id = "markdown.links-sanitize",
  feature = "markdown.link-sanitize",
  title = "markdown.nvim: link targets in one form",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("san.md", { "[a](doc.md) [b](#top) [c](https://example.test/x)", "[d](mailto:a@example.test) [e](../up.md)" })]],
      note = "a bare path among other targets",
    },
    { keys = [[:write<CR>]], note = "save" },
    {
      wait = [[vim.deep_equal(_G.file("san.md"), { "[a](./doc.md) [b](#top) [c](https://example.test/x)", "[d](mailto:a@example.test) [e](../up.md)" })]],
      timeout = 5000,
      note = "only the bare path has changed",
    },
    { lua = [[_G.doc("off.md", { "[a](doc.md)" })]], note = "another file" },
    { keys = [[:Markdown links sanitize<CR>]], note = "the command" },
    {
      wait = [[vim.fn.getline(1) == "[a](./doc.md)" and vim.bo.modified]],
      timeout = 5000,
      note = "changed in the buffer",
    },
    { expect = [[_G.file("off.md")[1] == "[a](doc.md)"]], note = "not yet in the file" },
  },
}
