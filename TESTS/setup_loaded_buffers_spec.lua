-- TESTS/setup_loaded_buffers_spec.lua -- what setup() gives a markdown buffer that is already open:
-- TableView maps/commands and fold options, on the same conditions as the FileType handlers; what wins
-- over the FileType event (modeline, diff mode, the user's later change) is not overwritten.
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

  -- A second setup() leaves alone what the user changed since the first one, shown or hidden.
  fresh()
  local changed = open("markdown", true)
  setup({})
  vim.opt_local.foldlevel = 1
  setup({})
  eq(vim.wo.foldlevel, 1, "a second setup() keeps the user's foldlevel")
  vim.opt_local.foldmethod = "marker"
  api.nvim_set_current_buf(start_buf)
  setup({})
  api.nvim_set_current_buf(changed)
  eq(vim.wo.foldmethod, "marker", "also of a buffer that is hidden at the second setup()")

  -- Diff mode sets its own fold method after the FileType event.
  fresh()
  open("markdown", true)
  vim.cmd("diffthis")
  setup({})
  eq(vim.wo.foldmethod, "diff", "diff mode keeps its folds")
  vim.cmd("diffoff")

  -- A hidden buffer that has another filetype when a window shows it.
  fresh()
  local retyped = open("markdown", false)
  setup({})
  api.nvim_set_option_value("filetype", "text", { buf = retyped })
  api.nvim_set_current_buf(retyped)
  eq(vim.wo.foldmethod, "manual", "no fold options for a buffer that is no markdown any more")

  -- The options stay with the buffer: the next one in the same window does not get them.
  fresh()
  open("markdown", true)
  setup({})
  api.nvim_set_current_buf(open("text", false))
  eq(vim.wo.foldmethod, "manual", "another buffer in the window has its own fold options")

  -- A modeline wins over the FileType handler, so it wins here, option by option.
  fresh()
  local file = vim.fn.tempname() .. ".md"
  vim.fn.writefile({ "# a", "", "<!-- vim: set ft=markdown foldmethod=marker: -->" }, file)
  local modeline = vim.o.modeline
  vim.o.modeline = true
  -- `:edit` would take over an empty buffer without a name
  api.nvim_buf_set_lines(open("text", true), 0, -1, false, { "text" })
  vim.cmd.edit(vim.fn.fnameescape(file))
  local with_modeline = api.nvim_get_current_buf()
  made[#made + 1] = with_modeline
  setup({})
  eq(vim.wo.foldmethod, "marker", "the modeline's foldmethod stays in an open window")
  eq(vim.wo.foldlevel, 99, "what the modeline does not name is set")
  api.nvim_set_current_buf(start_buf)
  api.nvim_buf_delete(with_modeline, { force = true })
  local loaded = vim.fn.bufadd(file)
  made[#made + 1] = loaded
  vim.fn.bufload(loaded)
  vim.bo[loaded].filetype = "markdown"
  setup({})
  vim.cmd.edit(vim.fn.fnameescape(file))
  eq(vim.wo.foldmethod, "marker", "and when a window shows the hidden buffer")
  vim.o.modeline = modeline

  fresh()
  config.setup({})
end
