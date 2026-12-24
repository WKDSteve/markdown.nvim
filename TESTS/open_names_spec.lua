-- TESTS/open_names_spec.lua -- a link to a file opens the file of that name, whatever characters are in it.

return function(H)
  local eq = H.eq
  local root = H.tmproot("open_names")
  local windows = vim.fn.has("win32") == 1
  local ran = 0
  _G.markdown_names_marker = function() ran = ran + 1 end
  local names = {
    "with space.md",
    "ü ä.md",
    "a~b.md",
    "`x`.md",
    "it's $(x) #1 [a] {b,c}.md",
    "-d.md",
    "+e.md",
  }
  if not windows then
    vim.list_extend(names, { 'q"*?|<.md', "line\nlua=markdown_names_marker().md" })
  end
  local ok, err = pcall(function()
    vim.api.nvim_set_current_buf(vim.fn.bufadd(root .. "/doc.md"))
    for _, name in ipairs(names) do
      assert(io.open(root .. "/" .. name, "w")):close()
      local link = name:gsub("[^%w%.]", function(ch) return ("%%%02X"):format(ch:byte()) end)
      local good, why = pcall(require("markdown.handler").open_target, link)
      eq(good, true, "no error for " .. vim.inspect(name) .. ": " .. tostring(why))
      eq(vim.fs.basename(vim.api.nvim_buf_get_name(0)), name, "the file of that name is open")
    end
    eq(ran, 0, "no part of a name is run")
  end)
  _G.markdown_names_marker = nil
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
