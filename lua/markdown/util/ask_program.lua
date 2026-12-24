---@module 'markdown.util.ask_program'
--- Asks before the system's handler runs a program that is named by the text of a buffer
--- (`lib.nvim.fs.open.ask_program`). Without that module nothing is asked.

local M = {}

---@param path string  A path as it is on disk; a web address is passed through
---@param open fun(): boolean
---@return boolean|nil ok  what `open` returned; nil while the question is open; false when nobody can be asked
function M.before(path, open)
  local ok, ask_program = pcall(require, "lib.nvim.fs.open.ask_program")
  if not ok then return open() end
  return ask_program(path, open, require("markdown.util.notify").create("[markdown.open]").warn)
end

return M
