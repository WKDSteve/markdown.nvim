-- TESTS/copy_plain_code_span_spec.lua -- `copy plain`: a line that starts with a code span in three backticks is text.

return function(H)
  local plain = require("markdown.commands.copy").plain_lines
  local out = plain({ "```make``` builds it", "**bold**", "```sh", "**raw**", "```", "**end**" })
  H.eq(
    table.concat(out, "/"),
    "make builds it/bold/**raw**/end",
    "nothing is dropped, only real blocks stay raw"
  )
end
