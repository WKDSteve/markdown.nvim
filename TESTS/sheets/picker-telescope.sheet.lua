-- Live check: `links.picker` / `list.picker = "telescope"` on the real telescope.nvim, opened through lib.nvim.pick.
-- n/a without telescope.nvim and plenary.nvim (no dependencies of markdown.nvim). TESTS/picker_spec.lua checks the
-- call through a stand-in on every machine.
local P = 'dofile(vim.fn.getcwd() .. "/TESTS/support/plugins.lua")'

---Lua that says whether the list shows `text`.
---@param text string
---@return string
local function LISTED(text)
  return ([[(function()
    for _, w in ipairs(vim.api.nvim_list_wins()) do
      local buf = vim.api.nvim_win_get_buf(w)
      if vim.bo[buf].filetype == "TelescopeResults" then
        local lines = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
        return lines:find(%q, 1, true) ~= nil
      end
    end
    return false
  end)()]]):format(text)
end

---@param text string
---@return string
local function GONE(text) return "not " .. LISTED(text) end

return {
  id = "picker.telescope",
  title = "markdown.nvim: links and headings in the real telescope list",
  engine = "rpc",
  sizes = { { rows = 40, cols = 100 } },
  requires = {
    {
      lua = P .. '.have({ "telescope.nvim", "plenary.nvim" })',
      reason = "telescope.nvim or plenary.nvim is not installed here",
    },
    {
      lua = [[type(require("lib.nvim.pick").serves) == "function"]],
      reason = "this lib.nvim has no lib.nvim.pick.serves, the engine cannot be asked for",
    },
  },
  steps = {
    {
      lua = [[vim.opt.shortmess:append("I")
      dofile(vim.fn.getcwd() .. "/TESTS/support/plugins.lua").use({ "telescope.nvim", "plenary.nvim" })
      local root = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(root, "p")
      vim.fn.writefile({ "# One", "", "[ä](a.md) and [b](b.md)", "", "## Zwölf", "tail" }, root .. "/doc.md")
      vim.fn.writefile({ "# file a" }, root .. "/a.md")
      vim.fn.writefile({ "# file b" }, root .. "/b.md")
      vim.cmd.cd(vim.fn.fnameescape(root))
      require("markdown").setup({ links = { picker = "telescope" }, list = { picker = "telescope" } })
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

    { lua = [[vim.cmd("Markdown list")]] },
    { wait = LISTED("Zwölf"), timeout = 15000 },
    {
      lua = [[local buf = vim.fn.bufnr("doc.md")
      vim.api.nvim_buf_set_lines(buf, 0, 0, false, { "new", "" })]],
      note = "two lines come above while the list is open",
    },
    { wait = [[vim.wait(300, function() return false end) or true]] },
    { input = "Zw" },
    { wait = GONE("One"), timeout = 5000 },
    { input = "<CR>" },
    { wait = [[_G.at("doc.md", 7, 0)]], timeout = 5000, note = "the jump follows the heading" },
    { lua = [[vim.cmd("silent undo")]] },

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

    -- <CR> before the list is there: telescope still names the entry of the last list as the selected one
    {
      lua = [[vim.cmd.edit("doc.md")
      vim.api.nvim_win_set_cursor(0, { 3, 1 })
      vim.cmd("Markdown links show")
      vim.api.nvim_input("<CR>")]],
      note = "<CR> is typed before the list is there",
    },
    { wait = [[#vim.api.nvim_list_wins() == 1]], timeout = 5000 },
    { wait = [[vim.wait(300, function() return false end) or true]] },
    { expect = [[_G.at("doc.md", 3, 1)]], note = "nothing is opened" },
  },
  manual = {},
}
