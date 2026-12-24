-- TESTS/loaded_buffer_spec.lua -- a command over files works on the file it was given, not on an open buffer whose name
-- only contains that path.

return function(H)
  local root = H.tmproot("mdnvim_loadedbuffer")
  local bold = { "[a](b) **x**" }
  vim.fn.writefile(bold, root .. "/a.md")
  vim.fn.writefile(bold, root .. "/a.md.bak")
  vim.cmd.edit(vim.fn.fnameescape(root .. "/a.md.bak"))
  local backup = vim.api.nvim_get_current_buf()

  local ok, err = pcall(function()
    H.eq(require("markdown.core.link_sanitize").path(root .. "/a.md"), 1, "one link")
    H.eq(
      require("markdown.core.body_format").format_path(root .. "/a.md", { "strip-bold" }),
      1,
      "one line"
    )
    H.eq(vim.fn.readfile(root .. "/a.md")[1], "[a](./b) x", "the file was changed")
    H.eq(vim.api.nvim_buf_get_lines(backup, 0, -1, false)[1], bold[1], "the open backup was not")

    vim.cmd.edit(vim.fn.fnameescape(root .. "/a.md"))
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "[c](d)" })
    require("markdown.core.link_sanitize").path(root .. "/a.md")
    H.eq(
      vim.api.nvim_buf_get_lines(0, 0, -1, false)[1],
      "[c](./d)",
      "an open file is changed in its buffer"
    )
    H.eq(vim.fn.readfile(root .. "/a.md")[1], "[a](./b) x", "and not on disk")
  end)
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
