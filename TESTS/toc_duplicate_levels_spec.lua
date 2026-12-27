-- TESTS/toc_duplicate_levels_spec.lua — a heading the TOC leaves out (by its level) still counts for the `-1` of a
-- later one with the same title, as on GitHub.

return function(H)
  local eq = H.eq
  local api = vim.api
  require("markdown.config").setup({})

  local buf = H.scratch("markdown")
  api.nvim_buf_set_lines(
    buf,
    0,
    -1,
    false,
    { "# Intro", "", "##### Usage", "", "## Intro", "", "## Usage" }
  )
  require("markdown.commands.toc").update(nil, { separators = false, check_gaps = false })
  local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  eq(text:match("%[Intro%]%((.-)%)"), "#intro-1", "the H1 took #intro")
  eq(text:match("%[Usage%]%((.-)%)"), "#usage-1", "the H5 took #usage")
end
