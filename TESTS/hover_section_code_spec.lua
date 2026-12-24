-- TESTS/hover_section_code_spec.lua -- the preview of a section goes on behind a `#` comment in a code block, and such a
-- comment is not the section somebody links to.

return function(H)
  local section = require("markdown.hover.section")
  local lines = {
    "```sh",
    "# setup",
    "```",
    "## Setup",
    "```sh",
    "# install",
    "make",
    "```",
    "after",
    "## Next",
  }
  local want = table.concat(lines, "/", 4, 9)

  local buf = H.scratch("markdown")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  H.eq(
    table.concat(section.anchor({ anchor = "setup" }, {}, buf).lines, "/"),
    want,
    "in this buffer"
  )

  local path = vim.fn.tempname() .. ".md"
  vim.fn.writefile(lines, path)
  local got = section.file_anchor({ anchor = "setup", path = path }, {}).lines
  os.remove(path)
  H.eq(table.concat(got, "/"), want, "in another file")
end
