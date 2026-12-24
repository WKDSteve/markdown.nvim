-- TESTS/csv_export_failed_write_spec.lua -- a CSV export onto a full disk is not reported as done.

return function(H)
  local buf = H.scratch("markdown")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "| a |", "| --- |", "| 1 |" })
  local to_csv = require("markdown.commands.mdtable").to_csv

  -- buffered text goes out in `close`, so that is where a full disk shows on every system
  local open = io.open
  io.open = function()
    return { write = function(self) return self end, close = function() return nil, "disk full" end }
  end
  local ok, answer = pcall(to_csv, buf, "full.csv")
  io.open = open
  -- an error notification raises when headless
  H.ok(not ok or answer == false, "a failed close is a failed export")

  if vim.fn.filewritable("/dev/full") ~= 1 then
    print("n/a  no /dev/full on this system")
    return
  end
  H.eq(to_csv(buf, "/dev/full"), false, "the answer")
end
