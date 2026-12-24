-- TESTS/wrap_link_selection_spec.lua -- a link around a visual selection takes exactly the selected text: umlauts at
-- its end, whole lines (`V`), `v$`, and the space next to a word.

return function(H)
  local api = vim.api
  require("markdown.config").setup({ links = { cursor = { startinsert = false } } })
  local wrap_link = require("markdown.core.wrap_link")

  for _, case in ipairs({
    { "x grü y", 2, "vll", "x [grü]() y" },
    { "  a whole line", 4, "V", "  [a whole line]()" },
    { "ab cd", 3, "v$", "ab [cd]()" },
    { "one two three", 4, "vlll", "one [two]() three" },
  }) do
    local buf = H.scratch("markdown")
    api.nvim_buf_set_lines(buf, 0, -1, false, { case[1] })
    api.nvim_win_set_cursor(0, { 1, case[2] })
    vim.cmd("normal! " .. case[3])
    wrap_link.wrap_visual()
    H.eq(api.nvim_buf_get_lines(buf, 0, -1, false)[1], case[4], case[3])
  end
end
