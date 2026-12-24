-- TESTS/csv_export_failed_write_spec.lua -- a CSV export onto a full disk is not reported as done.

return function(H)
  if vim.fn.filewritable("/dev/full") ~= 1 then return end
  local buf = H.scratch("markdown")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "| a |", "| --- |", "| 1 |" })
  H.eq(require("markdown.commands.mdtable").to_csv(buf, "/dev/full"), false, "the answer")
end
