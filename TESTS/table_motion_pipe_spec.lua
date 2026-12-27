-- TESTS/table_motion_pipe_spec.lua — an escaped pipe is text of a cell: the cell motions do not stop behind it and
-- `o` in table mode does not make a column of it.

return function(H)
  local eq = H.eq
  local api = vim.api
  local tm = require("markdown.core.table_mode")
  require("markdown.config").setup({})

  local buf = H.scratch("markdown")
  local row = "| a \\| b | c |"
  api.nvim_buf_set_lines(buf, 0, -1, false, { "| h1     | h2  |", "| ------ | --- |", row })

  api.nvim_win_set_cursor(0, { 3, 2 })
  tm.next_cell()
  eq(api.nvim_win_get_cursor(0)[2], row:find("c", 1, true) - 1, "next cell is the one with c")
  tm.prev_cell()
  eq(api.nvim_win_get_cursor(0)[2], 2, "previous cell is the first one")

  tm.insert_row(buf, 2, "below")
  vim.cmd("stopinsert")
  local added = api.nvim_buf_get_lines(buf, 3, 4, false)[1]
  eq(select(2, added:gsub("|", "")), 3, "the new row has two cells")
end
