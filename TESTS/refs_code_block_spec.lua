-- TESTS/refs_code_block_spec.lua -- renaming a heading leaves the text of a code block alone.

return function(H)
  local api = vim.api
  require("markdown.config").setup({})
  local refs = require("markdown.core.refs")
  local buf = H.scratch("markdown")
  api.nvim_buf_set_lines(buf, 0, -1, false, { "## Old", "[x](#old)", "```md", "[x](#old)", "```" })
  refs.baseline(buf)
  api.nvim_buf_set_text(buf, 0, 3, 0, 6, { "New" })
  refs.reconcile(buf, { silent = true })
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  H.eq(lines[2], "[x](#new)", "the link")
  H.eq(lines[4], "[x](#old)", "the example")
end
