-- TESTS/refs_chained_renames_spec.lua -- two headings that swap their names at once: each link follows its own heading.

return function(H)
  local api = vim.api
  require("markdown.config").setup({})
  local refs = require("markdown.core.refs")

  local buf = H.scratch("markdown")
  api.nvim_buf_set_lines(
    buf,
    0,
    -1,
    false,
    { "## A", "", "## B", "", "[x](#a) [y](#b) [z](o.md#a)" }
  )
  refs.baseline(buf)
  api.nvim_buf_set_text(buf, 0, 3, 0, 4, { "B" })
  api.nvim_buf_set_text(buf, 2, 3, 2, 4, { "A" })

  local result = refs.reconcile(buf, { silent = true })
  H.eq(
    api.nvim_buf_get_lines(buf, 4, 5, false)[1],
    "[x](#b) [y](#a) [z](o.md#a)",
    "A and B swapped"
  )
  H.eq(result.links, 2, "two links were rewritten")
end
