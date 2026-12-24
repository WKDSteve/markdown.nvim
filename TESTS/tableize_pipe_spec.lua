-- TESTS/tableize_pipe_spec.lua -- `tableize` keeps a `|` in the text of a field in its cell.

return function(H)
  local buf = H.scratch("markdown")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "name,rule", "or,a|b", [[done,a\|b]] })
  H.ok(require("markdown.core.table_mode").tableize(buf, 1, 3, "csv"))
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local tbl = require("markdown.core.table_fmt").parse_all_tables(lines)[1]
  H.eq(tbl.col_count, 2, "two columns: " .. table.concat(lines, " / "))
  H.ok(lines[3]:find([[a\|b]], 1, true), "escaped: " .. lines[3])
  H.ok(lines[4]:find([[ a\|b]], 1, true), "not escaped twice: " .. lines[4])
end
