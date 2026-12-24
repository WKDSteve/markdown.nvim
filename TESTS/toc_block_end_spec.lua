-- TESTS/toc_block_end_spec.lua -- refreshing a TOC replaces the TOC and nothing below it, also when the `---` that
-- closes the block is missing.

return function(H)
  local toc = require("markdown.core.toc")

  ---@param lines string[]
  ---@return string
  local function refreshed(lines)
    local buf = H.scratch("markdown")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    toc.update_markdown_toc("## Table of content")
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
  end

  local head = { "# T", "", "## Table of content", "", "- [Old](#old)" }
  local body =
    { "", "## Intro", "", "a text", "", "- an item", "", "---", "", "## End", "", "last" }

  local out = refreshed(vim.list_extend(vim.deepcopy(head), body))
  H.ok(
    out:find(table.concat(body, "\n", 2), 1, true),
    "a later `---` does not end the TOC: " .. out
  )
  H.ok(out:find("[Intro](#intro)", 1, true), "and the section below it is listed: " .. out)
  H.ok(not out:find("#old", 1, true), "the old entry is gone")

  out = refreshed(vim.list_extend(vim.deepcopy(head), { "", "## Intro", "", "a text" }))
  H.ok(out:find("## Intro\n\na text", 1, true), "no `---` in the whole document: " .. out)

  out = refreshed(vim.list_extend(vim.deepcopy(head), { "", "a sentence", "", "## Intro" }))
  H.ok(out:find("a sentence", 1, true), "text right below the entries stays: " .. out)

  -- a block that is closed is refreshed in place, and a second run changes nothing
  local closed = refreshed({
    "# T",
    "",
    "## Table of content",
    "",
    "  - [Intro](#intro)",
    "",
    "---",
    "",
    "## Intro",
  })
  H.eq(select(2, closed:gsub("Table of content", "")), 1, "one TOC")
  H.eq(select(2, closed:gsub("%-%-%-", "")), 1, "one separator")

  -- entries with another marker are the TOC too: a second run listed everything twice
  for _, marker in ipairs({ "1.", "•" }) do
    local buf = H.scratch("markdown")
    vim.api.nvim_buf_set_lines(
      buf,
      0,
      -1,
      false,
      { "# T", "", "## One", "see [x](#one)", "## Two" }
    )
    toc.update_markdown_toc("## Table of content", { marker = marker })
    local once = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    toc.update_markdown_toc("## Table of content", { marker = marker })
    H.eq(
      table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "|"),
      table.concat(once, "|"),
      "marker " .. marker
    )
  end
end
