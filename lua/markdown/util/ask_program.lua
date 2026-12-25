---@module 'markdown.util.ask_program'
--- Asks before the system's handler runs a program that is named by the text of a buffer
--- (`lib.nvim.fs.open.ask_program`). Without that module nothing is asked.

local M = {}

---@param path string  A path as it is on disk; a web address is passed through
---@param open fun(): boolean
---@param yes? string  What the user agreed to when asked about another computer (`markdown.util.share`). lib.nvim gets it
---  as `host_asked`, for a question of its own about the computer: it is answered then.
---@return boolean|nil ok  what `open` returned; nil while the question is open; false when nobody can be asked
function M.before(path, open, yes)
  local ok, ask_program = pcall(require, "lib.nvim.fs.open.ask_program")
  if not ok then return open() end
  local warn = require("markdown.util.notify").create("[markdown.open]").warn
  return ask_program(path, open, warn, { host_asked = yes ~= nil })
end

---@param why string
---@param address string
---@return false
local function refuse(why, address)
  local notify = require("markdown.util.notify").create("[markdown.open]")
  notify.warn(("not opened, the link %s: %s"):format(why, vim.fn.strtrans(address)))
  return false
end

---The computers the user works on: those of the document and of the working directory.
---@return string[]
local function own() return { vim.fn.expand("%:p:h"), (vim.uv or vim.loop).cwd() or "" } end

---Call `open` for an address from a document. A `file:` address may name another computer or a program: the user is
---asked about the computer first, then about the program. Everything else is opened at once.
---@param address string
---@param open fun(): boolean
---@return boolean|nil ok  as for `before`; false also for an address that is refused
function M.address(address, open)
  local ok, is_program = pcall(require, "lib.nvim.fs.open.is_program")
  local known, uri = pcall(require, "lib.nvim.uri")
  if not (ok and type(is_program.link) == "function" and known and uri.as_file) then
    -- this lib.nvim would open one without a word
    if not address:lower():find("file:", 1, true) then return open() end
    return refuse("cannot be checked, lib.nvim is too old", address)
  end
  if not uri.as_file(address) then return open() end
  local why = is_program.link(address)
  if why == "contains a control character" then return refuse(why, address) end
  -- the address itself: as a path (`//server/x`) it would be an ordinary one outside Windows
  local warn = require("markdown.util.notify").create("[markdown.open]").warn
  return require("lib.nvim.fs.open.ask_program")(address, open, warn, { own = own() })
end

return M
