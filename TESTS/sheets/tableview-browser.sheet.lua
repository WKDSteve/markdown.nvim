-- `:Markdown table view browser` writes the table under the cursor as an HTML page and hands that file to the system
-- opener chain of `markdown.util.platform` (rundll32 on Windows, `vim.ui.open` -> xdg-open / open elsewhere). The
-- openers are recording stand-ins (`fakes`): the sheet proves the page was written and handed over, not that a browser
-- shows it. On Windows lib.nvim starts explorer.exe or rundll32.exe by its full path, which is no stand-in's name:
-- fixtures/windows_stand_in_argv.lua sends both to theirs.
local OPENERS = [[{ "explorer", "rundll32", "xdg-open", "open" }]]

return {
  id = "tableview.browser",
  feature = "markdown.tableview",
  task = "markdown.nvim/abnahme-runde-markdown-nvim-im-echten-editor",
  title = "markdown.nvim: :Markdown table view browser opens the table as an HTML page",
  engine = "rpc",
  sizes = { { rows = 12, cols = 100 } },
  fakes = { "explorer", "rundll32", "xdg-open", "open" },
  steps = {
    { lua = 'vim.opt.shortmess:append("I")' },
    { lua = 'require("markdown").setup({})', note = "the real setup (tableview commands)" },
    {
      lua = [[if vim.fn.has("win32") == 1 then
        local path = vim.fn.getcwd() .. "/TESTS/sheets/fixtures/windows_stand_in_argv.lua"
        assert(load(table.concat(vim.fn.readfile(path), "\n"), "=windows stand-in argv"))({ "explorer", "rundll32" })
      end]],
      note = "Windows: the programs by the name of their stand-in",
    },
    {
      lua = [[vim.o.swapfile = false
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "| Name | Qty |", "| --- | --- |", "| apple | 3 |", "| pear | 12 |" })
      vim.bo.filetype = "markdown"
      vim.api.nvim_win_set_cursor(0, { 3, 2 })]],
      note = "a buffer with one pipe table, cursor in it",
    },
    { keys = ":Markdown table view browser<CR>", note = ":Markdown table view browser" },
    {
      wait = ([[(function()
        local fp = require("testing.fake_programs")
        local n = 0
        for _, p in ipairs(%s) do n = n + #fp.read(vim.env.TESTING_FAKES, p) end
        return n == 1
      end)()]]):format(OPENERS),
      note = "one opener was started",
    },
    {
      expect = ([[(function()
        local fp = require("testing.fake_programs")
        for _, p in ipairs(%s) do
          local calls = fp.read(vim.env.TESTING_FAKES, p)
          if #calls == 1 then
            local page = calls[1].argv[#calls[1].argv]:gsub('"', "") -- explorer gets its path in quotes
            if not page:match("tableview_[%%w_]+%%.html$") then error(p .. " got " .. page, 0) end
            local html = table.concat(vim.fn.readfile(page), "\n")
            if not (html:find("apple", 1, true) and html:find("pear", 1, true)) then error("page lacks the rows", 0) end
            return true
          end
        end
        return false
      end)()]]):format(OPENERS),
      note = "the opener got the written page, and it holds the table's rows",
    },
    {
      lua = [[_G.openers = function()
        local fp = require("testing.fake_programs")
        local list = {}
        for _, p in ipairs({ "explorer", "rundll32", "xdg-open", "open" }) do
          for _, c in ipairs(fp.read(vim.env.TESTING_FAKES, p)) do list[#list + 1] = (c.argv[#c.argv]:gsub('"', "")) end
        end
        return list
      end
      vim.api.nvim_buf_set_lines(0, 3, 4, false, { "| pear | 99 |" })
      vim.api.nvim_win_set_cursor(0, { 3, 2 })]],
      note = "the table is changed in the buffer (pear 12 -> 99)",
    },
    { keys = ":Markdown table view browser<CR>", note = "the command again" },
    {
      expect = [[(function()
        local page = require("markdown.tableview.views.browser_session")._fixed_path("basic")
        local html = table.concat(vim.fn.readfile(page), "\n")
        return html:find("99", 1, true) ~= nil and html:find("window.location.reload", 1, true) ~= nil
      end)()]],
      note = "the same page now holds the new row and reloads itself, so the open tab follows",
    },
    { lua = [[vim.wait(700)]], note = "a moment for an opener that would be started" },
    { expect = [[#_G.openers() == 1]], note = "no second opener was started: no second tab" },
    { keys = ":Markdown table view browsernice<CR>", note = ":Markdown table view browsernice" },
    {
      wait = [[#_G.openers() == 2]],
      note = "the styled version starts one opener of its own",
    },
    {
      expect = [[(function()
        local list = _G.openers()
        return list[1]:match("tableview_basic%.html$") ~= nil and list[2]:match("tableview_niceified%.html$") ~= nil
      end)()]],
      note = "with its own page, apart from the plain one",
    },
    { keys = ":Markdown table view browser reopen<CR>", note = "reopen" },
    { wait = [[#_G.openers() == 3]], note = "reopen forces a new tab on purpose" },
  },
  manual = {
    "Once in the real editor: :Markdown table view browser shows the table in the default browser, the open tab shows a changed table within about 2 s, and :Markdown table view browsernice shows the styled page in a tab of its own",
  },
}
