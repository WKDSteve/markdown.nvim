---@module 'markdown.util.edit'
--- Opens a file in the current window by its literal name.
local uv = vim.uv or vim.loop

--- `:edit` without any expansion. `fnameescape` is not enough: on Windows it leaves `$` alone, and `:edit` then puts
--- the value of a variable for a `$NAME`. The path is made absolute, because `:edit` reads a leading `+` as a command.
---@param path string  name of a real file, already expanded
return function(path)
  if not (path:match("^[/\\]") or path:match("^%a:[/\\]")) then path = uv.cwd() .. "/" .. path end
  vim.api.nvim_cmd({ cmd = "edit", args = { path }, magic = { file = false, bar = false } }, {})
end
