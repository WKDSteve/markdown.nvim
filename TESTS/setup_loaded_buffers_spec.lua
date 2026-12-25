-- TESTS/setup_loaded_buffers_spec.lua -- what setup() gives a markdown buffer that is already open:
-- TableView maps/commands and fold options, on the same conditions as the FileType handlers.
---@diagnostic disable: missing-fields

return function(H)
  local eq = H.eq
  local api = vim.api

  local config = require("markdown.config")
  local autocmds = require("markdown.bindings.autocmds")

  local start_buf = api.nvim_get_current_buf()
  local made = {}

  local function setup(opts)
    config.setup(opts or {})
    autocmds.setup(config.get())
  end

  --- A loaded buffer of filetype `ft`, its FileType event past, shown in the current window or not.
  local function open(ft, shown)
    local buf = api.nvim_create_buf(true, false)
    made[#made + 1] = buf
    api.nvim_set_option_value("filetype", ft, { buf = buf })
    if shown then
      api.nvim_set_current_buf(buf)
      vim.wo.foldmethod = "manual"
    end
    return buf
  end

  local function has_command(buf, name) return api.nvim_buf_get_commands(buf, {})[name] ~= nil end

  local function has_map(buf, pattern)
    for _, map in ipairs(api.nvim_buf_get_keymap(buf, "n")) do
      if (map.rhs or ""):find(pattern) then return true end
    end
    return false
  end

  local function fresh()
    api.nvim_set_current_buf(start_buf)
    vim.wo.foldmethod = "manual"
    for _, buf in ipairs(made) do
      if api.nvim_buf_is_valid(buf) then api.nvim_buf_delete(buf, { force = true }) end
    end
    made = {}
    pcall(api.nvim_del_augroup_by_name, "MarkdownNvimFileType")
  end

  -- Defaults: a shown and a hidden markdown buffer, and one of another filetype.
  fresh()
  local hidden = open("markdown", false)
  local other = open("lua", false)
  local shown = open("markdown", true)
  setup({})
  eq(has_command(shown, "TableViewToggle"), true, "TableView commands on an open buffer")
  eq(has_command(hidden, "TableViewToggle"), true, "also on a hidden one")
  eq(has_map(shown, "TableView"), true, "TableView maps on an open buffer")
  eq(has_command(other, "TableViewToggle"), false, "none on another filetype")
  eq(vim.wo.foldmethod, "expr", "fold options in the window that shows it")
  api.nvim_set_current_buf(hidden)
  eq(vim.wo.foldmethod, "expr", "fold options when a hidden buffer gets a window")

  -- Features off: nothing.
  fresh()
  local off = open("markdown", true)
  setup({ features = { disable = { "tableview", "fold" } } })
  eq(has_command(off, "TableViewToggle"), false, "tableview off: no commands")
  eq(has_map(off, "TableView"), false, "tableview off: no maps")
  eq(vim.wo.foldmethod, "manual", "fold off: fold options untouched")

  -- enable_autocmds = false: TableView stays (its FileType handler is not gated), fold does not.
  fresh()
  local quiet = open("markdown", true)
  setup({ enable_autocmds = false })
  eq(has_command(quiet, "TableViewToggle"), true, "enable_autocmds = false keeps TableView")
  eq(vim.wo.foldmethod, "manual", "enable_autocmds = false: no fold options")

  -- A second setup() without the fold feature takes back what a hidden buffer was still owed.
  fresh()
  local later = open("markdown", false)
  setup({})
  setup({ features = { disable = { "fold" } } })
  api.nvim_set_current_buf(later)
  eq(vim.wo.foldmethod, "manual", "no pending fold options after fold was switched off")

  fresh()
  config.setup({})
end
