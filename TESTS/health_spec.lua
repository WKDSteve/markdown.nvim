-- TESTS/health_spec.lua — `:checkhealth markdown` (lua/markdown/health.lua).
--
-- Drives M.check() with vim.health replaced by a recorder, asserting on what
-- was reported rather than a return value the function doesn't have (health
-- reporters are all side effect).

return function(H)
  local eq, ok = H.eq, H.ok

  ---@return table report
  ---@return table recorder
  local function recorder()
    local report = { ok = {}, info = {}, warn = {}, error = {}, start = {} }
    return report,
      {
        start = function(name) report.start[#report.start + 1] = name end,
        ok = function(msg) report.ok[#report.ok + 1] = msg end,
        info = function(msg) report.info[#report.info + 1] = msg end,
        warn = function(msg) report.warn[#report.warn + 1] = msg end,
        error = function(msg) report.error[#report.error + 1] = msg end,
      }
  end

  ---@param list string[]
  ---@param needle string
  ---@return boolean
  local function says(list, needle)
    for _, msg in ipairs(list) do
      if tostring(msg):find(needle, 1, true) then return true end
    end
    return false
  end

  ---@return table report
  local function checkhealth()
    local report, rec = recorder()
    local original = vim.health
    vim.health = rec
    local run_ok, err = pcall(require("markdown.health").check)
    vim.health = original
    if not run_ok then error(err, 0) end
    return report
  end

  require("markdown.config").setup({})

  -- ── A healthy checkout reports the plugin name and no errors. ──
  local report = checkhealth()
  eq(report.start[1], "markdown.nvim", "the report opens with the plugin name")
  eq(#report.error, 0, "a healthy checkout (lib.nvim present) reports no errors")
  ok(says(report.ok, "lib.nvim detected"), "lib.nvim is reported as present")
  ok(says(report.info, "links sanitize_on_save"), "config sanity is reported")
  ok(says(report.info, "fenced_scope"), "fenced_scope status is reported")

  -- links.picker and list.picker: a bad value warns, a good one is informational only.
  for _, section in ipairs({ "links", "list" }) do
    local name = section .. ".picker"
    -- "auto" is a value of table.list.picker only
    for _, picker in ipairs({ "bogus", "auto" }) do
      require("markdown.config").setup({ [section] = { picker = picker } })
      report = checkhealth()
      ok(says(report.warn, name .. ' is "' .. picker), name .. ": warned about " .. picker)
      eq(#report.warn, 1, name .. ": and about nothing else")
    end

    for _, picker in ipairs({ "hover_select", "select", "telescope", "fzf" }) do
      require("markdown.config").setup({ [section] = { picker = picker } })
      report = checkhealth()
      ok(says(report.info, section .. " picker: " .. picker), name .. ": " .. picker .. " is valid")
      ok(not says(report.warn, name .. " is"), name .. ": " .. picker .. " is not warned about")
    end
    require("markdown.config").setup({ [section] = { picker = "select" } })
    report = checkhealth()
    eq(#report.warn, 0, name .. ": a valid value, no warning at all")

    -- telescope and fzf are opened by lib.nvim.pick, an older lib.nvim cannot
    local pick = require("lib.nvim.pick")
    local serves = pick.serves
    for _, picker in ipairs({ "telescope", "fzf", "select" }) do
      require("markdown.config").setup({ [section] = { picker = picker } })
      pick.serves = nil
      local old = says(checkhealth().warn, "lib.nvim.pick.serves not found: " .. name)
      eq(old, picker ~= "select", name .. " " .. picker .. ": a lib.nvim without pick.serves")
      pick.serves = function() return true end
      ok(
        not says(checkhealth().warn, "lib.nvim.pick.serves"),
        name .. " " .. picker .. ": and one that has it"
      )
    end
    pick.serves = serves
  end
  require("markdown.config").setup({})

  -- the lines of a list are held by lib.nvim.buffer.hold, an older lib.nvim lacks it
  do
    local name = "lib.nvim.buffer.hold"
    local hold, preload = package.loaded[name], package.preload[name]
    ok(not says(checkhealth().warn, name), "a lib.nvim with buffer.hold")
    package.loaded[name] = nil
    package.preload[name] = function() error("synthetic: not there") end
    ok(says(checkhealth().warn, name .. " not found"), "a lib.nvim without buffer.hold")
    package.loaded[name], package.preload[name] = hold, preload
  end

  -- fenced_scope disabled is reported distinctly from enabled.
  require("markdown.config").setup({ fenced_scope = { enable = false } })
  report = checkhealth()
  ok(says(report.info, "fenced_scope: disabled"), "fenced_scope.enable=false is reported")

  -- fenced_scope provider='color_my_ascii' explicitly requested but
  -- unavailable warns (rather than silently using the fallback) — simulated
  -- at the require seam since color_my_ascii may or may not be on the rtp.
  do
    local saved = package.loaded["color_my_ascii"]
    package.loaded["color_my_ascii"] = nil
    package.preload["color_my_ascii"] = function() error("synthetic: not installed") end
    require("markdown.config").setup({ fenced_scope = { provider = "color_my_ascii" } })
    report = checkhealth()
    package.preload["color_my_ascii"] = nil
    package.loaded["color_my_ascii"] = saved
    ok(
      says(report.warn, "fenced_scope provider 'color_my_ascii' requested but"),
      "an explicitly requested but unavailable color_my_ascii provider warns"
    )
  end

  require("markdown.config").setup({})

  -- nvim-web-devicons (the icon of a rendered code label) is optional: one line in both states.
  do
    local name = "nvim-web-devicons"
    local loaded, preload = package.loaded[name], package.preload[name]
    package.loaded[name] = {}
    report = checkhealth()
    ok(says(report.ok, name .. " found"), "an installed nvim-web-devicons is reported")
    package.loaded[name] = nil
    package.preload[name] = function() error("synthetic: not installed") end
    report = checkhealth()
    package.loaded[name], package.preload[name] = loaded, preload
    ok(says(report.info, name .. " not installed"), "a missing nvim-web-devicons is named as info")
    ok(not says(report.warn, name), "and is no warning")
  end

  -- ── Regression: a missing lib.nvim used to crash the whole report. ──
  -- health.lua reported "lib.nvim not found" via `error_(...)` and then, a
  -- few lines later, unconditionally re-required the exact same module to
  -- hand the report off to it — raising and aborting the report right after
  -- the warning that was supposed to explain why. Simulated at the require
  -- seam (composer is a real sibling checkout in this suite otherwise)
  -- rather than by actually uninstalling lib.nvim.
  do
    local PATH = "lib.nvim.bindings.usercmd.composer"
    local saved = package.loaded[PATH]
    package.loaded[PATH] = nil
    package.preload[PATH] = function() error("synthetic: lib.nvim not installed") end

    local run_ok, run_err = pcall(function() report = checkhealth() end)

    package.preload[PATH] = nil
    package.loaded[PATH] = saved

    ok(
      run_ok,
      ("BUG regression: checkhealth must complete rather than raise when lib.nvim is missing (%s)"):format(
        tostring(run_err)
      )
    )
    ok(says(report.error, "lib.nvim not found"), "and still reports the missing dependency")
    ok(not says(report.ok, "lib.nvim detected"), "and does not also claim lib.nvim is present")
  end

  require("markdown.config").setup({})

  -- ── config module itself failing to load is reported, not raised. ──
  do
    package.loaded["markdown.config"] = nil
    package.preload["markdown.config"] = function() error("synthetic: config broken") end
    local run_ok = pcall(function() report = checkhealth() end)
    package.preload["markdown.config"] = nil
    package.loaded["markdown.config"] = nil
    require("markdown.config").setup({}) -- restore the real module for later specs
    ok(run_ok, "checkhealth completes even when markdown.config itself fails to load")
    ok(says(report.warn, "config module failed to load"), "and reports why")
  end

  -- ── mdview.nvim present but not set up for screen sharing: an info hint, never a warning. ──
  do
    local saved = package.loaded["mdview.config"]
    local had_command = vim.fn.exists(":MDView") == 2
    if not had_command then vim.api.nvim_create_user_command("MDView", function() end, {}) end

    ---@param browser table|nil
    ---@return table report
    local function with_mdview(browser)
      package.loaded["mdview.config"] = { defaults = { browser = browser } }
      return checkhealth()
    end

    report = with_mdview({ focus = "browser", behavior = "reuse" })
    ok(
      says(report.info, 'browser.focus = "browser"'),
      "focus other than nvim: the hint names option and value"
    )
    ok(says(report.info, 'recommended for screen sharing: "nvim"'), "...and the recommended value")
    ok(
      not says(report.info, "browser.behavior"),
      "...and says nothing about a behavior that is as recommended"
    )
    eq(#report.warn, 0, "a legitimate setup is never a warning")

    report = with_mdview({ focus = "nvim", behavior = "follow" })
    ok(
      says(report.info, 'browser.behavior = "follow"'),
      "behavior other than reuse: the hint names option and value"
    )
    ok(
      not says(report.info, "browser.focus"),
      "...and nothing about a focus that is as recommended"
    )

    report = with_mdview({ focus = "nvim", behavior = "reuse" })
    ok(not says(report.info, "recommended for screen sharing"), "both as recommended: no hint")

    report = with_mdview({ focus = "browser", behavior = "follow", open_mode = "isolated" })
    ok(
      not says(report.info, "browser.focus"),
      "open_mode isolated: focus is a no-op there, so it is not recommended"
    )
    ok(
      says(report.info, 'browser.behavior = "follow"'),
      "...while behavior is still hinted in isolated mode"
    )

    report = with_mdview({ focus = "browser", open_mode = "default" })
    ok(says(report.info, 'browser.focus = "browser"'), "open_mode default: focus is hinted")

    report = with_mdview(nil)
    ok(
      not says(report.info, "recommended for screen sharing"),
      "an mdview without these options: no hint, no error"
    )

    package.loaded["mdview.config"] = nil
    package.preload["mdview.config"] = function() error("synthetic: mdview config broken") end
    local run_ok = pcall(checkhealth)
    package.preload["mdview.config"] = nil
    ok(run_ok, "a failing read of mdview's config does not break the report")

    package.loaded["mdview.config"] = saved
    if not had_command then pcall(vim.api.nvim_del_user_command, "MDView") end
  end
end
