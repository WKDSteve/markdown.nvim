-- TESTS/refs_other_buffer_spec.lua -- live reference sync that ends after a buffer switch writes the TOC of its own
-- buffer, not one into the buffer that is current by then.

return function(H)
  local api = vim.api
  require("markdown.config").setup({ check_heading_gaps = false })
  local refs = require("markdown.core.refs")

  local doc = H.scratch("markdown")
  api.nvim_buf_set_lines(
    doc,
    0,
    -1,
    false,
    { "# T", "", "## Table of content", "", "- [A](#a)", "", "---", "", "## B" }
  )
  refs.baseline(doc)

  local other = H.scratch("markdown")
  local text = { "# Other", "", "## X" }
  api.nvim_buf_set_lines(other, 0, -1, false, text)

  refs.reconcile(doc, { silent = true })
  H.eq(
    table.concat(api.nvim_buf_get_lines(other, 0, -1, false), "\n"),
    table.concat(text, "\n"),
    "the other buffer"
  )
  H.ok(
    table.concat(api.nvim_buf_get_lines(doc, 0, -1, false), "\n"):find("[B](#b)", 1, true),
    "its own TOC is new"
  )
  H.eq(api.nvim_get_current_buf(), other, "and the user stays where they are")
end
