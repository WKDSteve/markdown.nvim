-- Feature markdown.bold-wrap (TESTS/sheets/features.lua): ** on a selection, on a line and on a list, and off again.
return {
  id = "markdown.edit-bold",
  feature = "markdown.bold-wrap",
  title = "markdown.nvim: bold text by ** on a selection",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.doc("bold.md", { "some word here", "- [ ] a task", "> quoted", "1. first" })]],
      note = "text, a task, a quote, a list",
    },
    { keys = [[1Gwviw**]], note = "one word" },
    {
      wait = [[vim.fn.getline(1) == "some **word** here"]],
      timeout = 5000,
      note = "only the word",
    },
    { keys = [[<Esc>1G0f*llviw**]], note = "the same word again" },
    { wait = [[vim.fn.getline(1) == "some word here"]], timeout = 5000, note = "bold is gone" },
    { keys = [[<Esc>2GVjj**]], note = "three whole lines" },
    {
      wait = [[_G.is({ "some word here", "- [ ] **a task**", "> **quoted**", "1. **first**" })]],
      timeout = 5000,
      note = "what makes the line a task, a quote, a list item stays outside",
    },
    { keys = [[<Esc>2GVjj**]], note = "the same lines again" },
    {
      wait = [[_G.is({ "some word here", "- [ ] a task", "> quoted", "1. first" })]],
      timeout = 5000,
      note = "as before",
    },
  },
}
