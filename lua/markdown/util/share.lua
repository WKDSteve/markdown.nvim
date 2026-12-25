---@module 'markdown.util.share'
--- Links that lead to another computer.
---
--- On Windows one look at `//server/share/x` connects to that computer, and the account signs in there. The text of a
--- document must not be able to do that. A path from a document goes through `foreign` before anything looks at it:
---
---   * the computer the document is on, and the one of the working directory, are the user's own (a project on a network
---     drive or in `//wsl.localhost`): nothing is asked there;
---   * every other one is left alone by whatever runs by itself (preview, check, search, rename);
---   * a key that opens the link asks first (`ask`). The answer is handed on as `yes`: the name of the computer the user agreed
---     to, or the path when the name is not clear. Every later step takes it, so nobody asks twice.
---
--- Elsewhere a path with two slashes in front is an ordinary one, and nothing here is on another computer.

local M = {}

local ok_lib, lib_foreign_host = pcall(require, "lib.nvim.fs.foreign_host")

---@param p string
---@return string
local function slashes(p) return (p:gsub("\\", "/")) end

---The computer in a path, for a lib.nvim without `fs.foreign_host`. Coarser: whatever is no plain name is unclear.
---@param p string
---@return string|nil
local function name_in(p)
  p = slashes(p):gsub("^/%?%?/", "//?/")
  local host, rest = p:match("^//+([^/]+)(.*)$")
  if not host then return nil end
  if host == ".." or (rest .. "/"):find("/../", 1, true) then return "" end
  if host == "?" or host == "." then return not rest:match("^/%a:/") and "" or nil end
  return host:lower()
end

---@return boolean
function M.is_windows() return require("markdown.util.platform").os() == "windows" end

---The computer a path is on; nil for this one, `""` when the text does not name it clearly.
---@param p string|nil
---@return string|nil
function M.host(p)
  if type(p) ~= "string" or not p:find("^[/\\][/\\?]") or not M.is_windows() then return nil end
  if ok_lib then return lib_foreign_host(p) end
  return name_in(p)
end

---The computer `p` is on when it is not one of the user's own.
---@param p string|nil  A path with `.`, `..` and its variables resolved
---@param dir? string  The folder of the document; default: that of the current buffer
---@param yes? string  What the user agreed to
---@return string|nil host  `""`: another one, but not clearly named
function M.foreign(p, dir, yes)
  local host = M.host(p)
  if not host then return nil end
  if host == "" then
    if
      yes and slashes(yes) == slashes(p --[[@as string]])
    then
      return nil
    end
    return host
  end
  if yes == host then return nil end
  if host == M.host(dir or vim.fn.expand("%:p:h")) then return nil end
  if host == M.host((vim.uv or vim.loop).cwd()) then return nil end
  return host
end

---`uv.fs_stat`, but a path on another computer is not looked at: nil, as if nothing were there.
---@param p string|nil
---@param dir? string
---@param yes? string
---@return uv.fs_stat.result|nil
function M.stat(p, dir, yes)
  if not p or M.foreign(p, dir, yes) then return nil end
  return (vim.uv or vim.loop).fs_stat(p)
end

---Call `go`: at once for a path on one of the user's own computers, after a yes for one on another. Nothing has looked
---at the path before the answer; no answer and <Esc> are a no.
---@generic T
---@param p string
---@param yes string|nil  What the user agreed to before
---@param go fun(yes: string|nil): T
---@return T|nil ok  What `go` returned; nil while the question is open; false when nobody can be asked
function M.ask(p, yes, go)
  local host = M.foreign(p, nil, yes)
  if not host then return go(yes) end
  local shown = vim.fn.strtrans(p)
  local ok_dialog, dialog = pcall(require, "lib.nvim.ui.dialog")
  if #vim.api.nvim_list_uis() == 0 or not (ok_dialog and dialog.yesno) then
    local notify = require("markdown.util.notify").create("[markdown.open]")
    notify.warn("not opened, it is on another computer and nobody can be asked: " .. shown)
    return false
  end
  local name = host ~= "" and vim.fn.strtrans(host) or "(its name is not clear)"
  dialog.yesno(
    ("This link leads to another computer: %s\n%s\nConnect to it?"):format(name, shown),
    "connect",
    function(answer)
      if answer == true then go(host ~= "" and host or p) end
    end,
    { unprompted = true, kind = "warn", title = "Another computer" }
  )
  return nil
end

return M
