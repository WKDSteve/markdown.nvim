-- TESTS/fence_rules_spec.lua -- what a fenced code block is, is the same for every command: an info string may hold
-- spaces (```python title="a.py"), a longer fence holds shorter ones, and a line inside is no heading and no prose.

return function(H)
  local api = vim.api
  require("markdown.config").setup({ check_heading_gaps = false })

  local DOC = {
    "# T",
    "",
    '```python title="a b.py"',
    "# a **comment**",
    "",
    "",
    "#### deep [x](y.md)",
    "```",
    "",
    "````md",
    "```",
    "## inner **x** [x](y.md)",
    "```",
    "## inner too",
    "````",
    "",
    "## The **end**",
    "",
    "[x](z.md)",
  }

  ---@param fn fun(buf: integer)
  ---@return string[]
  local function after(fn)
    local buf = H.scratch("markdown")
    api.nvim_buf_set_lines(buf, 0, -1, false, DOC)
    fn(buf)
    return api.nvim_buf_get_lines(buf, 0, -1, false)
  end

  ---The two code blocks are untouched, and the text behind them is not (`want` is in it).
  ---@param what string
  ---@param lines string[]
  ---@param want string
  local function check(what, lines, want)
    local all = table.concat(lines, "\n")
    H.ok(all:find(table.concat(DOC, "\n", 3, 15), 1, true), what .. " keeps the code: " .. all)
    H.ok(all:find(want, 1, true), what .. " does its work behind it: " .. all)
  end

  local ops = { "strip-bold", "collapse-blank-lines" }
  check(
    "format",
    after(function(b) require("markdown.core.body_format").format_buffer(b, ops) end),
    "## The end"
  )
  check(
    "headings format",
    after(function(b) require("markdown.core.heading_format").format_buffer(b) end),
    "## The end"
  )
  check(
    "level shift",
    after(function() require("markdown.core.headings").shift_range(1, #DOC, 1) end),
    "### The **end**"
  )
  check(
    "level shift from a line in the code on",
    after(function() require("markdown.core.headings").shift_range(7, #DOC, 1) end),
    "### The **end**"
  )
  check(
    "underline",
    after(function(b) require("markdown.core.underline_headings").apply(b, { notify = false }) end),
    "## The **end**\n====="
  )
  check(
    "links on save",
    after(function(b) require("markdown.core.link_sanitize").buffer(b) end),
    "[x](./z.md)"
  )
  local toc = after(function() require("markdown.core.toc").update_markdown_toc() end)
  check("toc", toc, "](#the-end)")
  local entries = table.concat(toc, "\n")
  H.ok(not entries:find("](#inner", 1, true), "no entry for a line of code: " .. entries)

  local buf = H.scratch("markdown")
  api.nvim_buf_set_lines(buf, 0, -1, false, DOC)
  H.eq(#require("markdown.core.heading_gaps").find_gaps(buf), 0, "no gap from a comment")
  H.eq(#require("markdown.core.heading_scan").from_buffer(buf), 2, "two headings")
  H.eq(#require("markdown.core.slug").heading_anchors(buf).list, 2, "two anchors")
  H.eq(#require("markdown.core.link_scan").from_buffer(buf), 1, "one link")
end
