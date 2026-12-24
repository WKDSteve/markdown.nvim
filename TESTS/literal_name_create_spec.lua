-- TESTS/literal_name_create_spec.lua -- `create fs` for links with a `$NAME` in them: the literal name first, then the
-- variable, as when the link is followed.

return function(H)
  local root = H.tmproot("literal_name_create")
  local notes = root .. "/notes"
  vim.env.MDLIT_V, vim.env.MDLIT_DIR = "val", notes
  local create = require("markdown.commands.create")
  local ok, err = pcall(function()
    local function run(name, links)
      local dir = root .. "/" .. name
      vim.fn.mkdir(dir, "p")
      vim.api.nvim_set_current_buf(vim.fn.bufadd(dir .. "/doc.md"))
      vim.api.nvim_buf_set_lines(0, 0, -1, false, links)
      create.run({ "fs" })
      local names = vim.fn.readdir(dir)
      table.sort(names)
      return table.concat(names, " ")
    end
    H.eq(
      run("a", { "[v]($MDLIT_V.md) [w](${MDLIT_V}.txt#part)" }),
      "$MDLIT_V.md ${MDLIT_V}.txt",
      "a name"
    )
    H.eq(run("b", { "[v]($MDLIT_V/x.md)" }), "$MDLIT_V", "a folder below the note")

    -- a variable that is meant: its value names a folder
    H.eq(run("c", { "[n]($MDLIT_DIR/sub/n.md)" }), "", "nothing next to the note")
    H.ok(vim.uv.fs_stat(notes .. "/sub/n.md"), "the file is in the folder of the variable")

    -- a folder that has the literal name comes first
    vim.fn.mkdir(root .. "/d/$MDLIT_DIR", "p")
    run("d", { "[n]($MDLIT_DIR/deep/m.md)" })
    H.ok(vim.uv.fs_stat(root .. "/d/$MDLIT_DIR/deep/m.md"), "in the folder of that name")
    H.eq(vim.uv.fs_stat(notes .. "/deep"), nil, "not in the one of the value")

    -- the link already leads to a file: nothing to create
    vim.fn.mkdir(root .. "/e", "p")
    vim.fn.writefile({ "mine" }, root .. "/e/val.md")
    H.eq(run("e", { "[v]($MDLIT_V.md)" }), "val.md", "following it opens val.md")

    -- a note in a folder that is really called so
    H.eq(run("$MDLIT_V", { "[x](x.md)" }), "x.md", "next to the note")
    H.eq(vim.uv.fs_stat(root .. "/val"), nil, "not in a folder of the value")
  end)
  vim.env.MDLIT_V, vim.env.MDLIT_DIR = nil, nil
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
