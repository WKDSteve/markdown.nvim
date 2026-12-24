-- TESTS/literal_name_export_spec.lua -- `export pdf val.md` next to an edited `$NAME.md` (NAME=val) exports val.md, not
-- the buffer.

return function(H)
  local root = H.tmproot("literal_name_export")
  vim.env.MDLIT_PDF = "val"
  local real, call = package.loaded.pdfport, nil
  package.loaded.pdfport = {
    can_create = function() return true end,
    create = function(o) call = o end,
  }
  local ok, err = pcall(function()
    vim.fn.writefile({ "mine" }, root .. "/$MDLIT_PDF.md")
    vim.fn.writefile({ "other" }, root .. "/val.md")
    vim.api.nvim_set_current_buf(vim.fn.bufadd(root .. "/$MDLIT_PDF.md"))
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved" })
    local export = require("markdown.commands.export")
    export.run({ "pdf", root .. "/val.md" })
    H.eq(call.bufnr, nil, "not the text of the buffer")
    H.eq(call.inputs and call.inputs[1], root .. "/val.md", "the named file")
    export.run({ "pdf", root .. "/$MDLIT_PDF.md" })
    H.eq(call.inputs and call.inputs[1], root .. "/val.md", "a typed variable is expanded")
    export.run({ "pdf" })
    H.eq(call.output, root .. "/$MDLIT_PDF.pdf", "without a path: next to the file of the buffer")
  end)
  package.loaded.pdfport = real
  vim.env.MDLIT_PDF = nil
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
