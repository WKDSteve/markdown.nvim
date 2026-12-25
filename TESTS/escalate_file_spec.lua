---@diagnostic disable: duplicate-set-field
-- TESTS/escalate_file_spec.lua -- the hover's key for the whole target, on a `file:` address: a question before another
-- computer is reached and before a program starts. Nothing is opened: the opener, the dialog, the system and the
-- question of lib.nvim are replaced.

return function(H)
  local ok = H.ok
  local function eq(got, want, message) H.eq(vim.inspect(got), vim.inspect(want), message) end
  local hover, platform = require("markdown.hover"), require("markdown.util.platform")
  local uv = vim.uv or vim.loop
  local LIB, DIALOG = "lib.nvim.fs.open.ask_program", "lib.nvim.ui.dialog"
  local undo = {}
  local function put(tbl, key, value)
    local before = rawget(tbl, key)
    undo[#undo + 1] = function() tbl[key] = before end
    tbl[key] = value
  end

  local link, opened, asked, notes, looks, system = nil, {}, {}, {}, {}, "linux"
  local uis = { {} }
  local real_ask = require(LIB)

  -- `host_asked`: the lib.nvim under test only asks about the program, whichever it is
  -- lib.nvim as it was: three parameters, and an address is opened at once
  local function old_lib(path, open, warn)
    if path:match("^%a[%w+.-]+:") then return open() end
    return real_ask(path, open, warn, { host_asked = true })
  end
  -- lib.nvim that asks about a computer first
  local function new_lib(path, open, warn, opts)
    if opts.host_asked or not path:match("^file:") then
      return real_ask(path, open, warn, { host_asked = true })
    end
    if #uis == 0 then
      warn("not opened, nobody can be asked: " .. path)
      return false
    end
    asked[#asked + 1] = {
      question = "computer " .. path .. " own=" .. #opts.own,
      answer = function(yes)
        if yes then open() end
      end,
    }
    return nil
  end

  local function escalate(address)
    link, opened, asked, notes, looks = address, {}, {}, {}, {}
    return hover.escalate()
  end
  local function note(text) return table.concat(notes, "\n"):find(text, 1, true) ~= nil end

  local done, err = pcall(function()
    put(package.loaded, "hover", { target_under_cursor = function() return { target = link } end })
    put(package.loaded, "hover.registry", { register = function() end })
    put(package.loaded, "hover.classify", {
      classify = function(target) return { type = "url", url = target, raw = target } end,
    })
    put(package.loaded, DIALOG, {
      yesno = function(question, _, answer)
        asked[#asked + 1] = { question = question, answer = answer }
      end,
    })
    put(platform, "open", function(target)
      opened[#opened + 1] = target
      return true
    end)
    put(platform, "os", function() return system end)
    for _, name in ipairs({ "windows", "wsl", "macos" }) do
      put(
        package.loaded,
        "lib.nvim.cross.platform.is_" .. name,
        function() return system == name end
      )
    end
    put(vim.api, "nvim_list_uis", function() return uis end)
    put(vim, "notify", function(message) notes[#notes + 1] = message end)
    put(uv, "fs_stat", function(path)
      -- `/%2Ffar/x`, the text before it is decoded, is a name on this computer
      if path:find("^[/\\][/\\]") or path:find("^file:") then looks[#looks + 1] = path end
      return nil
    end)
    put(package.loaded, LIB, old_lib)

    -- on this computer
    for _, os_name in ipairs({ "linux", "macos", "windows", "wsl" }) do
      system = os_name
      for _, address in ipairs({
        "file:///C:/d/a.html",
        "file://localhost/C:/d/a.html",
        "https://example.com/a.exe",
      }) do
        ok(escalate(address), os_name)
        eq({ opened, #asked }, { { address }, 0 }, os_name .. ": opened as before: " .. address)
      end
      for _, address in ipairs({
        "file:///C:/d/a.exe",
        "file:///C:/d/a%2Eexe",
        "FILE:///C:/d/a.exe?x#y",
        "file:///C:/d/a#b.exe",
      }) do
        ok(escalate(address), os_name)
        eq({ #opened, #asked }, { 0, 1 }, os_name .. ": asked about the program: " .. address)
        ok(asked[1].question:find(".exe", 1, true), "the question names it")
        asked[1].answer(true)
        eq(opened, { address }, "and opens the address")
      end
    end
    -- a name only lib.nvim's own check sees through
    ok(not escalate("file:///C:/d/a%252Eexe"), "a program nobody can name is refused")
    eq({ #opened, #asked }, { 0, 0 })
    for _, lib in ipairs({ old_lib, new_lib }) do
      put(package.loaded, LIB, lib)
      ok(not escalate("file:///C:/d/a%0A.html"), "a control character is refused")
      eq({ #opened, #asked }, { 0, 0 })
    end

    -- on another computer, everywhere; the last two only where Windows takes them there
    local everywhere = { "file://far/s/a.txt", "FILE://far/s/a.txt" }
    local on_windows =
      { "file:////far/s/a.txt", "file:///%2Ffar/s/a.txt", "file:%2F%2Ffar/s/a.txt" }
    for _, os_name in ipairs({ "linux", "macos", "windows", "wsl" }) do
      system = os_name
      local windows = os_name == "windows" or os_name == "wsl"
      local far = vim.list_extend(vim.deepcopy(everywhere), windows and on_windows or {})
      for _, address in ipairs(far) do
        put(package.loaded, LIB, old_lib)
        ok(not escalate(address), "refused")
        eq({ #opened, #asked }, { 0, 0 }, os_name .. ": old lib.nvim: " .. address)
        ok(note("another computer") and note("cannot ask"), "and says why")
        eq(looks, {}, "nothing looked")
      end
      put(package.loaded, LIB, new_lib)
      for _, address in ipairs({
        "file://far/s/a.txt",
        "file://far/s/a.exe",
        "file://far/s/a#b.exe",
      }) do
        ok(escalate(address), "taken")
        eq({ #opened, #asked }, { 0, 1 }, os_name .. ": asked: " .. address)
        eq(asked[1].question, "computer " .. address .. " own=0")
        eq(looks, {}, "nothing looked before the answer")
        asked[1].answer(false)
        eq({ #opened, #asked }, { 0, 1 }, "no")
        asked[1].answer(true)
        if address:find("exe", 1, true) then
          eq({ #opened, #asked }, { 0, 2 }, "then about the program")
          ok(asked[2].question:find("//far/s/", 1, true), "with its path")
          asked[2].answer(true)
        end
        eq(opened, { address }, "the address is opened, not a path made of it")
      end
      uis = {}
      ok(not escalate("file://far/s/a.txt"), "nobody to ask")
      eq({ #opened, #notes }, { 0, 1 }, "a message, and nothing opened")
      uis = { {} }
      if not windows then
        ok(escalate("file:////far/s/a.txt"))
        eq({ #opened, #asked }, { 1, 0 }, os_name .. ": an ordinary path")
      end
    end

    -- Windows: the computer the document is on is the user's own
    system = "windows"
    local expand = vim.fn.expand
    put(vim.fn, "expand", function(what, ...)
      if what == "%:p:h" then return "//far/s" end
      return expand(what, ...)
    end)
    ok(escalate("file://far/s/a.txt"))
    eq({ #opened, #asked }, { 1, 0 }, "not asked about the computer of the document")
    ok(escalate("file://far/s/a.exe"))
    eq({ #opened, #asked }, { 0, 1 }, "but about a program there")
    ok(asked[1].question:find("a.exe", 1, true) and not asked[1].question:find("^computer"))

    -- without the module that judges an address, none is opened unseen
    put(package.loaded, "lib.nvim.fs.open.is_program", {})
    ok(not escalate("file://far/s/a.txt"))
    eq({ #opened, #asked }, { 0, 0 }, "too old")
    ok(escalate("https://example.com"))
    eq(#opened, 1, "a web address is opened")
  end)
  for i = #undo, 1, -1 do
    undo[i]()
  end
  if not done then error(err, 0) end
end
