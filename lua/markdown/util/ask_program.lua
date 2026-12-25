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

---Whether `ask_program` asks about another computer. One that does takes `opts`; an older one ignores them without a
---word, and opens an address at once.
---@param ask_program any
---@return boolean
local function asks_about_computers(ask_program)
  return type(ask_program) == "function" and (debug.getinfo(ask_program, "u").nparams or 0) >= 4
end

---Call `open` for an address from a document. A `file:` address may name another computer or a program: the user is
---asked about the computer first, then about the program. Everything else is opened at once.
---@param address string
---@param open fun(): boolean
---@return boolean|nil ok  as for `before`; false also for an address that is refused
function M.address(address, open)
  local ok, is_program = pcall(require, "lib.nvim.fs.open.is_program")
  if not (ok and type(is_program.link) == "function") then
    if not address:lower():find("file:", 1, true) then return open() end
    return refuse("cannot be checked, lib.nvim is too old", address)
  end
  local why = is_program.link(address)
  if not why then return open() end

  local uri = require("lib.nvim.uri")
  local known, path = pcall(uri.to_fname, address)

  ---@return boolean|nil
  local function program()
    -- what follows a `#` or `?` may be part of the name
    local whole = address:gsub("#", "%%23"):gsub("?", "%%3F")
    for _, name in ipairs({ path, uri.to_fname(whole) }) do
      if is_program.path(name) then return M.before(name, open, name) end
    end
    if why == "names a program" then return refuse(why, address) end
    return open()
  end

  if not known then return refuse(why, address) end
  if why == "names a program" then return program() end
  if why ~= "names another computer" then return refuse(why, address) end

  local share = require("markdown.util.share")
  if share.host(path) and not share.foreign(path) then return program() end
  local found, ask_program = pcall(require, "lib.nvim.fs.open.ask_program")
  if not (found and asks_about_computers(ask_program)) then
    return refuse(why .. ", and this lib.nvim cannot ask about it", address)
  end
  -- the address itself: as a path (`//server/x`) it would be an ordinary one outside Windows
  local warn = require("markdown.util.notify").create("[markdown.open]").warn
  return ask_program(address, program, warn, { own = {} })
end

return M
