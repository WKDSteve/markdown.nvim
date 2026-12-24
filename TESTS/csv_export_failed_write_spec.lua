-- TESTS/csv_export_failed_write_spec.lua -- a CSV export onto a full disk is not reported as done.

return function(H)
  local buf = H.scratch("markdown")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "| a |", "| --- |", "| 1 |" })
  local to_csv = require("markdown.commands.mdtable").to_csv

  -- buffered text goes out in `close`, so that is where a full disk shows on every system
  local open, real_notify, said = io.open, vim.notify, {}
  vim.notify = function(msg) said[#said + 1] = tostring(msg) end
  io.open = function()
    return { write = function(self) return self end, close = function() return nil, "disk full" end }
  end
  local ok, answer = pcall(to_csv, buf, "full.csv")
  io.open, vim.notify = open, real_notify
  H.ok(ok, tostring(answer))
  H.eq(answer, false, "a failed close is a failed export")
  H.eq(#said, 1, "with one message")
  H.ok(tostring(said[1]):find("disk full", 1, true), "that names the reason")

  if vim.fn.filewritable("/dev/full") ~= 1 then
    print("n/a  no /dev/full on this system")
    return
  end
  H.eq(to_csv(buf, "/dev/full"), false, "the answer")
end
