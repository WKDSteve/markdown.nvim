---@module 'markdown.util.ask_program'
--- Asks before the system's handler runs a program that is named by the text of a buffer
--- (`lib.nvim.fs.open.ask_program`). Without that module nothing is asked about a path.
---
--- An address of any scheme but http, https and mailto (`url:`, `ms-settings:`, `vscode:`, ...) goes to whatever program
--- the system has for it. lib.nvim passes those through; they are asked about here, in the words lib.nvim has for a
--- target nobody can judge.

local M = {}

---@param path string  A path as it is on disk, or an address: that goes to `address`
---@param open fun(): boolean
---@param yes? string  What the user agreed to when asked about another computer (`markdown.util.share`). lib.nvim gets it
---  as `host_asked`, for a question of its own about the computer: it is answered then.
---@return boolean|nil ok  what `open` returned; nil while the question is open; false when nobody can be asked
function M.before(path, open, yes)
  if M.has_scheme(path) then return M.address(path, open) end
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

---Whether a text is an address of any scheme and no path; one letter in front of the colon is a drive.
---@param text string
---@return boolean
function M.has_scheme(text) return text:find("^%a[%w+.-]+:") ~= nil end

---A web or mail address, which is opened without a word. Only as it is written in full: with anything in front
---(`url:https://x`, a blank) it is up to the system what it takes it for.
---@param address string
---@return boolean
local function is_web(address)
  local lower = address:lower()
  return lower:find("^https?://") ~= nil or lower:find("^mailto:") ~= nil
end

---Ask about an address whose scheme decides what is started. Question, label and title are those of lib.nvim's
---`ask_program` for an unclear target.
---@param address string
---@param open fun(): boolean
---@return nil|false ok  nil while the question is open; false when nobody can be asked
local function ask_unclear(address, open)
  if address:find("%c") then return refuse("contains a control character", address) end
  local shown = vim.fn.strtrans(address)
  local ok_dialog, dialog = pcall(require, "lib.nvim.ui.dialog")
  if #vim.api.nvim_list_uis() == 0 or not (ok_dialog and dialog.yesno) then
    local notify = require("markdown.util.notify").create("[markdown.open]")
    notify.warn("not started, nobody can be asked: " .. shown)
    return false
  end
  dialog.yesno(
    ("It is not clear what this names, it may be a program:\n%s\nOpen it?"):format(shown),
    "open it",
    function(answer)
      if answer == true then open() end
    end,
    { unprompted = true, kind = "warn", title = "Start a program" }
  )
  return nil
end

---The computers the user works on: those of the document and of the working directory.
---@return string[]
local function own() return { vim.fn.expand("%:p:h"), (vim.uv or vim.loop).cwd() or "" } end

---Call `open` for an address from a document. A `file:` address may name another computer or a program: the user is
---asked about the computer first, then about the program. A web or mail address is opened at once, one of any other
---scheme after a question.
---@param address string
---@param open fun(): boolean
---@param computer_only? boolean  `open` only wants to know about the computer
---@return boolean|nil ok  as for `before`; false also for an address that is refused
function M.address(address, open, computer_only)
  if is_web(address) then return open() end
  local ok, is_program = pcall(require, "lib.nvim.fs.open.is_program")
  local known, uri = pcall(require, "lib.nvim.uri")
  if not (ok and type(is_program.link) == "function" and known and uri.as_file) then
    -- this lib.nvim would open one without a word
    if not address:lower():find("file:", 1, true) then return ask_unclear(address, open) end
    return refuse("cannot be checked, lib.nvim is too old", address)
  end
  if not uri.as_file(address) then return ask_unclear(address, open) end
  local why = is_program.link(address)
  if why == "contains a control character" then return refuse(why, address) end
  -- the address itself: as a path (`//server/x`) it would be an ordinary one outside Windows
  local warn = require("markdown.util.notify").create("[markdown.open]").warn
  return require("lib.nvim.fs.open.ask_program")(
    address,
    open,
    warn,
    { own = own(), computer_only = computer_only }
  )
end

---Whether a link target is a `file:` address. No with a lib.nvim that cannot ask about one: it is a name like any other
---then, and no file has it.
---@param target string
---@return boolean
function M.is_address(target)
  local ok, uri = pcall(require, "lib.nvim.uri")
  if not (ok and uri.as_file and pcall(require, "lib.nvim.fs.foreign_host")) then return false end
  return uri.as_file(target) ~= nil
end

---Call `go` with the path a `file:` address names, for a key that opens a path: after the question about the computer.
---Whether it is a program is asked by what opens the path (`before`).
---@param address string
---@param go fun(path: string, yes?: string): boolean|nil  `yes`: as for `markdown.util.share`
---@return boolean|nil ok  as for `address`
function M.to_path(address, go)
  local share, path = require("markdown.util.share"), require("markdown.util.path")
  if
    not share.is_windows()
    and require("lib.nvim.fs.open.is_program").link(address) == "names another computer"
  then
    return refuse("names another computer, and there is no path to one on this system", address)
  end
  return M.address(address, function()
    -- the answer was about this one; a path that turns out to be on another is asked about by whoever opens it
    local asked = require("lib.nvim.fs.foreign_host")(address)
    local file = path.from_address(address, asked)
    if not file then return refuse("names no file", address) end
    local host = share.host(file)
    if host == nil or host ~= asked then return go(file) end
    return go(file, host ~= "" and host or file)
  end, true)
end

return M
