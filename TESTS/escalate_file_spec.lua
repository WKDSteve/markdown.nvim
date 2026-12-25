---@diagnostic disable: duplicate-set-field
-- TESTS/escalate_file_spec.lua -- the hover's key for the whole target, on a `file:` address: a question before another
-- computer is reached and before a program starts. Nothing is opened: the opener, the dialog, the system and the disk
-- are replaced.

return function(H)
  local ok = H.ok
  local function eq(got, want, message) H.eq(vim.inspect(got), vim.inspect(want), message) end
  local hover, platform = require("markdown.hover"), require("markdown.util.platform")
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

  local link, opened, asked, notes, looks, system = nil, {}, {}, {}, {}, "linux"
  local uis, answers = { {} }, {}

  ---@param address string
  ---@param replies? boolean[]  yes where there is none
  ---@return boolean handled
  local function escalate(address, replies)
    link, opened, asked, notes, looks, answers = address, {}, {}, {}, {}, replies or {}
    return hover.escalate()
  end
  local function note(text) return table.concat(notes, "\n"):find(text, 1, true) ~= nil end

  local done, err = pcall(function()
    put(package.loaded, "hover", { target_under_cursor = function() return { target = link } end })
    put(package.loaded, "hover.registry", { register = function() end })
    put(package.loaded, "hover.classify", {
      classify = function(target) return { type = "url", url = target, raw = target } end,
    })
    put(package.loaded, "lib.nvim.ui.dialog", {
      yesno = function(question, _, answer, opts)
        ok(opts.unprompted, "starts on No, and keys typed before do not count")
        local kind = question:find("another computer", 1, true) and "computer"
          or question:find("not clear", 1, true) and "unclear"
          or "program"
        asked[#asked + 1] = kind
        if kind == "computer" then
          -- the text in front of the decoding is a name on this computer
          eq(looks, {}, "nothing looked before the answer")
        end
        answer(table.remove(answers, 1) ~= false)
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
      if path:find("^[/\\][/\\]") then looks[#looks + 1] = path end
      return nil
    end)

    ---@param want string[]
    ---@param address string
    local function asks(want, address)
      local what = system .. ": " .. address
      ok(escalate(address), what)
      eq(asked, want, what)
      eq(opened, { address }, what .. ": the address is opened, not a path made of it")
      if want[1] then
        escalate(address, { false })
        eq({ asked, opened }, { { want[1] }, {} }, what .. ": no")
      end
    end

    for _, os_name in ipairs({ "linux", "macos", "windows", "wsl" }) do
      system = os_name
      for _, address in ipairs({
        "file:///C:/d/a.html",
        "file://localhost/C:/d/a.html",
        "https://example.com/a.exe",
      }) do
        asks({}, address)
      end
      for _, address in ipairs({
        "file:///C:/d/a.exe",
        "file:///C:/d/a%2Eexe",
        "FILE:///C:/d/a.exe?x#y",
        "file:///C:/d/a#b.exe",
      }) do
        asks({ "program" }, address)
      end
      for _, address in ipairs({
        "file://far/s/a.txt",
        "FILE://far/s/a.txt",
        " file://far/s/a.txt",
        "url:file://far/s/a.txt",
      }) do
        asks({ "computer" }, address)
      end
      asks({ "computer", "program" }, "file://far/s/a.exe")
      asks({ "computer", "program" }, "file://far/s/a#b.exe")
      -- another computer only where Windows takes them there
      local windows = os_name == "windows" or os_name == "wsl"
      for _, address in ipairs({
        "file:////far/s/a.txt",
        "file:///%2Ffar/s/a.txt",
        "file:%2F%2Ffar/s/a.txt",
        "file:///%2F%2Ffar/s/a.txt",
      }) do
        asks(windows and { "computer" } or {}, address)
      end
      uis = {}
      ok(not escalate("file://far/s/a.txt"), "nobody to ask")
      eq({ #opened, #asked, #notes }, { 0, 0, 1 }, "a message, and nothing opened")
      uis = { {} }
      ok(not escalate("file:///C:/d/a%0A.html"), "a control character is refused")
      eq({ #opened, #asked, #notes }, { 0, 0, 1 })
    end

    -- Windows: the computer the document is on is the user's own
    system = "windows"
    local expand = vim.fn.expand
    put(vim.fn, "expand", function(what, ...)
      if what == "%:p:h" then return "//far/s" end
      return expand(what, ...)
    end)
    asks({}, "file://far/s/a.txt")
    asks({ "program" }, "file://far/s/a.exe")

    -- a lib.nvim that does not ask about an address opens it without a word
    local function too_old()
      put(package.loaded, "lib.nvim.fs.open.ask_program", function(_, open) return open() end)
      for _, address in ipairs({ "file://far/s/a.txt", " file://far/s/a.txt" }) do
        ok(not escalate(address))
        eq({ #opened, #asked }, { 0, 0 }, "refused: " .. address)
        ok(note("too old"), "and says why")
      end
      ok(escalate("https://example.com"))
      eq(#opened, 1, "a web address is opened")
    end
    put(package.loaded, "lib.nvim.uri", { to_fname = uri.to_fname })
    too_old()
    put(package.loaded, "lib.nvim.uri", uri)
    put(package.loaded, "lib.nvim.fs.open.is_program", {})
    too_old()
  end)
  for i = #undo, 1, -1 do
    undo[i]()
  end
  if not done then error(err, 0) end
end
