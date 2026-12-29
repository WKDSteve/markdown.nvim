-- Feature markdown.heading-nav (TESTS/sheets/features.lua): the keys to the next and the previous heading, which stop on
-- a fence too and not on a # inside it, the ones by level, and the same without the fences.
return {
  id = "markdown.edit-heading-nav",
  feature = "markdown.heading-nav",
  title = "markdown.nvim: the keys from heading to heading",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("nav.md", { "# Top", "text", "## One", "```lua", "-- # no heading", "```", "### Deep", "text", "## Two", "end" })]],
      note = "headings of three levels, a code block with a # in it",
    },
    { keys = [[1G<C-f>]], note = "next" },
    { expect = [[_G.row() == 3]], note = "the heading One" },
    { keys = [=[]]]=], note = "next, by the other key" },
    { expect = [[_G.row() == 4]], note = "the fence that opens" },
    { keys = [[<C-f>]], note = "next" },
    { expect = [[_G.row() == 6]], note = "the fence that closes: the # in the block is none" },
    { keys = [[2<C-f>]], note = "two on, by a count" },
    { expect = [[_G.row() == 9]], note = "past Deep to Two" },
    { keys = [[<C-p>]], note = "back" },
    { expect = [[_G.row() == 7]], note = "the heading Deep" },
    { keys = [[[[]], note = "back, by the other key" },
    { expect = [[_G.row() == 6]], note = "the fence" },
    { keys = [[1G2<Space><C-f>]], note = "the next heading of level 2" },
    { expect = [[_G.row() == 3]], note = "the heading One" },
    { keys = [[2<Space><C-f>]], note = "the next one" },
    { expect = [[_G.row() == 9]], note = "Two: neither fence nor Deep counts" },
    { keys = [[1<Space><C-p>]], note = "the previous one of level 1" },
    { expect = [[_G.row() == 1]], note = "the title" },
    { keys = [[G<C-f>]], note = "next at the end" },
    { expect = [[_G.row() == 10]], note = "no wrap: the cursor stays" },
  },
}
