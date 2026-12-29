-- Feature markdown.anchor-jump (TESTS/sheets/features.lua): mj on a #link goes to its heading, also to the second of two
-- with one title and to one with an umlaut; one that leads nowhere says so.
return {
  id = "markdown.links-anchor",
  feature = "markdown.anchor-jump",
  title = "markdown.nvim: jump to a heading",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("jump.md", { "# T", "[a](#same-1)", "[b](#über-uns)", "- [c](https://example.test) [d](#same) [e](#same-1)", "[f](#nowhere)", "## Same", "x", "## Same", "y", "## Über uns" })]],
      note = "links to three headings and to none",
    },
    { keys = [[2Gmj]], note = "the second of two headings with one title" },
    { wait = [[_G.row() == 8]], timeout = 5000, note = "it is the second" },
    { keys = [[3Gmj]], note = "a title with an umlaut" },
    { wait = [[_G.row() == 10]], timeout = 5000, note = "the heading" },
    { keys = [[<C-o>]], note = "back where it was pressed" },
    { expect = [[_G.row() == 3]], note = "the jump is in the jump list" },
    { keys = [[4G0f[;;ma]], note = "the key for any link, on the last of three in a list" },
    {
      wait = [[_G.row() == 8]],
      timeout = 5000,
      note = "its heading, not the one of the link before",
    },
    { lua = [[_G.notes = {}]], note = "forget the messages" },
    { keys = [[5Gmj]], note = "a link that leads nowhere" },
    {
      wait = [[_G.said("nowhere") and _G.row() == 5]],
      timeout = 5000,
      note = "a message, the cursor stays",
    },
  },
}
