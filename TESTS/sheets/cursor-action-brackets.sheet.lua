-- Round acceptance of `ma` and the double-click on a bare parenthesis (task
-- markdown.nvim/abnahme-runde-markdown-nvim-im-echten-editor): in the real editor with the real setup, a
-- parenthesis that names a file which exists beside the open one is opened with `:edit` by `ma`, and a
-- parenthesis that is only prose (`(v1.2)`, `(example.com)`) is left alone by the double-click: nothing opens and
-- no message comes. The system opener is a recording stand-in (a `lua` step replaces `markdown.util.platform.open`).
return {
  id = "handler.cursor-action-brackets",
  feature = "markdown.cursor-action",
  title = "markdown.nvim: ma opens a parenthesis that names an existing file, a double-click in prose parentheses does nothing",
  task = "markdown.nvim/abnahme-runde-markdown-nvim-im-echten-editor",
  engine = "rpc",
  sizes = { { rows = 10, cols = 100 } },
  files = {
    ["note.md"] = { "See (docs/other.md) and the version (v1.2) or the site (example.com) here." },
    ["docs/other.md"] = "# Other",
  },
  steps = {
    { lua = 'vim.opt.shortmess:append("I")' },
    {
      lua = 'require("markdown").setup({})',
      note = "the real setup (keymaps ma and <2-LeftMouse>)",
    },
    {
      lua = [[_G.opened = {}
      require("markdown.util.platform").open = function(target)
        _G.opened[#_G.opened + 1] = target
        return true
      end
      vim.o.swapfile = false
      vim.o.mouse = "a"
      vim.cmd.edit(vim.fn.fnameescape(vim.g.testing_files .. "/note.md"))
      _G.note = vim.api.nvim_get_current_buf()
      vim.cmd("messages clear")]],
      note = "the note is open; the system opener records instead of starting a browser",
    },
    {
      lua = [[local line = vim.api.nvim_get_current_line()
      vim.api.nvim_win_set_cursor(0, { 1, (line:find("docs/other.md", 1, true)) })]],
      note = "cursor inside the bare parenthesis (docs/other.md)",
    },
    { keys = "ma", note = "ma" },
    {
      wait = [[vim.api.nvim_buf_get_name(0):find("other.md", 1, true) ~= nil]],
      note = "the file is opened with :edit",
    },
    { expect = [[#_G.opened == 0]], note = "not handed to the system opener" },
    { lua = [[vim.api.nvim_set_current_buf(_G.note)]], note = "back to the note" },
    {
      lua = [[local function click(needle)
        vim.api.nvim_win_set_cursor(0, { 1, 0 })
        vim.cmd("redraw")
        local col = vim.api.nvim_get_current_line():find(needle, 1, true) + 1
        local pos = vim.fn.screenpos(0, 1, col)
        for _ = 1, 2 do
          vim.api.nvim_input_mouse("left", "press", "", 0, pos.row - 1, pos.col - 1)
          vim.api.nvim_input_mouse("left", "release", "", 0, pos.row - 1, pos.col - 1)
        end
      end
      _G.click = click
      click("(v1.2)")]],
      note = "double-click inside (v1.2)",
    },
    { lua = [[vim.wait(300)]], note = "a moment for anything the clicks would start" },
    { lua = [[_G.click("(example.com)")]], note = "double-click inside (example.com)" },
    { lua = [[vim.wait(300)]], note = "a moment for anything the clicks would start" },
    { expect = [[#_G.opened == 0]], note = "nothing was handed to the opener" },
    { expect = [[vim.api.nvim_get_current_buf() == _G.note]], note = "and no file was opened" },
    {
      expect = [[vim.trim(vim.fn.execute("messages")) == ""]],
      note = "no message came",
    },
  },
  manual = {
    "In the original file of the report (the paragraph with (TCShell.exe ...) and two links) the same keys behave the same",
  },
}
