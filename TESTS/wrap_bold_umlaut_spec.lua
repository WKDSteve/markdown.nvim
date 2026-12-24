-- TESTS/wrap_bold_umlaut_spec.lua -- `**` around a selection that ends in a character of several bytes, or behind the
-- line (`v$`).

return function(H)
  local api = vim.api
  require("markdown.config").setup({})
  local wrap = require("markdown.core.wrap")

  ---@param line string
  ---@param col integer
  ---@param keys string
  ---@return string
  local function bold(line, col, keys)
    local buf = H.scratch("markdown")
    api.nvim_feedkeys(api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    api.nvim_buf_set_lines(buf, 0, -1, false, { line })
    api.nvim_win_set_cursor(0, { 1, col })
    vim.cmd("normal! " .. keys)
    wrap.toggle_visual_bold()
    return api.nvim_buf_get_lines(buf, 0, -1, false)[1]
  end

  H.eq(bold("x grü y", 2, "vll"), "x **grü** y", "the last character is an umlaut")
  H.eq(bold("x grü", 4, "vhh"), "x **grü**", "selected backwards")
  H.eq(bold("x **grü** y", 4, "vll"), "x grü y", "and back again")
  H.eq(bold("ab cd", 3, "v$"), "ab **cd**", "to the end of the line with $")
end
