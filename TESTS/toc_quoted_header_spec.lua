-- TESTS/toc_quoted_header_spec.lua -- a TOC header shown in a code block is an example: neither a refresh nor the
-- save-time reconcile may rewrite the code from there on.

return function(H)
  local toc = require("markdown.core.toc")
  local refs = require("markdown.core.refs")
  local example = { "```markdown", "## Table of content", "", "- [x](#x)", "keep me", "```" }
  local text = vim.list_extend(vim.list_slice(example), { "", "# T", "", "## One" })

  local buf = H.scratch("markdown")
  local function get(n)
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, n or -1, false), "\n")
  end

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, text)
  refs.reconcile(buf, { silent = true })
  H.eq(get(), table.concat(text, "\n"), "reconcile: a quoted header is no TOC to refresh")

  toc.update_markdown_toc("## Table of content", {})
  H.eq(get(#example), table.concat(example, "\n"), "the code block is untouched")
  H.ok(get():find("- [One](#one)", 1, true), "a TOC of its own was made")
end
