-- TESTS/support/nvim011.lua -- loaded INSIDE the child editor of a sheet whose snapshots hold the colours of a Markdown
-- buffer (`dofile(vim.fn.getcwd() .. "/TESTS/support/nvim011.lua")`), before that buffer gets its filetype.
--
-- Neovim 0.12 highlights Markdown with treesitter (`vim.treesitter.start()` in its ftplugin), 0.11 with the syntax file:
-- other cells are coloured, whatever markdown.nvim does. Here 0.11 starts treesitter too, so one snapshot holds for both.
-- On 0.12 this file does nothing.

if vim.fn.has("nvim-0.12") == 0 then
  vim.api.nvim_create_autocmd("FileType", {
    pattern = "markdown",
    callback = function(ev) vim.treesitter.start(ev.buf) end,
  })
end
