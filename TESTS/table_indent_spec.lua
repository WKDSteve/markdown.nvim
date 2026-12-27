-- TESTS/table_indent_spec.lua -- a table in a list item is indented; every rewrite keeps that, or the table leaves
-- the list.

return function(H)
  local fmt = require("markdown.core.table_fmt")
  local mdtable = require("markdown.commands.mdtable")
  local buf = H.scratch("markdown")
  local source = { "- item", "", "  | a | b |", "  |---|---|", "  | 1 | 2 |" }

  local function check(what, run)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, source)
    vim.api.nvim_win_set_cursor(0, { 5, 4 })
    run()
    local lines = vim.api.nvim_buf_get_lines(buf, 2, -1, false)
    H.eq(#lines, 3, what .. ": rows")
    for _, l in ipairs(lines) do
      H.eq(l:match("^ *"), "  ", what .. ": " .. l)
    end
  end

  check("format", function() fmt.format_table_at_cursor(buf) end)
  check("format buffer", function() fmt.format_tables_in_buffer(buf) end)
  check("wrapped format", function() mdtable.format_at_cursor(buf, { max = 20 }) end)
  check("reflow header", function() mdtable.reflow_header(buf) end)
  check("column width", function() mdtable.col_nudge(buf, 1) end)
  check("unwrap", function() mdtable.unwrap_at_cursor(buf) end)
end
