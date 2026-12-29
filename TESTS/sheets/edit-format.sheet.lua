-- Feature markdown.format (TESTS/sheets/features.lua): :Markdown format on the buffer, on a file and on the folder, the
-- dry run, and code that stays as it is.
return {
  id = "markdown.edit-format",
  feature = "markdown.format",
  title = "markdown.nvim: format the text of a buffer, a file, a folder",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("a.md", { "* one  ", "some **bold** `**code**`", "", "", "", "```", "**kept**  ", "```" })]],
      note = "bold text, bullets, blank lines, and code",
    },
    { keys = [[:Markdown format no-such-op<CR>]], note = "an operation there is not" },
    {
      expect = [[_G.said("no-such-op") and not vim.bo.modified]],
      note = "a message names it, nothing is changed",
    },
    {
      keys = [[:Markdown format strip-bold collapse-blank-lines<CR>]],
      note = "two operations at once",
    },
    {
      wait = [[_G.is({ "* one  ", "some bold `**code**`", "", "```", "**kept**  ", "```" })]],
      timeout = 5000,
      note = "bold and blank lines are gone, both kinds of code are as before",
    },
    { keys = [[u]], note = "undo" },
    { expect = [[vim.api.nvim_buf_line_count(0) == 8]], note = "one undo takes both back" },
    {
      lua = [[vim.fn.writefile({ "x **y**" }, _G.dir .. "/b.md")]],
      note = "another file, not open",
    },
    { keys = [[:Markdown format strip-bold scope=b.md dry-run<CR>]], note = "a dry run" },
    { expect = [[_G.file("b.md")[1] == "x **y**"]], note = "the file is as it was" },
    { keys = [[:Markdown format strip-bold scope=b.md<CR>]], note = "now in earnest" },
    {
      wait = [[_G.file("b.md")[1] == "x y"]],
      timeout = 5000,
      note = "the file is changed on the disk",
    },
  },
}
