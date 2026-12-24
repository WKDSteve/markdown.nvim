-- TESTS/heading_visual_leave_spec.lua -- shifting the headings of a selection ends visual mode.

return function(H)
  H.scratch("markdown")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "## a", "## b", "## c" })
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  local mode
  vim.keymap.set("x", "<Plug>(shift-for-test)", function()
    require("markdown.core.headings").shift_visual_selection(1)
    mode = vim.api.nvim_get_mode().mode
  end, { buffer = true })
  local keys = vim.api.nvim_replace_termcodes("Vj<Plug>(shift-for-test)", true, false, true)
  vim.api.nvim_feedkeys(keys, "xt", false)
  H.eq(
    table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "|"),
    "### a|### b|## c",
    "shifted"
  )
  H.eq(mode, "n", "visual mode is over")
end
