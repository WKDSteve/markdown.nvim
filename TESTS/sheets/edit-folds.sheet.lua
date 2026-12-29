-- Feature markdown.folding (TESTS/sheets/features.lua): fold and unfold a section, everything below level 2, the
-- previous heading, and open all; a heading with an underline folds like one with a #.
return {
  id = "markdown.edit-folds",
  feature = "markdown.folding",
  title = "markdown.nvim: the keys that fold sections",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.shut = function(n) return vim.fn.foldclosed(n) end]],
      note = "reads the line a closed fold starts at",
    },
    {
      lua = [[_G.doc("fold.md", { "# Top", "text", "## One", "a", "### Deep", "b", "## Two", "c" })]],
      note = "headings of three levels",
    },
    { keys = [[zR3G,f]], note = "fold the section One" },
    {
      expect = [[_G.shut(3) == 3 and vim.fn.foldclosedend(3) == 6 and _G.shut(7) == -1]],
      note = "One with Deep in it, Two stays open",
    },
    { keys = [[,f]], note = "the same key again" },
    { expect = [[_G.shut(3) == -1]], note = "open" },
    { keys = [[zk]], note = "the outline" },
    {
      expect = [[_G.shut(5) == 5 and _G.shut(4) == -1 and _G.shut(8) == -1]],
      note = "what is below level 2 is folded, the rest stays in sight",
    },
    { keys = [[zu]], note = "open all" },
    {
      expect = [[_G.shut(4) == -1 and _G.shut(6) == -1 and _G.shut(8) == -1]],
      note = "nothing is folded",
    },
    { keys = [[8Gzi]], note = "fold the previous heading" },
    { expect = [[_G.shut(8) == 7 and _G.shut(4) == -1]], note = "the section Two only" },
    {
      lua = [[_G.doc("setext.md", { "Top", "===", "text", "Sub", "---", "more" })]],
      note = "the same with underlined headings",
    },
    { keys = [[zR5G,f]], note = "fold from the underline" },
    {
      expect = [[_G.shut(6) == 5 and _G.shut(3) == -1]],
      note = "the section Sub, its title stays in sight",
    },
  },
}
