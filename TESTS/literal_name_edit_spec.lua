-- TESTS/literal_name_edit_spec.lua -- the list, the table list, a followed link and `:Markdown mdview` open the file
-- itself, whatever its folder is called: a blank, a `$NAME` with that variable set, a line break, a leading `+`, `%`,
-- `#`, `|`. What the user types is still expanded, once.

return function(H)
  local handler = require("markdown.handler")
  local list = require("markdown.commands.list")
  local mdview = require("markdown.commands.mdview")
  local preview = require("markdown.commands.preview")
  local picker = require("markdown.util.picker")
  local table_list = require("markdown.commands.table_list")

  -- MARK sets a global variable; without `g:`, as Windows takes no `:` in a name
  local NAME, ROOT, MARK = "MDLIT_EDIT", "MDLIT_EDIT_ROOT", "let mdlit_edit = 1"
  local names = { "a b", "$" .. NAME, "+" .. MARK, "50%", "a#b", "a'b" }
  if vim.fn.has("win32") == 0 then
    -- the last one: `:edit` reads "`=" in its argument as the start of an expression, escaped or not
    vim.list_extend(names, { "a\n" .. MARK, "a|" .. MARK, "`=(`" })
  end

  local root = H.tmproot("literal_name_edit")
  for _, name in ipairs(vim.list_extend({ "val" }, names)) do
    vim.fn.mkdir(root .. "/" .. name, "p")
    vim.fn.writefile(
      { "# Head", "", "| a | b |", "|---|---|", "| 1 | 2 |" },
      root .. "/" .. name .. "/t.md"
    )
  end

  local saved = { select = picker.select, active = preview.set_active, cwd = vim.uv.cwd() }
  picker.select = function(items, _, on_choose) on_choose(items[1]) end
  preview.set_active = function() end
  local handed
  pcall(vim.api.nvim_del_user_command, "MDView")
  vim.api.nvim_create_user_command("MDView", function(o) handed = o.fargs[2] end, { nargs = "*" })
  vim.env[NAME], vim.env[ROOT] = "val", root

  local function shown() return (vim.api.nvim_buf_get_name(0):gsub("\\", "/")) end
  local function clear() vim.cmd("silent! %bwipeout!") end

  ---Each place: opens `t.md` of `dir` and returns the file it went to.
  local places = {
    list = function(dir)
      vim.uv.chdir(dir)
      list.run({ "headings", "cwd" })
      return shown()
    end,
    table_list = function(dir)
      table_list.open({ path = dir .. "/t.md", start_line = 3 })
      return shown()
    end,
    handler = function(dir)
      handler.open_target(dir .. "/t.md")
      return shown()
    end,
    ["mdview, the buffer"] = function(dir)
      vim.api.nvim_set_current_buf(vim.fn.bufadd(dir .. "/t.md"))
      mdview.run({})
      return (handed:gsub("\\", "/"))
    end,
  }

  local bad = {}
  local ok, err = pcall(function()
    for _, name in ipairs(names) do
      for place, open in vim.spairs(places) do
        clear()
        handed = ""
        local fine, got = pcall(open, root .. "/" .. name)
        -- `:Markdown mdview` reports a name with a line break instead of handing it over
        local refused = place:find("mdview", 1, true) and name:find("\n", 1, true)
        local want = refused and "" or root .. "/" .. name .. "/t.md"
        if not fine or got ~= want or vim.g.mdlit_edit then
          bad[#bad + 1] = ("%s in %s: %s"):format(place, vim.inspect(name), tostring(got))
        end
        vim.g.mdlit_edit = nil
      end
    end

    -- typed: expanded, once (the value of the variable is not expanded again)
    vim.env[ROOT] = root .. "/$" .. NAME
    for _, typed in ipairs({ "$" .. ROOT .. "/t.md", "${" .. ROOT .. "}/t.md" }) do
      clear()
      list.run({ "headings", typed })
      H.eq(shown(), root .. "/$" .. NAME .. "/t.md", "list " .. typed)
      clear()
      mdview.run({ typed })
      H.eq(handed, root .. "/$" .. NAME .. "/t.md", "mdview " .. typed)
    end
    mdview.run({ "~/mdlit_none.md" })
    H.eq(handed, vim.uv.os_homedir() .. "/mdlit_none.md", "mdview ~")
  end)

  clear()
  vim.uv.chdir(saved.cwd)
  picker.select, preview.set_active = saved.select, saved.active
  vim.api.nvim_del_user_command("MDView")
  vim.env[NAME], vim.env[ROOT], vim.g.mdlit_edit = nil, nil, nil
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
  H.eq(table.concat(bad, "\n"), "", "every place opened its own file")
end
