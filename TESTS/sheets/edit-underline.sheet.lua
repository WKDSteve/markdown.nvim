-- Feature markdown.setext-underline (TESTS/sheets/features.lua): a line of = as wide as the heading, corrected when the
-- heading changed, not in a code block.
return {
  id = "markdown.edit-underline",
  feature = "markdown.setext-underline",
  title = "markdown.nvim: a line below every heading",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("under.md", { "# Top", "text", "## Über uns", "```", "# no heading", "```" })]],
      note = "two headings, a code block",
    },
    { keys = [[:MarkdownNvimUnderlineHeadings<CR>]], note = "the command" },
    {
      wait = [[_G.is({ "# Top", "===", "text", "## Über uns", "========", "```", "# no heading", "```" })]],
      timeout = 5000,
      note = "as wide as the text looks, the code is left alone",
    },
    {
      keys = [[1GA more<Esc>:MarkdownNvimUnderlineHeadings<CR>]],
      note = "a longer heading, the command again",
    },
    {
      wait = [[_G.is({ "# Top more", "========", "text", "## Über uns", "========", "```", "# no heading", "```" })]],
      timeout = 5000,
      note = "the line grows, no second one",
    },
  },
}
