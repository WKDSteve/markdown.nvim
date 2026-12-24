-- TESTS/tableize_separator_spec.lua -- `tableize` with a separator that is not ASCII.

return function(H)
  local buf = H.scratch("markdown")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "a→b", '"x→y"→2' })
  H.ok(require("markdown.core.table_mode").tableize(buf, 1, 2, "→"))
  local rows = require("markdown.core.table_fmt").parse_all_tables(
    vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  )[1].rows
  H.eq(table.concat(rows[1], ";"), "a;b", "header")
  H.eq(table.concat(rows[2], ";"), "x→y;2", "a quoted field keeps the character")
end
