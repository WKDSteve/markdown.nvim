---@module 'markdown.util.filetype'
--- Which buffers the plugin treats as markdown: one answer for the bindings and for the commands behind them.

local M = {}

---@param ft string? Buffer filetype.
---@return boolean
function M.is_markdown(ft)
  if not ft then return false end
  return ft == "md" or ft == "mdx" or ft == "markdown" or ft:match("^markdown%.") ~= nil
end

return M
