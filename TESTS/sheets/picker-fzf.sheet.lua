-- Live check: `links.picker` / `list.picker = "fzf"` on the real fzf-lua and fzf, opened through lib.nvim.pick.
-- n/a without fzf-lua (no dependency of markdown.nvim) or the fzf program. TESTS/picker_spec.lua checks the call
-- through a stand-in on every machine.
local P = 'dofile(vim.fn.getcwd() .. "/TESTS/support/plugins.lua")'

---The text fzf draws, "" while there is no terminal: a wait ends at the first error, so it must not raise.
local SCREEN = [[(function()
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(w)
    if vim.bo[buf].buftype == "terminal" then
      return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    end
  end
  return ""
end)()]]

---Lua that says whether the list shows `text`.
---@param text string
---@return string
local function LISTED(text) return ("%s:find(%q, 1, true) ~= nil"):format(SCREEN, text) end

---@param text string
---@return string
local function GONE(text) return ("%s:find(%q, 1, true) == nil"):format(SCREEN, text) end

return {
  id = "picker.fzf",
  title = "markdown.nvim: links and headings in the real fzf-lua list",
  engine = "rpc",
  sizes = { { rows = 40, cols = 100 } },
  requires = {
    { lua = [[vim.fn.executable("fzf") == 1]], reason = "the fzf program is not on PATH" },
    { lua = P .. '.have({ "fzf-lua" })', reason = "fzf-lua is not installed here" },
    {
      lua = [[type(require("lib.nvim.pick").serves) == "function"]],
      reason = "this lib.nvim has no lib.nvim.pick.serves, the engine cannot be asked for",
    },
  },
  steps = {
    {
      lua = [[vim.opt.shortmess:append("I")
      dofile(vim.fn.getcwd() .. "/TESTS/support/plugins.lua").use({ "fzf-lua" })
      -- fzf-lua starts an RPC server when it loads; below the nested temp dirs of a suite run the socket path is too
      -- long for a Unix socket, so it gets a short one first; the last step removes it
      if vim.fn.has("win32") == 0 then
        vim.g.fzf_lua_server = vim.fn.serverstart("/tmp/markdown-fzf-" .. vim.fn.getpid())
      end
      local root = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(root, "p")
      vim.fn.writefile({ "# One", "", "[ä](a.md) and [b](b.md)", "", "## Zwölf", "tail" }, root .. "/doc.md")
      vim.fn.writefile({ "# file a" }, root .. "/a.md")
      vim.fn.writefile({ "# file b" }, root .. "/b.md")
      vim.cmd.cd(vim.fn.fnameescape(root))
      require("markdown").setup({ links = { picker = "fzf" }, list = { picker = "fzf" } })
      vim.cmd.edit("doc.md")
      vim.api.nvim_win_set_cursor(0, { 3, 1 })
      _G.at = function(name, line, col)
        local pos = vim.api.nvim_win_get_cursor(0)
        return vim.fn.expand("%:t") == name and pos[1] == line and pos[2] == col
          and #vim.api.nvim_list_wins() == 1 and vim.fn.mode() == "n"
      end]],
      note = "doc.md with two headings and two links, the cursor before a character of two bytes",
    },

    { lua = [[vim.cmd("Markdown list")]], note = "the headings" },
    { wait = LISTED("Zwölf"), timeout = 15000, note = "both are listed" },
    { wait = [[vim.wait(300, function() return false end) or true]] },
    { input = "<C-c>", note = "dismissed" },
    {
      wait = [[_G.at("doc.md", 3, 1)]],
      timeout = 5000,
      note = "the cursor is where it was, in Normal mode",
    },

    { lua = [[vim.cmd("Markdown list")]] },
    { wait = LISTED("Zwölf"), timeout = 15000 },
    { wait = [[vim.wait(300, function() return false end) or true]] },
    { input = "Zw" },
    { wait = GONE("One"), timeout = 5000, note = "typing narrows the list" },
    { input = "<CR>" },
    { wait = [[_G.at("doc.md", 5, 0)]], timeout = 5000, note = "a choice jumps to the heading" },

    { lua = [[vim.cmd("Markdown links show")]], note = "the links" },
    { wait = LISTED("(b.md)"), timeout = 15000 },
    { wait = [[vim.wait(300, function() return false end) or true]] },
    { input = "b.md" },
    { wait = GONE("(a.md)"), timeout = 5000 },
    { input = "<CR>" },
    {
      wait = [[_G.at("b.md", 1, 0)]],
      timeout = 5000,
      note = "a choice opens the file in the window",
    },
    {
      lua = [[if vim.g.fzf_lua_server then vim.fn.serverstop(vim.g.fzf_lua_server) end]],
      note = "the socket goes: the child editor is ended from outside and would leave it",
    },
  },
  manual = {},
}
