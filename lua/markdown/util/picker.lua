---@module 'markdown.util.picker'
--- Thin selection abstraction. Default backend is ui.nvim's float chooser
--- (ui.kit.select); falls back to vim.ui.select when ui.nvim is
--- unavailable or another backend is requested. The backend name "hover_select"
--- is kept for config compatibility. "telescope" and "fzf" are soft
--- dependencies, opened through `lib.nvim.pick`: each falls back to
--- vim.ui.select with a warning when the corresponding plugin isn't installed.
local notify = require("markdown.util.notify").create("[markdown.util.picker]")

local M = {}

-- `Mkdn.PickerOpts` is declared in `markdown.@types`.

--- Fallback used when a requested backend's plugin is unavailable.
---@generic T
---@param items T[]
---@param opts Mkdn.PickerOpts
---@param format fun(item: T): string
---@param on_choose fun(item: T)
---@param on_cancel fun()
local function select_builtin(items, opts, format, on_choose, on_cancel)
  vim.ui.select(items, {
    prompt = opts.prompt or "Select",
    format_item = format,
  }, function(choice)
    if choice ~= nil then
      on_choose(choice)
    else
      on_cancel()
    end
  end)
end

local function select_hover(items, opts, format, on_choose, on_cancel)
  local ok, kit = pcall(require, "ui.kit")
  if ok and kit and type(kit.select) == "function" then
    local labels = {}
    for i, it in ipairs(items) do
      labels[i] = format(it)
    end
    kit.select({
      items = labels,
      title = opts.prompt or "Select",
      relative = "editor",
      on_select = function(_label, idx)
        local chosen = items[idx]
        if chosen then on_choose(chosen) end
      end,
      on_cancel = on_cancel,
    })
    return true
  end
  return false
end

--- The backends of other plugins: the engine to ask lib.nvim.pick for, and what to require to know whether the
--- plugin is there at all.
---@type table<string, { engine: Lib.Pick.Engine, module: string }>
local PLUGINS = {
  telescope = { engine = "telescope", module = "telescope.pickers" },
  fzf = { engine = "fzf-lua", module = "fzf-lua" },
}

---@type boolean The message about an old lib.nvim was shown.
local told = false

--- The backends of other plugins, through `lib.nvim.pick`: that very engine or none.
---@param backend string
---@return boolean taken  false: the caller asks vim.ui.select
local function select_engine(backend, items, opts, format, on_choose, on_cancel)
  local plugin = PLUGINS[backend]
  local has_pick, pick = pcall(require, "lib.nvim.pick")
  local by_name = has_pick and type(pick.serves) == "function"
  if not by_name and pcall(require, plugin.module) then
    if not told then
      told = true
      notify.warn(
        string.format(
          "picker backend %q needs lib.nvim.pick.serves, update lib.nvim (until then: vim.ui.select)",
          backend
        )
      )
    end
    return false
  end
  if not (by_name and pick.serves(plugin.engine)) then
    notify.warn(
      string.format("picker backend %q not available, falling back to vim.ui.select", backend)
    )
    return false
  end

  local handle, reason = pick.list({
    engine = plugin.engine,
    title = opts.prompt or "Select",
    items = items,
    format = function(item) return { { format(item) } } end,
    marks = false,
    on_select = function(item) on_choose(item) end,
    on_cancel = on_cancel,
  })
  if not handle then
    notify.error("the picker did not open: " .. tostring(reason))
    on_cancel()
  end
  return true
end

--- Present `items` and invoke `on_choose` with the picked item, or `opts.on_cancel` when none was picked.
---@generic T
---@param items T[]
---@param opts Mkdn.PickerOpts
---@param on_choose fun(item: T)
function M.select(items, opts, on_choose)
  opts = opts or {}
  if not items or #items == 0 then return end

  local format = opts.format or tostring
  local backend = opts.backend or "hover_select"
  local on_cancel = opts.on_cancel or function() end

  if backend == "hover_select" then
    if select_hover(items, opts, format, on_choose, on_cancel) then return end
    -- lib.nvim missing → fall through to vim.ui.select
  elseif PLUGINS[backend] then
    if select_engine(backend, items, opts, format, on_choose, on_cancel) then return end
  elseif backend ~= "select" then
    notify.warn(string.format("unknown picker backend %q, falling back to vim.ui.select", backend))
  end

  select_builtin(items, opts, format, on_choose, on_cancel)
end

return M
