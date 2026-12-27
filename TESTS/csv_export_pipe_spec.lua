-- TESTS/csv_export_pipe_spec.lua -- `\|` is how a table cell writes a pipe; the CSV export hands on the pipe alone.

return function(H)
  local to_csv = require("markdown.core.table_wrap").to_csv

  H.eq(to_csv({ { [[a \| b]], "c" } })[1], "a | b,c", "the escape is Markdown, not data")
  H.eq(to_csv({ { [[a\\|b]] } })[1], [[a\\|b]], "an escaped backslash escapes no pipe")
end
