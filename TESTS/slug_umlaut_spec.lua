-- TESTS/slug_umlaut_spec.lua — an anchor keeps the letters of every language, as on GitHub: in the TOC, in the anchor
-- list and in the jump to an anchor.

return function(H)
  local eq = H.eq
  local api = vim.api
  local slug = require("markdown.core.slug")
  require("markdown.config").setup({})

  eq(slug.gfm("Über die Größe"), "über-die-größe", "umlauts stay, the capital is lowered")
  eq(slug.gfm("Ärger – „Öl“ & Maß"), "ärger-öl-maß", "typographic punctuation goes")
  eq(slug.slugify("Über", { style = "keep-case" }), "Über", "keep-case")

  local buf = H.scratch("markdown")
  api.nvim_buf_set_lines(buf, 0, -1, false, { "[go](#über-uns)", "", "## Über uns" })
  eq(slug.heading_anchors(buf).list[1].anchor, "über-uns", "anchor of the heading")
  api.nvim_win_set_cursor(0, { 1, 1 })
  require("markdown.anchor.jump").jump()
  eq(api.nvim_win_get_cursor(0)[1], 3, "the jump finds it")
end
