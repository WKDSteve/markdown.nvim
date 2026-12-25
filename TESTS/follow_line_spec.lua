-- TESTS/follow_line_spec.lua -- `:Markdown list` and `:Markdown table list` while the text is edited behind them: the
-- jump goes to the line that was listed, wherever it is by now, and nowhere when it is gone. No mark stays behind.

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local root = H.tmproot("follow_line")
  local config = require("markdown.config").get()
  local pick = require("lib.nvim.pick")
  local PRE, ENG = "pickers.preview_modes", "pickers.engines"
  local real = {
    kit = package.loaded["ui.kit"],
    select = vim.ui.select,
    notify = vim.notify,
    pre = package.loaded[PRE],
    engines = package.loaded[ENG],
    list = config.list.picker,
    links = config.links.picker,
    tables = config.table.list.picker,
  }
  local win = api.nvim_get_current_win()
  local held = api.nvim_create_namespace("lib.nvim.buffer.hold")
  local TEXT =
    { "# One", "", "| a |", "| - |", "| 1 |", "", "# Two", "", "| b |", "| - |", "| 2 |" }

  local choose, cancel, notes = nil, nil, {}
  local fake

  ---The way to a list: `use` prepares it, `tables` when only `table list` goes it.
  local ways = {
    hover_select = {
      use = function()
        -- not a dependency of the suite
        package.loaded["ui.kit"] = {
          select = function(o)
            choose = function(i) o.on_select(o.items[i], i) end
            cancel = o.on_cancel
          end,
        }
      end,
    },
    select = {
      use = function()
        ---@diagnostic disable-next-line: duplicate-set-field
        vim.ui.select = function(items, _, on_choice)
          choose = function(i) on_choice(items[i], i) end
          cancel = function() on_choice(nil) end
        end
      end,
    },
    ["pickers.nvim"] = {
      tables = true,
      use = function()
        config.table.list.picker = "auto"
        package.loaded[PRE] = {}
        package.loaded[ENG] = {
          load = function()
            return {
              pick_item = function(o)
                choose = function(i) o.on_select(o.items[i]) end
                cancel = o.on_cancel
              end,
            }
          end,
        }
      end,
    },
  }
  if type(pick.serves) == "function" then
    ways.telescope = {
      use = function()
        fake = pick.testing.fake()
        fake:engines({ telescope = true })
        choose = function(i) fake:pick(fake.calls[#fake.calls].opts.items[i]) end
        cancel = function() fake:cancel() end
      end,
    }
  else
    print("n/a  a list of lib.nvim.pick: this lib.nvim has no pick.serves")
  end

  local function restore()
    if fake then fake:restore() end
    fake = nil
    package.loaded["ui.kit"], vim.ui.select = real.kit, real.select
    package.loaded[PRE], package.loaded[ENG] = real.pre, real.engines
    config.list.picker, config.links.picker = real.list, real.links
    config.table.list.picker = real.tables
  end

  local function marks(buf) return #api.nvim_buf_get_extmarks(buf, held, 0, -1, {}) end

  local good, err = pcall(function()
    vim.fn.mkdir(root, "p")
    local path = root .. "/doc.md"
    ---@diagnostic disable-next-line: duplicate-set-field
    vim.notify = function(msg) notes[#notes + 1] = tostring(msg) end

    local lists = {
      list = { mod = "list", args = {}, line = 7 },
      ["list of a file"] = { mod = "list", args = { "headings", path }, line = 7 },
      ["table list"] = { mod = "table_list", args = {}, line = 9 },
      ["table list of a file"] = { mod = "table_list", args = { path }, line = 9 },
    }

    for way_name, way in pairs(ways) do
      for name, list in pairs(lists) do
        if not (way.tables and list.mod == "list") then
          local what = ("%s, %s"):format(name, way_name)

          ---@return integer buf
          local function ask()
            vim.cmd("silent! %bwipeout!")
            vim.fn.writefile(TEXT, path)
            vim.cmd.edit(vim.fn.fnameescape(path))
            local buf = api.nvim_get_current_buf()
            api.nvim_win_set_cursor(0, { 2, 0 })
            config.table.list.picker = "builtin"
            config.list.picker, config.links.picker = way_name, way_name
            way.use()
            notes = {}
            require("markdown.commands." .. list.mod).run(vim.deepcopy(list.args))
            return buf
          end

          local buf = ask()
          -- both lists show two entries, the second one is asked for
          choose(2)
          eq(api.nvim_win_get_cursor(0)[1], list.line, what .. ": nothing changed")
          eq(marks(buf), 0, what .. ": no mark after a choice")
          restore()

          buf = ask()
          api.nvim_buf_set_lines(buf, 0, 0, false, { "new 1", "new 2", "new 3" })
          choose(2)
          eq(
            api.nvim_win_get_cursor(0)[1],
            list.line + 3,
            what .. ": lines above, the jump follows"
          )
          eq(#notes, 0, what .. ": nothing to say")
          restore()

          buf = ask()
          api.nvim_buf_set_lines(buf, 0, 1, false, {})
          choose(2)
          eq(api.nvim_win_get_cursor(0)[1], list.line - 1, what .. ": a line above is gone")
          restore()

          buf = ask()
          api.nvim_buf_set_lines(buf, list.line - 1, list.line, false, {})
          choose(2)
          eq(
            api.nvim_win_get_cursor(0)[1],
            2,
            what .. ": the line itself is gone, the cursor stays"
          )
          eq(#notes, 1, what .. ": and the user is told once")
          ok((notes[1] or ""):find("deleted or replaced", 1, true), what .. ": why")
          eq(marks(buf), 0, what .. ": no mark after that either")
          restore()

          buf = ask()
          ok(marks(buf) > 0, what .. ": the lines are held while the list is open")
          cancel()
          eq(marks(buf), 0, what .. ": no mark after a dismissal")
          eq(api.nvim_win_get_cursor(0)[1], 2, what .. ": dismissed, the cursor stays")
          restore()
        end
      end
    end

    -- a buffer with changes shows other lines than the file that was listed: the number is the one of the file
    vim.cmd("silent! %bwipeout!")
    vim.fn.writefile(TEXT, path)
    vim.cmd.edit(vim.fn.fnameescape(path))
    local buf = api.nvim_get_current_buf()
    api.nvim_buf_set_lines(buf, 0, 0, false, { "unsaved" })
    config.list.picker = "hover_select"
    ways.hover_select.use()
    require("markdown.commands.list").run({ "headings", path })
    eq(marks(buf), 0, "a changed buffer is not taken for the file")
    cancel()

    -- an engine that does not open ends the list, too
    if ways.telescope then
      restore()
      fake = pick.testing.fake()
      fake:engines({ telescope = true })
      local list = pick.list
      pick.list = function() return nil, "synthetic" end
      config.list.picker = "telescope"
      local fine, why = pcall(require("markdown.commands.list").run, {})
      pick.list = list
      eq(fine, true, "an engine that does not open: " .. tostring(why))
      eq(marks(buf), 0, "an engine that does not open leaves no mark")
    end
  end)

  restore()
  vim.notify = real.notify
  api.nvim_set_current_win(win)
  vim.cmd("silent! %bwipeout!")
  if not good then error(err, 0) end
end
