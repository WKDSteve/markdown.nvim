-- TESTS/literal_name_link_count_spec.lua -- DD in a repository whose folder is really called `$NAME`, with the variable
-- set: the other links are counted there, not in the folder the value names.

return function(H)
  local root = H.tmproot("literal_name_link_count")
  vim.env.MDLIT_COUNT = "val"
  local cwd = vim.uv.cwd()
  local real_confirm = package.loaded["ui.kit.confirm"]
  local asked
  package.loaded["ui.kit.confirm"] = { open = function(o) asked = o end }
  local ok, err = pcall(function()
    for _, repo in ipairs({ "$MDLIT_COUNT", "val" }) do
      vim.fn.mkdir(root .. "/" .. repo .. "/.git", "p")
      vim.fn.mkdir(root .. "/" .. repo .. "/sub", "p")
      vim.fn.writefile({ "# F" }, root .. "/" .. repo .. "/f.md")
    end
    vim.fn.mkdir(root .. "/elsewhere", "p")
    vim.uv.chdir(root .. "/elsewhere")
    local lit = root .. "/$MDLIT_COUNT"
    vim.fn.writefile({ "[f](f.md)" }, lit .. "/one.md")
    vim.fn.writefile({ "[f](../f.md)" }, lit .. "/sub/two.md")
    vim.api.nvim_set_current_buf(vim.fn.bufadd(lit .. "/one.md"))
    require("markdown.core.link_delete").run(0)
    H.ok(vim.wait(10000, function() return asked ~= nil end), "the dialog opens")
    H.ok(asked.question:find("1 other link", 1, true), "the other link: " .. asked.question)
    asked.on_answer(true)
    H.eq(vim.uv.fs_stat(lit .. "/f.md"), nil, "the linked file is deleted")
    H.ok(vim.uv.fs_stat(root .. "/val/f.md"), "the one in the folder of the value is not")
  end)
  package.loaded["ui.kit.confirm"] = real_confirm
  vim.env.MDLIT_COUNT = nil
  vim.uv.chdir(cwd)
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
