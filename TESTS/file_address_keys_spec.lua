---@diagnostic disable: duplicate-set-field
-- TESTS/file_address_keys_spec.lua -- the keys that open a link, on a `file:` address: each one opens the file the way
-- it opens a path, after the same questions. Nothing is started: the opener, the dialog and, for another computer, the
-- system and the disk are replaced.

return function(H)
  local ok = H.ok
  local function eq(got, want, message) H.eq(vim.inspect(got), vim.inspect(want), message) end
  local platform = require("markdown.util.platform")
  local handler = require("markdown.handler")
  local file, image = require("markdown.handler.file"), require("markdown.handler.image")
  local uri = require("lib.nvim.uri")
  if type(uri.as_file) ~= "function" then
    print("n/a  this lib.nvim does not ask about a file: address")
    return
  end
  local uv = vim.uv or vim.loop
  local undo = {}
  local function put(tbl, key, value)
    local before = rawget(tbl, key)
    undo[#undo + 1] = function() tbl[key] = before end
    tbl[key] = value
  end
  local function slashes(p) return (p:gsub("\\", "/")) end

  local root = H.tmproot("file_address_keys")
  for _, name in ipairs({ "notes.md", "a#b.md", "tool.exe", "pic.png", "sp ace.md", "a.zip" }) do
    vim.fn.writefile({ "x" }, root .. "/" .. name)
  end
  local base = uri.from_fname(slashes(root))

  local question
  local asked, answers, opened, notes, looks, uis = {}, {}, {}, {}, {}, { {} }
  ---@param replies? boolean[]  yes where there is none
  local function reset(replies)
    asked, answers, opened, notes, looks = {}, replies or {}, {}, {}, {}
  end
  local function current() return vim.fs.basename(vim.api.nvim_buf_get_name(0)) end
  local function page()
    vim.cmd.enew({ bang = true })
    vim.api.nvim_buf_set_name(0, root .. "/page" .. vim.api.nvim_get_current_buf() .. ".md")
  end

  local done, err = pcall(function()
    put(package.loaded, "lib.nvim.ui.dialog", {
      yesno = function(text, _, answer, opts)
        question = text
        ok(opts.unprompted, "starts on No, and keys typed before do not count")
        asked[#asked + 1] = question:find("another computer", 1, true) and "computer" or "program"
        if #asked == 1 and asked[1] == "computer" then
          eq(looks, {}, "nothing looked before the answer")
        end
        answer(table.remove(answers, 1) ~= false)
      end,
    })
    put(platform, "open", function(target)
      opened[#opened + 1] = slashes(target)
      return true
    end)
    put(vim.api, "nvim_list_uis", function() return uis end)
    put(vim, "notify", function(message) notes[#notes + 1] = message end)
    put(image.config, "preview", "system")
    local here = slashes(root)

    -- on this computer: text in the editor, the rest with the system
    for address, name in pairs({
      [base .. "/notes.md"] = "notes.md",
      [" " .. base .. "/notes.md"] = "notes.md",
      ["url:" .. base .. "/notes.md"] = "notes.md",
      [base .. "/notes.md#part"] = "notes.md",
      [base .. "/a#b.md"] = "a#b.md",
      [base .. "/sp%20ace.md"] = "sp ace.md",
    }) do
      page()
      reset()
      ok(handler.open_target(address), address)
      eq(current(), name, address)
      eq({ #asked, #opened }, { 0, 0 }, address)
    end
    page()
    for _, way in ipairs({
      { "/a.zip", function(address) return handler.open_target(address) end },
      { "/a.zip", function(address) return file.open("[a](" .. address .. ")") end },
      { "/pic.png", function(address) return image.open("![a](" .. address .. ")") end },
    }) do
      reset()
      ok(way[2](base .. way[1]), way[1])
      eq({ asked, opened }, { {}, { here .. way[1] } }, way[1])
    end
    for _, key in ipairs({ file.open, image.open }) do
      reset()
      ok(key("![a](" .. base .. "/tool.exe)"))
      eq({ asked, opened }, { { "program" }, { here .. "/tool.exe" } }, "a program")
      reset({ false })
      key("![a](" .. base .. "/tool.exe)")
      eq({ asked, opened }, { { "program" }, {} }, "a no")
      reset()
      ok(not key("![a](" .. base .. "/none.png)"), "a file that is not there")
      eq({ #asked, #opened, #notes }, { 0, 0, 1 })
    end

    -- a link picker stays open while another window is visited
    page()
    local win = vim.api.nvim_get_current_win()
    local open = handler.target_opener()
    vim.cmd.new()
    reset()
    ok(open(base .. "/notes.md"))
    eq(vim.fs.basename(vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))), "notes.md")
    vim.cmd.close({ bang = true })

    -- on another computer
    page()
    local far = "//far/s/"
    local system = "linux"
    put(platform, "os", function() return system end)
    for _, name in ipairs({ "windows", "wsl", "macos" }) do
      put(
        package.loaded,
        "lib.nvim.cross.platform.is_" .. name,
        function() return system == name end
      )
    end
    local stat = uv.fs_stat
    put(uv, "fs_stat", function(path)
      local spelled = slashes(path)
      if not spelled:find("^//") then return stat(path) end
      looks[#looks + 1] = spelled
      return spelled:find("^//far/s/[^/]*%.[a-z]+$") and { type = "file", mode = 420 } or nil
    end)
    put(uv, "fs_realpath", function(path) return path end)
    local shown
    put(package.loaded, "lib.nvim.buffer.open_literal", function(path) shown = slashes(path) end)
    local keys = {
      { "a.md", handler.open_target },
      { "a.zip", function(address) return file.open("[a](" .. address .. ")") end },
      { "a.png", function(address) return image.open("![a](" .. address .. ")") end },
    }
    local function arrived() return shown or opened[1] end

    system = "windows"
    for _, key in ipairs(keys) do
      for _, form in ipairs({
        "file://far/s/",
        "file:////far/s/",
        "file:///%2F%2Ffar/s/",
        "file:%2F%2Ffar/s/",
        "url:file://far/s/",
      }) do
        local what = form .. key[1]
        reset()
        shown = nil
        ok(key[2](form .. key[1]), what)
        eq({ asked, arrived() }, { { "computer" }, far .. key[1] }, what)
        reset({ false })
        shown = nil
        key[2](form .. key[1])
        eq({ asked, arrived(), looks }, { { "computer" }, nil, {} }, what .. ": no")
        uis = {}
        reset()
        ok(not key[2](form .. key[1]), what .. ": nobody to ask")
        eq({ #asked, #notes, arrived() }, { 0, 1 }, what)
        uis = { {} }
      end
    end
    reset()
    ok(file.open("[a](file://far/s/a.exe)"))
    eq({ asked, opened }, { { "computer", "program" }, { far .. "a.exe" } })
    -- the editor runs nothing; a lib.nvim without `computer_only` asks all the same
    local lib_ask = require("lib.nvim.fs.open.ask_program")
    reset({ false })
    lib_ask("file:///C:/a.bat", function() return true end, nil, { computer_only = true })
    if #asked == 0 then
      reset()
      ok(handler.open_target("file://far/s/a.bat"))
      eq(asked, { "computer" }, "a script opens in the editor")
    end
    -- the answer is about the computer that was named, not about any other
    local to_fname = uri.to_fname
    put(uri, "to_fname", function() return "//other/s/a.zip" end)
    reset()
    file.open("[a](file://far/s/a.zip)")
    uri.to_fname = to_fname
    eq({ asked[1], asked[#asked] }, { "computer", "computer" })
    ok(question:find("//other/", 1, true) or question:find("\\\\other\\", 1, true), question)
    reset()
    ok(not file.open("[a](file:///C:/a%0A.zip)"), "a control character is refused")
    eq({ #asked, #opened, #notes }, { 0, 0, 1 })

    -- there is no path to another computer elsewhere
    for _, os_name in ipairs({ "linux", "macos", "wsl" }) do
      system = os_name
      for _, key in ipairs(keys) do
        reset()
        shown = nil
        ok(not key[2]("file://far/s/" .. key[1]), os_name)
        eq({ #asked, looks, arrived() }, { 0, {} }, os_name)
        ok(notes[1]:find("another computer", 1, true), "and says why")
      end
    end

    -- a lib.nvim that cannot ask: a name like any other, and no file has it
    put(package.loaded, "lib.nvim.uri", { to_fname = uri.to_fname })
    for _, key in ipairs(keys) do
      reset()
      shown = nil
      ok(not key[2]("file://far/s/" .. key[1]), "nothing is opened")
      eq({ #asked, looks, arrived() }, { 0, {} })
      eq(#notes, 1, "with a message")
    end
  end)
  for i = #undo, 1, -1 do
    undo[i]()
  end
  vim.cmd.enew({ bang = true })
  vim.fn.delete(root, "rf")
  if not done then error(err, 0) end
end
