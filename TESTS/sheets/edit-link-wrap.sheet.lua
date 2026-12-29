-- Feature markdown.link-wrap (TESTS/sheets/features.lua): the word under the cursor or a selection becomes a link; an
-- address lands behind, text in front.
return {
  id = "markdown.edit-link-wrap",
  feature = "markdown.link-wrap",
  title = "markdown.nvim: a link around a word",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("wrap.md", { "see word here", "open https://example.test/a now", "two words here" })]],
      note = "a word, an address, two words",
    },
    { keys = [[1Gw<Space>[<Esc>]], note = "the word under the cursor" },
    {
      wait = [[vim.fn.getline(1) == "see [word]() here"]],
      timeout = 5000,
      note = "it is the text of the link",
    },
    { keys = [[2G0wvE<Space>[<Esc>]], note = "an address, selected" },
    {
      wait = [[vim.fn.getline(2) == "open [](https://example.test/a) now"]],
      timeout = 5000,
      note = "it is the target",
    },
    { keys = [[3G0vee<Space>[<Esc>]], note = "two words, selected" },
    {
      wait = [[vim.fn.getline(3) == "[two words]() here"]],
      timeout = 5000,
      note = "both are the text",
    },
  },
}
