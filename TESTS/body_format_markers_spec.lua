-- TESTS/body_format_markers_spec.lua -- stripping emphasis leaves what is structure: the `*`/`+` of a list item, a
-- thematic break, and a `*` between two blanks.

return function(H)
  local bf = require("markdown.core.body_format")
  local buf = H.scratch("markdown")

  local function format(op, lines)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    bf.format_buffer(buf, { op })
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  end

  H.eq(
    format(
      "strip-emphasis",
      { "* item **x**", "  * _sub_", "> * quoted", "", "***", "> * * *", "2 * 3 * 4" }
    ),
    table.concat({ "* item x", "  * sub", "> * quoted", "", "***", "> * * *", "2 * 3 * 4" }, "\n"),
    "strip-emphasis"
  )
  H.eq(format("strip-bold", { "* **x**", "", "****" }), "* x\n\n****", "strip-bold")

  H.eq(
    format("strip-emphasis", { [[a \* b]], [[\_x\_ and \*not\*]], [[c \\*d*]] }),
    table.concat({ [[a \* b]], [[\_x\_ and \*not\*]], [[c \\d]] }, "\n"),
    "an escaped marker is text; behind an escaped backslash it is a marker"
  )
  H.eq(format("strip-emphasis", { "*", "  +", "> *" }), "*\n  +\n> *", "an empty list item")
end
