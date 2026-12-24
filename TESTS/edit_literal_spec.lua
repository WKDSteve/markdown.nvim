-- TESTS/edit_literal_spec.lua -- a link, a table and a heading of the list open the file they name, also `$NAME.md`
-- with the variable set. `fnameescape` is made to leave `$` alone, as it does on Windows.

return function(H)
  local root = H.tmproot("edit_literal")
  local cwd = vim.uv.cwd()
  local picker = require("markdown.util.picker")
  local real_escape, real_select = vim.fn.fnameescape, picker.select
  vim.env.MDEDIT_V = "val"
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.fn.fnameescape = function(name) return (real_escape(name):gsub("\\%$", "$")) end

  local ok, err = pcall(function()
    for _, name in ipairs({ "$MDEDIT_V.md", "val.md", "+e.md", "ü 100% #1.md" }) do
      vim.fn.writefile({ "# " .. name }, root .. "/" .. name)
    end
    vim.uv.chdir(root)
    local pick
    ---@diagnostic disable-next-line: duplicate-set-field
    picker.select = function(items, _, on_choose)
      for _, item in ipairs(items) do
        if vim.fs.basename(item.file) == pick then return on_choose(item) end
      end
      error("not in the list: " .. pick)
    end
    local openers = {
      link = function(name)
        local target = name:gsub("%%", "%%25"):gsub("#", "%%23")
        require("markdown.handler").open_target(target)
      end,
      table = function(name)
        require("markdown.commands.table_list").open({ path = root .. "/" .. name, start_line = 1 })
      end,
      heading = function(name)
        pick = name
        require("markdown.commands.list").run({ "headings", "cwd" })
      end,
      -- the name as it was typed, relative
      typed = function(name)
        pick = name
        require("markdown.commands.list").run({ "headings", name })
      end,
    }
    for what, open in pairs(openers) do
      for _, name in ipairs({ "$MDEDIT_V.md", "+e.md", "ü 100% #1.md" }) do
        if not (what == "typed" and name:find("$", 1, true)) then
          vim.api.nvim_set_current_buf(vim.fn.bufadd(root .. "/doc.md"))
          local good, why = pcall(open, name)
          local got = vim.fs.basename(vim.api.nvim_buf_get_name(0))
          H.eq(got, name, ("%s: %s"):format(what, good and "opened" or why))
        end
      end
    end
  end)

  vim.fn.fnameescape, picker.select = real_escape, real_select
  vim.env.MDEDIT_V = nil
  vim.uv.chdir(cwd)
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
