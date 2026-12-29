-- Feature markdown.highlighting (TESTS/sheets/features.lua): a quote has its own colours, a link no underline, and both
-- are there again after the colorscheme changed.
return {
  id = "markdown.view-highlights",
  feature = "markdown.highlighting",
  title = "markdown.nvim: colours of quotes and links",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[_G.fine = function()
        for _, name in ipairs({ "@markup.link.url.markdown_inline", "@markup.link.label.markdown_inline" }) do
          if vim.api.nvim_get_hl(0, { name = name, link = false }).underline then return false end
        end
        return true
      end
      _G.at = function(row, col)
        local s = vim.api.nvim_win_get_position(0)
        return vim.fn.screenattr(s[1] + row, s[2] + col)
      end]],
      note = "reads the groups and the screen",
    },
    {
      lua = [[_G.doc("hl.md", { "text", "", "> quote", "", "[a](https://example.test/a)" })]],
      note = "a quote and a link",
    },
    {
      wait = [[_G.at(3, 3) ~= _G.at(1, 3)]],
      timeout = 5000,
      note = "the quote is not drawn like the text",
    },
    { expect = [[_G.fine()]], note = "no underline" },
    { keys = [[:colorscheme habamax<CR>]], note = "another colorscheme" },
    {
      wait = [[_G.fine() and _G.at(3, 3) ~= _G.at(1, 3)]],
      timeout = 5000,
      note = "the same again",
    },
  },
}
