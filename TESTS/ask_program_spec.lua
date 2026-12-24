---@diagnostic disable: duplicate-set-field
-- TESTS/ask_program_spec.lua -- a link to a program: the user is asked, with its full path, before the system runs it.
-- Nothing is started: the opener, the dialog and the program check are replaced.

return function(H)
  local eq, ok = H.eq, H.ok
  local platform = require("markdown.util.platform")
  local handler = require("markdown.handler")
  local file, image = require("markdown.handler.file"), require("markdown.handler.image")
  local root = H.tmproot("ask_program")
  for _, name in ipairs({ "tool.exe", "notes.zip", "tool.png", "run.sh" }) do
    vim.fn.writefile({ "x" }, root .. "/" .. name)
  end

  local IS_PROGRAM, DIALOG = "lib.nvim.fs.open.is_program", "lib.nvim.ui.dialog"
  local real = {
    open = platform.open,
    uis = vim.api.nvim_list_uis,
    notify = vim.notify,
    preview = image.config.preview,
    is_program = package.loaded[IS_PROGRAM],
    dialog = package.loaded[DIALOG],
  }
  local asked, opened, uis = {}, {}, { {} }
  platform.open = function(target)
    opened[#opened + 1] = target
    return true
  end
  package.loaded[IS_PROGRAM] = {
    path = function(path) return path:match("tool%.%a+$") ~= nil or path:match("%.sh$") ~= nil end,
  }
  package.loaded[DIALOG] = {
    yesno = function(question, _, cb, opts)
      asked[#asked + 1] = { question = question, answer = cb, opts = opts }
    end,
  }
  vim.api.nvim_list_uis = function() return uis end
  vim.notify = function() end
  image.config.preview = "system"

  vim.cmd.enew({ bang = true })
  vim.api.nvim_buf_set_name(0, root .. "/page.md")

  local ok_run, err = pcall(function()
    local ways = {
      { "file link", function() return file.open("[a](./tool.exe)") end },
      { "system app", function() return file.system_open(root .. "/tool.exe") end },
      { "image", function() return image.open("![a](./tool.png)") end },
    }
    for _, way in ipairs(ways) do
      asked, opened = {}, {}
      ok(way[2](), way[1] .. ": taken")
      eq(#asked, 1, way[1] .. ": asked")
      eq(#opened, 0, way[1] .. ": nothing starts before the answer")
      ok(asked[1].question:find("[/\\]tool%.%a+"), way[1] .. ": the full path is shown")
      eq(asked[1].opts.unprompted, true, way[1] .. ": keys typed before do not count")
      asked[1].answer(false)
      eq(#opened, 0, way[1] .. ": no")
      asked[1].answer(true)
      eq(#opened, 1, way[1] .. ": yes")
    end

    asked, opened = {}, {}
    ok(file.open("[a](./notes.zip)"), "an ordinary file is opened")
    ok(file.open("[a](https://example.com/tool.exe)"), "and a web address")
    eq(#asked, 0, "neither is asked about")
    eq(#opened, 2)

    ok(handler.open_target("./run.sh"), "a script opens in the editor")
    eq(#asked, 0, "and is not asked about")
    eq(vim.fs.basename(vim.api.nvim_buf_get_name(0)), "run.sh")

    -- a lib.nvim without the module: opened as before
    opened = {}
    local ASK = "lib.nvim.fs.open.ask_program"
    local ask, preload = package.loaded[ASK], package.preload[ASK]
    package.loaded[ASK] = nil
    package.preload[ASK] = function() error("module '" .. ASK .. "' not found") end
    local missing_ok = file.system_open(root .. "/tool.exe")
    package.loaded[ASK], package.preload[ASK] = ask, preload
    ok(missing_ok, "without the module it is opened")
    eq(#asked, 0, "and nothing is asked")
    eq(#opened, 1)

    uis, opened = {}, {}
    eq(file.system_open(root .. "/tool.exe"), false, "without a user interface it is refused")
    eq(#asked + #opened, 0)
  end)

  platform.open, vim.api.nvim_list_uis, vim.notify = real.open, real.uis, real.notify
  image.config.preview = real.preview
  package.loaded[IS_PROGRAM], package.loaded[DIALOG] = real.is_program, real.dialog
  vim.cmd.enew({ bang = true })
  vim.fn.delete(root, "rf")
  if not ok_run then error(err, 0) end
end
