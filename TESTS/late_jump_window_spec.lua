-- TESTS/late_jump_window_spec.lua -- `:Markdown table list`, `:Markdown list` and the question how to open a PDF stay
-- open while another window is visited: the answer is about the window they were asked in, and not about that one.

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local root = H.tmproot("late_jump_window")
  local picker = require("markdown.util.picker")
  local config = require("markdown.config").get()
  local real = { select = picker.select, notify = vim.notify, pdfport = package.loaded["pdfport"] }
  local real_backend = config.table.list.picker
  local first = api.nvim_get_current_win()
  local choose, notes, pdf_in = nil, {}, nil

  local TEXT = { "# One", "", "| a |", "| - |", "| 1 |", "", "# Two", "text" }
  local good, err = pcall(function()
    vim.fn.mkdir(root, "p")
    vim.fn.writefile(TEXT, root .. "/other.md")
    config.table.list.picker = "builtin"
    ---@diagnostic disable-next-line: duplicate-set-field
    picker.select = function(items, _, on_choose)
      choose = function() on_choose(items[#items]) end
    end
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.notify = function(msg) notes[#notes + 1] = tostring(msg) end
    package.loaded["pdfport"] = {
      open = function() pdf_in = api.nvim_get_current_win() end,
    }

    ---Ask in one window, then enter another.
    ---@return integer win, integer buf, fun(what: string) undisturbed
    local function ask_and_leave(run)
      api.nvim_set_current_win(first)
      vim.cmd("silent! only")
      local visited = api.nvim_create_buf(true, false)
      api.nvim_buf_set_lines(visited, 0, -1, false, { "a", "b", "c", "d", "e", "f", "g", "h" })
      api.nvim_win_set_buf(first, visited)
      api.nvim_win_set_cursor(first, { 2, 0 })
      vim.cmd("split")
      local win = api.nvim_get_current_win()
      local buf = api.nvim_create_buf(true, false)
      api.nvim_buf_set_lines(buf, 0, -1, false, TEXT)
      api.nvim_win_set_buf(win, buf)
      choose, notes, pdf_in = nil, {}, nil
      run()
      ok(choose ~= nil, "the picker was asked")
      api.nvim_set_current_win(first)
      return win,
        buf,
        function(what)
          eq(api.nvim_get_current_win(), first, what .. ": the focus stays")
          eq(api.nvim_win_get_buf(first), visited, what .. ": the visited window keeps its buffer")
          eq(api.nvim_win_get_cursor(first)[1], 2, what .. ": and its cursor")
        end
    end

    local function command(mod, ...)
      local argv = { ... }
      return function() require("markdown.commands." .. mod).run(argv) end
    end
    local jumps = {
      ["table list"] = { run = command("table_list"), line = 3 },
      ["table list of a file"] = {
        run = command("table_list", root .. "/other.md"),
        line = 3,
        file = "other.md",
      },
      ["list"] = { run = command("list"), line = 7 },
      ["list of a file"] = {
        run = command("list", "headings", root .. "/other.md"),
        line = 7,
        file = "other.md",
      },
    }
    for name, jump in pairs(jumps) do
      local _
      local win, buf, undisturbed = ask_and_leave(jump.run)
      choose()
      eq(api.nvim_win_get_cursor(win)[1], jump.line, name .. ": jumps where it was asked")
      local shown = api.nvim_win_get_buf(win)
      if jump.file then
        eq(vim.fs.basename(api.nvim_buf_get_name(shown)), jump.file, name .. ": opens it there")
      else
        eq(shown, buf, name .. ": in the same buffer")
      end
      undisturbed(name)

      win, _, undisturbed = ask_and_leave(jump.run)
      api.nvim_win_close(win, true)
      choose()
      undisturbed(name .. ", closed")
      ok(#notes == 1, name .. ", closed: the user is told")

      win, _, undisturbed = ask_and_leave(jump.run)
      local later = api.nvim_create_buf(true, false)
      api.nvim_win_set_buf(win, later)
      choose()
      undisturbed(name .. ", other buffer")
      eq(api.nvim_win_get_buf(win), later, name .. ": what the window shows by now stays")
      ok(#notes == 1, name .. ", other buffer: the user is told")

      _, buf, undisturbed = ask_and_leave(jump.run)
      api.nvim_buf_delete(buf, { force = true })
      choose()
      undisturbed(name .. ", buffer gone")
      ok(#notes == 1, name .. ", buffer gone: the user is told")

      win = ask_and_leave(jump.run)
      api.nvim_set_current_win(win)
      choose()
      eq(api.nvim_win_get_cursor(win)[1], jump.line, name .. ": stayed, the same as ever")
      eq(#notes, 0, name .. ": stayed, nothing to say")
    end

    -- pdfport puts its buffer into the window that is current, and maybe later: the focus goes along
    local pdf = root .. "/x.pdf"
    vim.fn.writefile({ "%PDF" }, pdf)
    local file = require("markdown.handler.file")
    local win = ask_and_leave(function() file.open_pdf(pdf) end)
    choose()
    eq(pdf_in, win, "a PDF: in the window it was asked in")
    local closed, _, undisturbed = ask_and_leave(function() file.open_pdf(pdf) end)
    api.nvim_win_close(closed, true)
    choose()
    undisturbed("a PDF, closed")
    eq(pdf_in, nil, "a PDF, closed: not over another buffer")
    ok(#notes == 1, "a PDF, closed: the user is told")

    -- a link list, then the question for the PDF: both times answered elsewhere
    win = ask_and_leave(function()
      local open = require("markdown.handler").target_opener()
      choose = function() open(pdf) end
    end)
    choose()
    choose()
    eq(pdf_in, win, "a PDF from a link list: in the window of the list")
  end)

  picker.select, vim.notify, package.loaded["pdfport"] = real.select, real.notify, real.pdfport
  config.table.list.picker = real_backend
  api.nvim_set_current_win(first)
  vim.cmd("silent! only")
  if not good then error(err, 0) end
end
