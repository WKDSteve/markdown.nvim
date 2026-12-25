---@module 'markdown.util.follow'
---@brief Where the lines of a list are by the time one of them is chosen.
---@description
--- A picker stays open while the text is edited, by hand or by a formatter. The line number an entry was listed with
--- then belongs to another line. Each line of a loaded buffer is held (`lib.nvim.buffer.hold`) until the list ends.

local api = vim.api

local M = {}

---@class Mkdn.FollowPlace
---@field lnum integer  1-based
---@field bufnr? integer  The buffer the line was read from
---@field file? string  Or the file on disk: followed when a buffer shows it as it is there

---@class Mkdn.Follow
---@field finish fun(item?: any): integer|nil  Ends the watch over all lines: the line of `item` by now, nil when it is gone.

---@param path string
---@return string
local function key(path) return vim.fs.normalize(vim.fn.fnamemodify(path, ":p")) end

---The loaded buffers whose text is the one on disk, by path.
---@return table<string, integer>
local function buffers_as_on_disk()
  local out = {}
  for _, buf in ipairs(api.nvim_list_bufs()) do
    local name = api.nvim_buf_is_loaded(buf)
        and not vim.bo[buf].modified
        and api.nvim_buf_get_name(buf)
      or ""
    if name ~= "" and vim.bo[buf].buftype == "" then out[key(name)] = buf end
  end
  return out
end

---Follow the lines of `items` until `finish` is called: on every way out, also when nothing was chosen.
---@generic T
---@param items T[]
---@param place_of fun(item: T): Mkdn.FollowPlace
---@return Mkdn.Follow
function M.lines(items, place_of)
  -- without it (an older lib.nvim) the numbers stay as they were listed; `:checkhealth markdown` says so
  local has_hold, hold = pcall(require, "lib.nvim.buffer.hold")
  local held, on_disk = {}, nil
  for _, item in ipairs(has_hold and items or {}) do
    local place = place_of(item)
    local bufnr = place.bufnr
    if not bufnr and place.file then
      on_disk = on_disk or buffers_as_on_disk()
      bufnr = on_disk[key(place.file)]
    end
    if bufnr and place.lnum <= api.nvim_buf_line_count(bufnr) then
      held[item] = { bufnr = bufnr, release = hold(bufnr, { place.lnum - 1, 0 }) }
    end
  end

  return {
    finish = function(item)
      local line
      if item ~= nil then
        local place, mine = place_of(item), held[item]
        line = place.lnum
        -- a file whose buffer was unloaded is read from disk again
        if mine and (place.bufnr or api.nvim_buf_is_loaded(mine.bufnr)) then
          local at = mine.release()
          line = at and at[1] + 1
        end
      end
      for _, one in pairs(held) do
        one.release()
      end
      held = {}
      return line
    end,
  }
end

---Open the file of a chosen line in the current window. One that is there already, with changes, stays as it is:
---`:edit` would refuse (E37).
---@param path string
function M.open(path)
  local shown = api.nvim_buf_get_name(0)
  if vim.bo.modified and shown ~= "" and key(shown) == key(path) then return end
  require("lib.nvim.buffer.open_literal")(path)
end

---The message for a chosen line that is gone.
---@param what string  What was chosen
function M.say_gone(what)
  require("markdown.util.notify")
    .create("[markdown.open]")
    .warn("Not opened, its line was deleted or replaced while the list was open: " .. what)
end

return M
