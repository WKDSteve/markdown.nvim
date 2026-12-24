-- TESTS/mdview_names_spec.lua -- `:Markdown mdview` hands the file name to :MDView as one argument.

return function(H)
  local got, ran = nil, 0
  _G.markdown_names_marker = function() ran = ran + 1 end
  vim.api.nvim_create_user_command("MDView", function(o) got = o.fargs end, { nargs = "*" })
  local real_notify = vim.notify
  vim.notify = function() end
  local root = H.tmproot("mdview_names")
  local ok, err = pcall(function()
    local function run(name)
      got = nil
      vim.api.nvim_set_current_buf(vim.api.nvim_create_buf(true, false))
      vim.api.nvim_buf_set_name(0, root .. "/" .. name)
      pcall(require("markdown.commands.mdview").run, {})
      return got
    end
    H.eq((run("plain.md") or {})[1], "start", "an ordinary name is passed on")
    H.eq((run("with ü space.md") or {})[2], vim.api.nvim_buf_get_name(0), "one argument")
    if vim.fn.has("win32") == 0 then
      H.eq(run("line\nlua=markdown_names_marker().md"), nil, "a line break: not passed on")
      H.eq(ran, 0, "and no part of the name is run")
    end
  end)
  vim.notify = real_notify
  _G.markdown_names_marker = nil
  pcall(vim.api.nvim_del_user_command, "MDView")
  require("markdown.commands.preview").set_active(false)
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
