-- TESTS/toc_heading_link_spec.lua — a heading that holds a link: the TOC entry shows its text (no link inside a link),
-- and the anchor is made of the text alone, as on GitHub. A code span keeps what it holds.

return function(H)
  local eq = H.eq
  local api = vim.api
  local slug = require("markdown.core.slug")
  require("markdown.config").setup({})

  eq(slug.gfm("See [the docs](docs/a.md)"), "see-the-docs", "the target is no part of the anchor")
  eq(slug.gfm("[![ci](ci.svg)](u) Status"), "status", "a badge adds nothing")
  eq(slug.gfm("The `[a](b)` syntax"), "the-ab-syntax", "code is literal")

  local buf = H.scratch("markdown")
  api.nvim_buf_set_lines(buf, 0, -1, false, { "# T", "", "## See [the docs](docs/a.md)" })
  require("markdown.commands.toc").update(nil, { separators = false, check_gaps = false })
  local entry
  for _, line in ipairs(api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if line:match("^%s*%- ") then entry = vim.trim(line) end
  end
  eq(entry, "- [See the docs](#see-the-docs)", "the entry")
end
