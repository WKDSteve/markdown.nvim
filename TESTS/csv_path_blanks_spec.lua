-- TESTS/csv_path_blanks_spec.lua -- the path of a CSV command is the rest of the line, never its first word.
--
-- `:MDTableToCSV! my table.csv` must write "my table.csv" and leave the file "my" alone; `:MDTableFromCSV` reads the
-- file that was named. Real commands, real files in a temporary folder.

return function(H)
  local api = vim.api
  local root = vim.fs.normalize(vim.fn.tempname())
  vim.fn.mkdir(root, "p")
  local cwd = vim.fn.getcwd()
  local notify = vim.notify
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.notify = function() end

  local function write(name, text)
    local f = assert(io.open(root .. "/" .. name, "wb"))
    f:write(text)
    f:close()
  end
  local function content(name)
    local f = io.open(root .. "/" .. name, "rb")
    if not f then return nil end
    local text = f:read("*a")
    f:close()
    return text
  end

  local buf = api.nvim_create_buf(true, true)
  local ok, err = pcall(function()
    vim.cmd.cd(vim.fn.fnameescape(root))
    api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype = "markdown"
    require("markdown.bindings.usrcmds").apply({ buf = buf })
    api.nvim_buf_set_lines(buf, 0, -1, false, { "| a |", "|---|", "| 1 |" })
    api.nvim_win_set_cursor(0, { 3, 2 })

    write("my", "mine")
    vim.cmd("MDTableToCSV! my  table.csv")
    H.eq(content("my"), "mine", "the file of the first word is left alone")
    H.eq(
      (content("my  table.csv") or ""):gsub("\r", ""),
      "a\n1\n",
      "the named file is written, blanks as typed"
    )

    write("my", "wrong\nx\n")
    api.nvim_buf_set_lines(buf, 0, -1, false, { "" })
    api.nvim_win_set_cursor(0, { 1, 0 })
    vim.cmd("MDTableFromCSV my  table.csv")
    local text = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    H.ok(
      text:find("| a", 1, true) and not text:find("wrong", 1, true),
      "the named file is read: " .. text
    )
  end)

  vim.notify = notify
  vim.cmd.cd(vim.fn.fnameescape(cwd))
  vim.fn.delete(root, "rf")
  pcall(api.nvim_buf_delete, buf, { force = true })
  H.ok(ok, tostring(err))
end
