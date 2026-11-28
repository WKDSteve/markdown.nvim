-- TESTS/hr_completion_guard_spec.lua -- core.hr_completion_guard: no completion menu on a `---` line.
--   * `is_break` knows the thematic breaks (`---`, `***`, `___`, spaced, indented up to 3) and
--     nothing else (`--`, a list item, a 4-space indent, mixed markers, text after it).
--   * Typing `---` in Insert mode sets `vim.b.completion = false` and closes an open blink.cmp /
--     nvim-cmp menu; typing on, moving off the line or leaving Insert mode gives the buffer its old
--     value back.
--   * A menu that opens anyway (`User BlinkCmpMenuOpen`) is closed while the guard holds the line.
--   * `<C-e>` is never fed blind: without a popup menu it would copy the character below.
--   * The guard is installed through the FileType dispatcher and drops out with its feature.
--
-- Insert mode is driven by `nvim_feedkeys(..., "xt")`, which ends Insert mode by itself once the
-- keys are used up; the state in between is read by a probe key (`<F12>`, an insert mapping) that
-- takes a snapshot wherever it appears in the keys. Neovim fires `TextChangedI` and `CursorMovedI`
-- only once no typeahead is pending, so with the keys fed in one go they never come; `<F10>` fires
-- both, standing for the moment a typist pauses. `InsertCharPre` comes on every typed key anyway.

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local guard = require("markdown.core.hr_completion_guard")
  local config = require("markdown.config")
  local autocmds = require("markdown.bindings.autocmds")

  ---@class HrGuardSnap
  ---@field completion any  # vim.b.completion, "nil" when unset
  ---@field active boolean
  ---@field line string

  ---@type HrGuardSnap[]
  local snaps = {}
  local function flag(buf)
    local v = vim.b[buf].completion
    if v == nil then return "nil" end
    return v
  end
  vim.keymap.set("i", "<F12>", function()
    local buf = api.nvim_get_current_buf()
    snaps[#snaps + 1] =
      { completion = flag(buf), active = guard.active(buf), line = api.nvim_get_current_line() }
  end)

  vim.keymap.set("i", "<F10>", function()
    local buf = api.nvim_get_current_buf()
    api.nvim_exec_autocmds("TextChangedI", { buffer = buf, modeline = false })
    api.nvim_exec_autocmds("CursorMovedI", { buffer = buf, modeline = false })
  end)

  ---Type `keys` (Normal mode first), Insert mode ends afterwards; answer the probe snapshots.
  ---@param keys string
  ---@return HrGuardSnap[]
  local function run(keys)
    snaps = {}
    api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
    return snaps
  end

  -- Engine doubles: count what the guard asks them to do.
  local calls = { hide = 0, close = 0 }
  local real_blink, real_cmp = package.loaded["blink.cmp"], package.loaded["cmp"]
  package.loaded["blink.cmp"] = { hide = function() calls.hide = calls.hide + 1 end }
  package.loaded["cmp"] = {
    visible = function() return true end,
    close = function() calls.close = calls.close + 1 end,
  }

  local function buffer(lines)
    local buf = H.scratch("markdown")
    api.nvim_buf_set_lines(buf, 0, -1, false, lines or { "" })
    api.nvim_win_set_cursor(0, { 1, 0 })
    guard.attach(buf)
    return buf
  end

  -- is_break ------------------------------------------------------------------
  for _, line in ipairs({
    "---",
    "***",
    "___",
    "-----",
    "- - -",
    " ---",
    "   ***",
    "---  ",
    "_ _ _",
  }) do
    ok(guard.is_break(line), "a thematic break: " .. line)
  end
  for _, line in ipairs({
    "",
    "-",
    "--",
    "- ",
    "- item",
    "    ---",
    "--*",
    "--- x",
    "-- -x",
    "text",
  }) do
    ok(not guard.is_break(line), "not a thematic break: " .. line)
  end

  -- Typing `---` holds the flag and closes the menus -----------------------------
  do
    local buf = buffer()
    calls.hide, calls.close = 0, 0
    local s = run("i--<F12>-<F12><F10>x<F12><BS><F10><F12>")
    eq(#s, 4, "four probes")
    eq(s[1].completion, "nil", "`--` is not a break yet, completion untouched")
    ok(not s[1].active, "guard idle on `--`")
    eq(s[2].line, "---", "the line holds the break")
    eq(s[2].completion, false, "`---` turns completion off already on InsertCharPre")
    ok(s[2].active, "guard active on `---`")
    eq(s[3].completion, "nil", "typing on (`---x`) gives completion back")
    ok(not s[3].active, "guard released on `---x`")
    eq(s[4].completion, false, "back to `---` holds it again")
    ok(calls.hide > 0, "an open blink menu is hidden")
    ok(calls.close > 0, "an open nvim-cmp menu is closed")
    eq(flag(buf), "nil", "InsertLeave gives the flag back")
    ok(not guard.active(buf), "guard released on InsertLeave")
  end

  -- <CR> after `---` ends the line ---------------------------------------------
  do
    local buf = buffer()
    local s = run("i---<CR><F10><F12>next")
    eq(
      table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "|"),
      "---|next",
      "<CR> starts a new line"
    )
    eq(s[1].completion, "nil", "the empty line below the break is not held")
  end

  -- A value of the buffer's own survives -------------------------------------------
  do
    local zero_active = false
    local buf = buffer()
    vim.b[buf].completion = true
    vim.keymap.set("i", "<F9>", function() zero_active = guard.active(0) end, { buffer = buf })
    local s = run("i***<F9><F12>")
    ok(zero_active, "active(0) means the current buffer")
    eq(s[1].completion, false, "held while on the break")
    eq(vim.b[buf].completion, true, "the buffer's own `true` comes back")
    vim.b[buf].completion = nil
  end

  -- Moving off the break line releases ------------------------------------------
  do
    buffer({ "", "below" })
    local s = run("i___<F12><Down><F10><F12>")
    eq(s[1].completion, false, "held on `___`")
    eq(s[2].completion, "nil", "CursorMovedI onto another line releases")
  end

  -- A menu that opens anyway is closed ----------------------------------------------
  do
    local buf = buffer()
    local hidden_on, hidden_off
    vim.keymap.set("i", "<F11>", function()
      calls.hide = 0
      api.nvim_exec_autocmds("User", { pattern = "BlinkCmpMenuOpen", modeline = false })
      hidden_on = calls.hide
    end, { buffer = buf })
    run("i---<F11>")
    ok(hidden_on > 0, "BlinkCmpMenuOpen on a guarded line hides the menu")
    calls.hide = 0
    api.nvim_exec_autocmds("User", { pattern = "BlinkCmpMenuOpen", modeline = false })
    hidden_off = calls.hide
    eq(hidden_off, 0, "off a guarded line the menu is left alone")
  end

  -- <C-e> only with a visible popup menu -------------------------------------------
  do
    local buf = buffer({ "", "XYZ" })
    run("i---")
    eq(api.nvim_buf_get_lines(buf, 0, 1, false)[1], "---", "no blind <C-e> copied the char below")
  end

  -- Wiring: FileType dispatcher, feature gate ------------------------------------
  do
    config.setup({})
    autocmds.setup(config.get())
    local buf = H.scratch("markdown")
    ok(guard.is_attached(buf), "a markdown buffer gets the guard by default")
    ok(guard.is_attached(0), "0 means the current buffer")
    local lua_buf = H.scratch("lua")
    ok(not guard.is_attached(lua_buf), "a lua buffer does not")

    config.setup({ features = { disable = { "hr_completion_guard" } } })
    autocmds.setup(config.get())
    local off = H.scratch("markdown")
    ok(not guard.is_attached(off), "disabled feature: no guard on a new markdown buffer")

    guard.detach(buf)
    ok(not guard.is_attached(buf), "detach removes it")
    config.setup({})
    autocmds.setup(config.get())
  end

  pcall(vim.keymap.del, "i", "<F12>")
  pcall(vim.keymap.del, "i", "<F10>")
  package.loaded["blink.cmp"], package.loaded["cmp"] = real_blink, real_cmp
end
