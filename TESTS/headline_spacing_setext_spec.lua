-- TESTS/headline_spacing_setext_spec.lua — `---` directly under a line of text underlines a heading; closing the
-- section must not part the two.

return function(H)
  local eq = H.eq
  local api = vim.api
  local hs = require("markdown.core.headline_spacing")
  require("markdown.config").setup({})

  local function run(lines)
    local buf = H.scratch("markdown")
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    hs.apply_headl_separators(buf, { notify = false })
    return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  end

  eq(
    run({ "## A", "", "Sub", "---", "", "## B" }),
    "## A\n\nSub\n---\n\n---\n\n## B",
    "the underline stays with its text"
  )
  -- under a list item `---` is a separator, as before
  eq(run({ "## A", "", "- x", "---", "## B" }), "## A\n\n- x\n\n---\n\n## B", "a rule under a list")
  -- a lazy line under a list item and a line under another rule are no setext heading
  eq(
    run({ "## A", "", "- x", "more", "---", "## B" }),
    "## A\n\n- x\nmore\n\n---\n\n## B",
    "a rule after a lazy list line"
  )
  eq(run({ "## A", "", "***", "---", "## B" }), "## A\n\n***\n\n---\n\n## B", "a rule after a rule")
end
