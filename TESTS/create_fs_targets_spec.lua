-- TESTS/create_fs_targets_spec.lua -- `create fs` makes files for links to files only.

return function(H)
  local root = H.tmproot("mdnvim_createtargets")
  vim.fn.writefile({
    "[a](new.md#part) [t](tel:+43123) [m](mailto:a@b.c) `[c](code.md)`",
    "```md",
    "[f](fence.md)",
    "```",
  }, root .. "/doc.md")
  vim.cmd.edit(vim.fn.fnameescape(root .. "/doc.md"))
  local create = require("markdown.commands.create")
  create.run({ "fs" })
  create.run({ "fs" }, { range = 2, line1 = 3, line2 = 3 })
  local names = vim.fn.readdir(root)
  vim.cmd("silent! bwipeout!")
  vim.fn.delete(root, "rf")
  H.eq(table.concat(names, " "), "doc.md new.md", "files in the folder")

  -- only the link is decoded, not the folder of the note
  root = H.tmproot("mdnvim_createfolder")
  vim.fn.mkdir(root .. "/a%20b", "p")
  vim.fn.writefile({ "[a](my%20note.md)" }, root .. "/a%20b/doc.md")
  vim.cmd.edit(vim.fn.fnameescape(root .. "/a%20b/doc.md"))
  create.run({ "fs" })
  local folders, inside = vim.fn.readdir(root), vim.fn.readdir(root .. "/a%20b")
  vim.cmd("silent! bwipeout!")
  vim.fn.delete(root, "rf")
  H.eq(table.concat(folders, "|"), "a%20b", "no second folder")
  H.eq(table.concat(inside, "|"), "doc.md|my note.md", "the file stands next to the note")
end
