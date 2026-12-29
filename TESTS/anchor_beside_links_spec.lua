-- TESTS/anchor_beside_links_spec.lua -- a line with an `#anchor` and other links: the one under the cursor is taken, the
-- jump can be taken back with <C-o>, an anchor without a heading says so.
return function(H)
  local eq = H.eq
  local api = vim.api
  require("markdown").setup({})
  local handler, url = require("markdown.handler"), require("markdown.handler.url")

  local LINE = "- [web](https://example.test/a) [one](#one) [two](#two)"
  local function fresh()
    local buf = H.scratch("markdown")
    api.nvim_buf_set_lines(buf, 0, -1, false, { "# T", LINE, "## One", "x", "## Two" })
  end
  local function on(text) api.nvim_win_set_cursor(0, { 2, (LINE:find(text, 1, true)) }) end
  local function row() return api.nvim_win_get_cursor(0)[1] end

  local opened = {}
  local real = url.open_target
  url.open_target = function(target)
    opened[#opened + 1] = target
    return true
  end
  fresh()
  on("web")
  handler.handle_cursor_action()
  eq(row(), 2, "a web link in a list line with anchors: the cursor stays")
  eq(table.concat(opened, " "), "https://example.test/a", "and the web link is opened")
  url.open_target = real

  on("two")
  handler.handle_cursor_action()
  eq(row(), 5, "the action takes the anchor under the cursor, not the first of the line")
  api.nvim_feedkeys(vim.keycode("<C-o>"), "xt", false)
  eq(row(), 2, "<C-o> leads back to the link")
  on("two")
  require("markdown.anchor.jump").jump()
  eq(row(), 5, "so does the anchor key")
  api.nvim_win_set_cursor(0, { 2, 0 })
  require("markdown.anchor.jump").jump()
  eq(row(), 3, "beside every link the first anchor counts")

  -- a paragraph goes another way than a list line
  api.nvim_buf_set_lines(0, 0, -1, false, { "see [b](#two) and [c](#gone)", "", "## Two" })
  api.nvim_win_set_cursor(0, { 1, 5 })
  handler.handle_cursor_action()
  eq(row(), 3, "a link in a paragraph")
  api.nvim_feedkeys(vim.keycode("<C-o>"), "xt", false)
  eq(row(), 1, "and back")
  local said = {}
  local notify = vim.notify
  vim.notify = function(text) said[#said + 1] = tostring(text) end
  api.nvim_win_set_cursor(0, { 1, 20 })
  handler.handle_cursor_action()
  vim.wait(1000, function() return #said > 0 end)
  vim.notify = notify
  eq(row(), 1, "no heading: the cursor stays")
  eq(table.concat(said, " "):find("gone", 1, true) ~= nil, true, "and a message names the anchor")
end
