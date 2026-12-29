-- Feature markdown.headline-spacing (TESTS/sheets/features.lua): :Markdown headline_spacing sets a rule between two
-- sections, none after an empty one, none by a ## in a code block, and changes nothing the second time.
return {
  id = "markdown.edit-headline-spacing",
  feature = "markdown.headline-spacing",
  title = "markdown.nvim: a rule between the sections",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("space.md", { "# T", "## A", "text", "## Empty", "## B", "```", "## no heading", "```" })]],
      note = "sections without any space between them",
    },
    { keys = [[:Markdown headline_spacing<CR>]], note = "the command" },
    {
      wait = [[_G.is({ "# T", "## A", "text", "", "---", "", "## Empty", "", "## B", "```", "## no heading", "```", "", "---", "" })]],
      timeout = 5000,
      note = "a rule after A and after the last one, a blank line after the empty one, the code is left alone",
    },
    { lua = [[_G.tick = vim.b.changedtick]], note = "remember the state" },
    { keys = [[:Markdown headline_spacing<CR>]], note = "again" },
    { expect = [[vim.b.changedtick == _G.tick]], note = "nothing to do" },
    { keys = [[u]], note = "undo" },
    {
      expect = [[_G.is({ "# T", "## A", "text", "## Empty", "## B", "```", "## no heading", "```" })]],
      note = "one undo takes it back",
    },
  },
}
