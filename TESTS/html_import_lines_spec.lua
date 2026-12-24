-- TESTS/html_import_lines_spec.lua -- an HTML table whose cells go over several lines can be imported.

return function(H)
  local buf = H.scratch("markdown")
  local html = {
    "<table>",
    "<tr><th>A</th><th>B</th></tr>",
    "<tr><td>",
    "  one",
    "  two",
    "</td><td>x<br>y</td></tr>",
    "</table>",
  }
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, html)
  require("markdown.commands.table").run({ "import" }, { range = 2, line1 = 1, line2 = #html })
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  H.eq(#lines, 3, "header, separator, one row: " .. table.concat(lines, " / "))
  H.ok(lines[3]:find("one two", 1, true) and lines[3]:find("x y", 1, true), lines[3])
end
