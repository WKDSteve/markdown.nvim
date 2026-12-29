-- Feature markdown.link-diagnostics (TESTS/sheets/features.lua): :Markdown links check marks a link to a file that is not
-- there and a heading that is there twice, and takes the marks back.
return {
  id = "markdown.links-check",
  feature = "markdown.link-diagnostics",
  title = "markdown.nvim: dead links are marked",
  engine = "rpc",
  sizes = { { rows = 30, cols = 110 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")]],
      note = "the real setup, a folder of its own",
    },
    {
      lua = [[vim.fn.writefile({ "x" }, _G.dir .. "/there.md")
      _G.marks = function()
        local out = {}
        for _, d in ipairs(vim.diagnostic.get(0)) do out[#out + 1] = d.lnum + 1 end
        table.sort(out)
        return table.concat(out, " ")
      end]],
      note = "a file to link to",
    },
    {
      lua = [[_G.doc("check.md", { "# T", "[a](there.md)", "[b](gone.md)", "[c](https://example.test)", "## Same", "## Same" })]],
      note = "a good link, a dead one, a web address, one heading twice",
    },
    { keys = [[:Markdown links check<CR>]], note = "the command" },
    {
      wait = [[_G.marks() == "3 6"]],
      timeout = 5000,
      note = "the dead link and the second heading",
    },
    {
      keys = [[3G:substitute/gone/there/<CR>6GAy<Esc>:Markdown links check<CR>]],
      note = "both put right, again",
    },
    { wait = [[_G.marks() == ""]], timeout = 5000, note = "no mark is left" },
  },
}
