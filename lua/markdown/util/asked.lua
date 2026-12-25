---@module 'markdown.util.asked'
---@brief The window a list or a question was opened in, for an answer that comes later.
---@description
--- A picker stays open while another window is visited. What is chosen belongs to the window it was asked in: acting on
--- the current one would replace the buffer of that window, or move its cursor to a line of another text.

local api = vim.api

local M = {}

---@class Mkdn.Asked
---@field win integer
---@field buf integer

---@return Mkdn.Asked
function M.here() return { win = api.nvim_get_current_win(), buf = api.nvim_get_current_buf() } end

---Is the window still there, with the buffer it had? The user is told when it is not.
---@param asked Mkdn.Asked
---@param what string  What was chosen, for the message
---@return boolean
function M.still(asked, what)
  if api.nvim_win_is_valid(asked.win) and api.nvim_win_get_buf(asked.win) == asked.buf then
    return true
  end
  require("markdown.util.notify")
    .create("[markdown.open]")
    .warn("Not opened, the window it was asked in is closed or shows another buffer: " .. what)
  return false
end

---Run `fn` in the asked window; the focus stays where it is. Nothing happens when that window is not as it was.
---@param asked Mkdn.Asked
---@param what string
---@param fn fun()
function M.run(asked, what, fn)
  if not M.still(asked, what) then return end
  if api.nvim_get_current_win() == asked.win then return fn() end
  api.nvim_win_call(asked.win, fn)
end

return M
