-- TESTS/late_link_window_spec.lua -- a link chosen from a picker opens in the window the picker was asked from: the
-- picker stays open while another window is visited, and the choice then came into that one.

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local root = H.tmproot("late_link_window")
  local picker = require("markdown.util.picker")
  local handler = require("markdown.handler")
  local file = require("markdown.handler.file")
  local real_select, real_system_open, real_notify = picker.select, file.system_open, vim.notify
  local choose, external, notes = nil, {}, {}

  local function text(buf) return table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "|") end

  local good, err = pcall(function()
    vim.fn.mkdir(root .. "/docs", "p")
    vim.fn.mkdir(root .. "/other", "p")
    vim.fn.writefile({ "# target of docs" }, root .. "/docs/target.md")
    vim.fn.writefile({ "# target of other" }, root .. "/other/target.md")
    vim.fn.writefile({ "# notes of docs" }, root .. "/docs/notes")
    vim.fn.writefile({ "# notes of other" }, root .. "/other/notes")
    vim.fn.writefile({ "x" }, root .. "/docs/pic.png")
    ---@diagnostic disable-next-line: duplicate-set-field
    picker.select = function(items, _, on_choose)
      choose = function(target)
        for _, item in ipairs(items) do
          if item.target == target then return on_choose(item) end
        end
        error("not offered: " .. target)
      end
    end
    ---@diagnostic disable-next-line: duplicate-set-field
    file.system_open = function(p)
      external[#external + 1] = vim.fs.normalize(p)
      return true
    end
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.notify = function(msg) notes[#notes + 1] = tostring(msg) end

    ---Ask for a link in docs/doc.md, then enter a window with other/visited.md.
    ---@param ask { line: string, run: fun() }
    ---@return integer win, fun(what: string) undisturbed, integer buf
    local function ask_and_leave(ask)
      vim.cmd("silent! only")
      local buf = api.nvim_create_buf(true, false)
      api.nvim_buf_set_name(buf, root .. "/docs/doc" .. buf .. ".md")
      api.nvim_buf_set_lines(buf, 0, -1, false, {
        ask.line,
        "",
        "## Far down",
      })
      api.nvim_win_set_buf(0, buf)
      api.nvim_win_set_cursor(0, { 1, 0 })
      local win = api.nvim_get_current_win()
      choose, notes, external = nil, {}, {}
      ask.run()
      ok(choose ~= nil, "the picker was asked")
      vim.cmd("split")
      local visited = api.nvim_create_buf(true, false)
      api.nvim_buf_set_name(visited, root .. "/other/visited" .. visited .. ".md")
      api.nvim_buf_set_lines(visited, 0, -1, false, { "a", "b", "c", "## Far down" })
      api.nvim_win_set_buf(0, visited)
      api.nvim_win_set_cursor(0, { 2, 0 })
      local other = api.nvim_get_current_win()
      local function undisturbed(what)
        eq(api.nvim_get_current_win(), other, what .. ": the focus stays")
        eq(api.nvim_win_get_buf(other), visited, what .. ": the visited window keeps its buffer")
        eq(api.nvim_win_get_cursor(other)[1], 2, what .. ": and its cursor")
      end
      return win, undisturbed, buf
    end

    local asks = {
      -- a line with a link that looks like a file opens that one without a question
      ["links on the line"] = {
        line = "see [a](notes) and [b](#far-down)",
        file = "notes",
        text = "# notes of docs",
        run = function() handler.handle_cursor_action() end,
      },
      ["links show"] = {
        line = "see [a](target.md), [b](#far-down) and [c](pic.png)",
        file = "target.md",
        text = "# target of docs",
        picture = "pic.png",
        run = function() require("markdown.commands.links").run({ "show" }) end,
      },
    }
    for name, ask in pairs(asks) do
      local win, undisturbed, buf = ask_and_leave(ask)
      choose("#far-down")
      eq(api.nvim_win_get_cursor(win)[1], 3, name .. ": the anchor is jumped to where it was asked")
      eq(api.nvim_win_get_buf(win), buf, name .. ": in the same buffer")
      undisturbed(name .. ", anchor")

      win, undisturbed = ask_and_leave(ask)
      choose(ask.file)
      eq(
        text(api.nvim_win_get_buf(win)),
        ask.text,
        name .. ": the file next to the asked one opens in the asked window"
      )
      undisturbed(name .. ", file")

      if ask.picture then
        win, undisturbed, buf = ask_and_leave(ask)
        choose(ask.picture)
        eq(#external, 1, name .. ": a picture goes to the system application")
        eq(
          vim.fs.basename(vim.fs.dirname(external[1] or "/")),
          "docs",
          name .. ": the one next to the asked file"
        )
        eq(api.nvim_win_get_buf(win), buf, name .. ": the window keeps its buffer")
        undisturbed(name .. ", picture")
      end

      for _, target in ipairs({ "#far-down", ask.file }) do
        win, undisturbed = ask_and_leave(ask)
        api.nvim_win_close(win, true)
        choose(target)
        ok(
          table.concat(notes, "|"):find(target, 1, true),
          name .. ": closed window, the user is told"
        )
        undisturbed(name .. ", closed, " .. target)

        win, undisturbed = ask_and_leave(ask)
        local later = api.nvim_create_buf(true, false)
        api.nvim_win_set_buf(win, later)
        choose(target)
        eq(api.nvim_win_get_buf(win), later, name .. ": what the window shows by now stays")
        ok(
          table.concat(notes, "|"):find(target, 1, true),
          name .. ": other buffer, the user is told"
        )
        undisturbed(name .. ", other buffer, " .. target)
      end

      -- the user who stayed is where the link leads
      win = ask_and_leave(ask)
      api.nvim_set_current_win(win)
      choose(ask.file)
      eq(api.nvim_get_current_win(), win, name .. ": stayed, same window")
      eq(text(0), ask.text, name .. ": stayed, the file is there")
    end
  end)

  picker.select, file.system_open, vim.notify = real_select, real_system_open, real_notify
  vim.cmd("silent! only")
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not good then error(err, 0) end
end
