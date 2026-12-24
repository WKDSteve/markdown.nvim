-- TESTS/tableview_second_write_spec.lua -- `:w` in the table view works more than once.

return function(H)
  local api = vim.api
  require("markdown.config").setup({})
  local renderer = require("markdown.tableview.renderer")

  local buf = api.nvim_create_buf(true, false)
  api.nvim_buf_set_lines(buf, 0, -1, false, {
    "| a | b |",
    "| --- | --- |",
    "| 1 | 2 |",
    "| 3 | 4 |",
    "",
    "| c |",
    "| --- |",
    "| 5 |",
    "| 6 |",
  })
  local tables = require("markdown.tableview.parser").get_tables(buf)
  renderer.render_tables(tables, {})
  renderer.write_back()
  for _, t in ipairs(tables) do
    t.rows[1], t.rows[2] = t.rows[2], t.rows[1]
  end
  renderer.write_back()
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  H.ok(
    lines[3]:find("3", 1, true) and lines[4]:find("1", 1, true),
    "first table: " .. table.concat(lines, " / ")
  )
  H.ok(
    lines[8]:find("6", 1, true) and lines[9]:find("5", 1, true),
    "second table: " .. table.concat(lines, " / ")
  )
  renderer.close_view()
end
