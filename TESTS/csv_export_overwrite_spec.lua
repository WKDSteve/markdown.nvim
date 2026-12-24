-- TESTS/csv_export_overwrite_spec.lua -- the CSV export asks before it overwrites an existing file.

return function(H)
  local api = vim.api
  local root = H.tmproot("csv-export-overwrite")
  local file = root .. "/out.csv"
  local function put(lines) vim.fn.writefile(lines, file) end
  local function content(path) return table.concat(vim.fn.readfile(path or file), "\n") end

  local buf = H.scratch("markdown")
  local function fill() api.nvim_buf_set_lines(buf, 0, -1, false, { "| a |", "| --- |", "| 1 |" }) end
  fill()
  local mdtable = require("markdown.commands.mdtable")

  local real_confirm, real_uis = package.loaded["ui.kit.confirm"], api.nvim_list_uis
  local real_notify, cwd = vim.notify, vim.fn.getcwd()
  local dialog ---@type table?
  local said = {}
  package.loaded["ui.kit.confirm"] = { open = function(opts) dialog = opts end }
  api.nvim_list_uis = function() return { {} } end
  vim.notify = function(msg) said[#said + 1] = tostring(msg) end

  local ok, err = pcall(function()
    -- a new file: no question
    H.eq(mdtable.to_csv(buf, file), true, "a new file is written")
    H.eq(dialog, nil, "without a question")
    H.eq(content(), "a\n1", "with the table")

    -- cancelled: Esc and closing answer nil, the button answers its label
    for _, answer in ipairs({ "Cancel", "esc" }) do
      put({ "mine" })
      dialog = nil
      H.eq(mdtable.to_csv(buf, file), false, "nothing is written while the question is open")
      H.ok(dialog and dialog.question:find("out.csv", 1, true), "the question names the file")
      H.eq(dialog.default, "Cancel", "the safe button has the focus")
      H.eq(content(), "mine", "the file waits for the answer")
      dialog.on_answer(answer ~= "esc" and answer or nil)
      H.eq(content(), "mine", "and is kept: " .. answer)
    end

    -- yes: the table and the path of the moment of the question
    vim.cmd.cd(vim.fn.fnameescape(root))
    dialog = nil
    mdtable.to_csv(buf, "out.csv")
    H.ok(dialog, "a relative path is asked about, too")
    vim.fn.mkdir(root .. "/other", "p")
    vim.cmd.cd("other")
    api.nvim_buf_set_lines(buf, 0, -1, false, { "gone" })
    dialog.on_answer("Overwrite")
    H.eq(content(), "a\n1", "the table as it was asked about")
    H.eq(vim.uv.fs_stat(root .. "/other/out.csv"), nil, "nothing in the new working directory")
    fill()

    -- force, and the command with "!"
    put({ "mine" })
    dialog = nil
    H.eq(mdtable.to_csv(buf, file, { force = true }), true, "force writes")
    H.eq(content(), "a\n1", "at once")
    require("markdown.bindings.usrcmds").apply({ buf = buf })
    put({ "mine" })
    vim.cmd("MDTableToCSV! " .. vim.fn.fnameescape(file))
    H.eq(content(), "a\n1", ":MDTableToCSV! writes")
    H.eq(dialog, nil, "neither asks")
    put({ "mine" })
    vim.cmd("MDTableToCSV " .. vim.fn.fnameescape(file))
    H.ok(dialog, "without ! the command asks")

    -- headless: refused, with the way out
    api.nvim_list_uis = function() return {} end
    dialog, said = nil, {}
    H.eq(mdtable.to_csv(buf, file), false, "headless: refused")
    H.eq(dialog, nil, "headless: no question")
    H.eq(content(), "mine", "headless: the file is kept")
    local text = table.concat(said, "\n")
    H.ok(
      text:find("out.csv", 1, true) and text:find("MDTableToCSV!", 1, true),
      "headless: says how"
    )
  end)

  package.loaded["ui.kit.confirm"], api.nvim_list_uis = real_confirm, real_uis
  vim.notify = real_notify
  vim.cmd.cd(vim.fn.fnameescape(cwd))
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
