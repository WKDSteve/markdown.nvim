-- TESTS/wrap_bold_markers_spec.lua -- `**` on a selection that includes the asterisks takes them away instead of
-- adding a second pair.

return function(H)
  local api = vim.api
  require("markdown.config").setup({})
  local wrap = require("markdown.core.wrap")

  for _, case in ipairs({
    { "**bold** rest", 0, "bold rest" },
    { "a **bold** rest", 2, "a bold rest" },
  }) do
    local buf = H.scratch("markdown")
    api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    api.nvim_buf_set_lines(buf, 0, -1, false, { case[1] })
    api.nvim_win_set_cursor(0, { 1, case[2] })
    vim.cmd("normal! v7l")
    wrap.toggle_visual_bold()
    H.eq(api.nvim_buf_get_lines(buf, 0, -1, false)[1], case[3], case[1])
  end
end
