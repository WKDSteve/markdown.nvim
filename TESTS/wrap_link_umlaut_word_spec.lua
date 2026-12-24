-- TESTS/wrap_link_umlaut_word_spec.lua -- a link around the word under the cursor takes the whole word, umlauts
-- included.

return function(H)
  local api = vim.api
  require("markdown.config").setup({ links = { cursor = { startinsert = false } } })
  local wrap_link = require("markdown.core.wrap_link")

  for _, case in ipairs({
    { "die Übersicht hier", 8, "die [Übersicht]() hier" },
    { "die Übersicht hier", 4, "die [Übersicht]() hier" },
    { "grün", 0, "[grün]()" },
    { "„Wort“", 4, "„[Wort]()“" },
  }) do
    local buf = H.scratch("markdown")
    api.nvim_buf_set_lines(buf, 0, -1, false, { case[1] })
    api.nvim_win_set_cursor(0, { 1, case[2] })
    wrap_link.wrap_normal()
    H.eq(api.nvim_buf_get_lines(buf, 0, -1, false)[1], case[3], case[1])
  end
end
