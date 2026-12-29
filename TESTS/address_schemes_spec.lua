---@diagnostic disable: duplicate-set-field
-- TESTS/address_schemes_spec.lua -- a link target with a scheme other than http, https, mailto and file: the system
-- starts whatever it has for the scheme, so the user is asked first; and such a target is never taken for a file.
-- Nothing is started: the opener, the editor's `:edit`, the dialog, the system and the disk are replaced.

return function(H)
  local ok = H.ok
  local function eq(got, want, message) H.eq(vim.inspect(got), vim.inspect(want), message) end
  local hover, platform = require("markdown.hover"), require("markdown.util.platform")
  local handler = require("markdown.handler")
  local file, image = require("markdown.handler.file"), require("markdown.handler.image")
  local uv = vim.uv or vim.loop
  local undo = {}
  local function put(tbl, key, value)
    local before = rawget(tbl, key)
    undo[#undo + 1] = function() tbl[key] = before end
    tbl[key] = value
  end

  local link, system, uis, answer = nil, "linux", { {} }, true
  local opened, asked, notes = {}, {}, {}
  local function reset(reply)
    opened, asked, notes, answer = {}, {}, {}, reply ~= false
  end
  local function escalate(address, reply)
    reset(reply)
    link = address
    return hover.escalate()
  end

  local done, err = pcall(function()
    put(package.loaded, "hover", { target_under_cursor = function() return { target = link } end })
    put(package.loaded, "hover.registry", { register = function() end })
    put(package.loaded, "hover.classify", {
      classify = function(target) return { type = "url", url = target, raw = target } end,
    })
    put(package.loaded, "lib.nvim.ui.dialog", {
      yesno = function(question, _, cb, opts)
        ok(opts.unprompted, "starts on No, and keys typed before do not count")
        asked[#asked + 1] = question
        cb(answer)
      end,
    })
    put(platform, "open", function(target)
      opened[#opened + 1] = target
      return true
    end)
    put(platform, "os", function() return system == "windows" and "windows" or "unix" end)
    for _, name in ipairs({ "windows", "wsl", "macos" }) do
      put(
        package.loaded,
        "lib.nvim.cross.platform.is_" .. name,
        function() return system == name end
      )
    end
    put(
      package.loaded,
      "lib.nvim.buffer.open_literal",
      function(path) opened[#opened + 1] = path end
    )
    put(vim.api, "nvim_list_uis", function() return uis end)
    put(vim, "notify", function(message) notes[#notes + 1] = message end)
    put(image.config, "preview", "system")
    -- every relative name with a `..` is there, as Windows says of `foo://x/../../notes.md`
    put(uv, "fs_stat", function(path)
      local there = path:find("^%a[%w+.-]+:") and path:find("..", 1, true)
      return there and { type = "file", mode = 420, size = 1 } or nil
    end)

    for _, os_name in ipairs({ "linux", "macos", "windows", "wsl" }) do
      system = os_name
      for _, address in ipairs({
        "https://example.com/a.exe",
        "HTTP://example.com",
        "mailto:a@example.com",
        "MailTo:a@example.com",
      }) do
        ok(escalate(address), address)
        eq({ asked, opened }, { {}, { address } }, os_name .. ": opened at once: " .. address)
      end

      for _, address in ipairs({
        "url:C:\\d\\a.exe",
        "url:C:\\d\\a.txt",
        "url:C:%5Cd%5Ca%2Eexe",
        "url:\\\\far\\s\\a.exe",
        "url:calc",
        "URL:url:calc",
        "url:https://example.com",
        " url:calc",
        " https://example.com",
        "https:file:///C:/d/a.exe",
        "javascript:alert(1)",
        "data:text/html,x",
        "vbscript:x",
        "ms-settings:display",
        "MS-Officecmd:x",
        "vscode://file/x",
        "search-ms:query=x",
        "shell:startup",
        "ssh://h/x",
        "C:d.exe",
        "foo://x/../../notes.md",
      }) do
        local what = os_name .. ": " .. address
        ok(escalate(address), what)
        eq({ #asked, opened }, { 1, { address } }, what .. ": one question, then the address")
        ok(asked[1]:find(address, 1, true), what .. ": the question shows it")
        escalate(address, false)
        eq({ #asked, opened }, { 1, {} }, what .. ": no")
      end

      ok(not escalate("vscode://file/x\1y"), "a control character is refused")
      eq({ #asked, #opened, #notes }, { 0, 0, 1 }, os_name)
      uis = {}
      ok(not escalate("url:calc"), "nobody to ask")
      eq({ #asked, #opened, #notes }, { 0, 0, 1 }, os_name .. ": a message, nothing opened")
      ok(escalate("https://example.com"), "a web address needs nobody")
      eq(#opened, 1)
      uis = { {} }

      -- the keys that open a file find none behind an address, whatever a look at its text says
      for _, target in ipairs({
        "foo://x/../../notes.md",
        "scp://far/../../notes.md",
        "foo://x/../../notes.pdf",
        "foo://x/../../notes.zip",
      }) do
        for name, key in pairs({
          open_target = function() return handler.open_target(target) end,
          file = function() return file.open("[a](" .. target .. ")") end,
          image = function() return image.open("![a](" .. target .. ")") end,
        }) do
          reset()
          local what = os_name .. ": " .. name .. ": " .. target
          ok(not key(), what)
          eq({ #asked, opened, #notes }, { 0, {}, 1 }, what)
        end
      end
      -- the openers behind those keys ask on their own
      for name, key in pairs({ file = file.system_open, image = image.open_image }) do
        reset(false)
        key("vscode://file/x")
        eq({ #asked, opened }, { 1, {} }, os_name .. ": " .. name)
      end
    end

    -- the question does not depend on what lib.nvim knows about `file:`
    put(package.loaded, "lib.nvim.uri", {})
    escalate("url:calc", false)
    eq({ #asked, opened }, { 1, {} }, "an old lib.nvim")
    -- nor is the address opened where there is no dialog
    put(package.loaded, "lib.nvim.ui.dialog", {})
    ok(not escalate("url:calc"))
    eq({ #opened, #notes }, { 0, 1 }, "no dialog")
  end)
  for i = #undo, 1, -1 do
    undo[i]()
  end
  if not done then error(err, 0) end
end
