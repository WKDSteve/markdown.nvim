-- TESTS/slug_github_numbering_spec.lua -- duplicate headings are numbered as on GitHub, past a title that is
-- called like a numbered one; the TOC, the anchor map and the two jumps agree. A hand-written anchor in the old
-- ASCII-only form is reported, never rewritten.

return function(H)
  local slug = require("markdown.core.slug")
  local buf = H.scratch("markdown")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
    "## Title",
    "## Title",
    "> ## Title",
    "## Title-1",
    "[x](#ber-uns)",
    "## Über uns",
  })
  local anchors = {}
  for _, h in ipairs(slug.heading_anchors(buf).list) do
    anchors[#anchors + 1] = h.anchor
  end
  H.eq(table.concat(anchors, " "), "title title-1 title-2 title-1-1 über-uns", "anchor map")

  vim.api.nvim_set_current_buf(buf)
  require("markdown.core.toc").update_markdown_toc("## Table of content", {})
  local body = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  H.ok(
    body:find("](#title-1-1)", 1, true) ~= nil,
    "the TOC counts the quoted heading too: " .. body
  )
  H.ok(body:find("](#title-2)", 1, true) == nil, "and does not list it")

  local refs = require("markdown.core.refs")
  refs.baseline(buf)
  local res = refs.reconcile(buf, { silent = true })
  H.eq(#res.orphans, 1, "the old hand-written anchor is reported")
  body = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  H.ok(body:find("[x](#ber-uns)", 1, true) ~= nil, "and left as written")

  vim.api.nvim_buf_set_lines(
    buf,
    0,
    -1,
    false,
    { "## Title", "## Title", "## Title-1", "[x](#title-1-1)" }
  )
  vim.api.nvim_win_set_cursor(0, { 4, 1 })
  require("markdown.anchor.jump").jump()
  H.eq(vim.api.nvim_win_get_cursor(0)[1], 3, "the jump numbers the same way")
end
