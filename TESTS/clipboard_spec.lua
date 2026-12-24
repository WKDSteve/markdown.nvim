-- TESTS/clipboard_spec.lua — util.clipboard: M.copy()'s return value.
--
-- Regression coverage for the recent fix (commit 0d8f0ad): M.copy() used to
-- discard lib.nvim's writer's return value and, in the no-lib.nvim fallback,
-- trusted a bare pcall(setreg) not raising as proof of a copy -- setreg("+",
-- ...) never raises for lack of a provider, it just silently does nothing.
-- M.copy now returns whether the "+" register actually holds the text.
--
-- The require inside M.copy() is a fresh pcall(require, ...) on every call
-- (not bound to an upvalue at module load time), so package.loaded can be
-- stubbed right before each call rather than before requiring clipboard.lua.

return function(H)
  local eq = H.eq
  local clipboard = require("markdown.util.clipboard")

  local LIB_PATH = "lib.nvim.cross.copy_to_clipboard"

  ---Run `fn(regs, touched)` with `+` and `*` in the hands of a stand-in; the real clipboard is never reached.
  ---@param provider boolean  what `has("clipboard")` says
  ---@param takes boolean  whether a written register holds the text afterwards
  ---@param fn fun(regs: table<string, string>, touched: string[])
  local function with_registers(provider, takes, fn)
    local real = { has = vim.fn.has, setreg = vim.fn.setreg, getreg = vim.fn.getreg }
    local regs, touched = {}, {}
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.fn.has = function(what)
      if what == "clipboard" then return provider and 1 or 0 end
      return real.has(what)
    end
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.fn.setreg = function(reg, value, ...)
      if reg ~= "+" and reg ~= "*" then return real.setreg(reg, value, ...) end
      touched[#touched + 1] = "set " .. reg
      if takes then regs[reg] = value end
      return 0
    end
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.fn.getreg = function(reg, ...)
      if reg ~= "+" and reg ~= "*" then return real.getreg(reg, ...) end
      touched[#touched + 1] = "get " .. reg
      return regs[reg] or ""
    end
    local passed, err = pcall(fn, regs, touched)
    vim.fn.has, vim.fn.setreg, vim.fn.getreg = real.has, real.setreg, real.getreg
    if not passed then error(err, 0) end
  end

  ---Run `fn` with `writer` as lib.nvim's clipboard writer, or as if lib.nvim were not there.
  ---@param writer (fun(text: string): boolean, string?)|nil
  ---@param fn fun()
  local function with_lib(writer, fn)
    local saved = package.loaded[LIB_PATH]
    local preload = package.preload[LIB_PATH]
    package.loaded[LIB_PATH] = writer
    if not writer then
      package.preload[LIB_PATH] = function() error("synthetic: lib.nvim not installed") end
    end
    local passed, err = pcall(fn)
    package.preload[LIB_PATH] = preload
    package.loaded[LIB_PATH] = saved
    if not passed then error(err, 0) end
  end

  -- lib.nvim present: M.copy forwards its writer's return value, and the "*"
  -- (selection) register is set locally whatever became of "+". Asserted by
  -- recording the setreg call: that the write HAPPENS is the claim.
  for _, took in ipairs({ true, false }) do
    with_lib(function(_text) return took end, function()
      with_registers(true, true, function(regs, touched)
        local name = "copy, lib.nvim's writer returns " .. tostring(took)
        eq(clipboard.copy("selection-probe"), took, name .. ": forwarded")
        eq(regs["*"], "selection-probe", name .. ": '*' is set")
        eq(table.concat(touched, ", "), "set *", name .. ": and nothing else")
      end)
    end)
  end

  -- Without a clipboard provider "+" and "*" are left alone: every access only
  -- prints "clipboard: No provider". A program lib.nvim falls back on may still
  -- have taken the text. The newer lib.nvim names a reason as a second value.
  with_registers(false, false, function(_, touched)
    with_lib(
      function(_text) return true end,
      function() eq(clipboard.copy("text"), true, "no provider: a program of lib.nvim took it") end
    )
    with_lib(
      function(_text) return false, "no clipboard provider" end,
      function() eq(clipboard.copy("text"), false, "no provider: nobody took it") end
    )
    with_lib(
      nil,
      function() eq(clipboard.copy("text"), false, "no provider, no lib.nvim: nobody took it") end
    )
    eq(table.concat(touched, ", "), "", "no provider: the clipboard registers are left alone")
  end)

  -- The same with Neovim's own registers and its own message. `loaded_clipboard_provider` other than 2 is
  -- Neovim's "no provider", so nothing here can reach a clipboard.
  with_lib(function(_text) return false end, function()
    local loaded = vim.g.loaded_clipboard_provider
    vim.g.loaded_clipboard_provider = 1
    vim.cmd("messages clear")
    clipboard.copy("text")
    local said = vim.fn.execute("messages")
    vim.g.loaded_clipboard_provider = loaded
    eq(said:find("No provider", 1, true), nil, "no provider: no line about it")
  end)

  -- No lib.nvim: falls back to a direct setreg + round-trip verification via
  -- getreg. What is under test is M.copy's own logic -- write, read back,
  -- report whether they agree -- not whether the host has xclip installed.
  with_lib(nil, function()
    with_registers(true, true, function(regs)
      eq(
        clipboard.copy("fallback-probe"),
        true,
        "copy: no-lib.nvim fallback reports success on a real round trip"
      )
      eq(regs["+"], "fallback-probe", "copy: '+' register actually holds the text")
      eq(regs["*"], "fallback-probe", "copy: and so does '*'")
    end)

    -- BUG regression: the fallback must not just trust a non-raising setreg --
    -- it verifies the round trip ("setreg silently did nothing", the exact
    -- scenario the old bare-pcall check could not detect).
    with_registers(
      true,
      false,
      function()
        eq(
          clipboard.copy("will-not-really-land"),
          false,
          "BUG regression: copy() reports false when the '+' register doesn't actually hold the text"
        )
      end
    )
  end)
end
