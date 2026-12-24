-- TESTS/tableview_file_bytes_spec.lua -- `:w` in the table view of a file on disk keeps its line endings, its byte order
-- mark and a missing final newline.

return function(H)
  require("markdown.config").setup({})
  local renderer = require("markdown.tableview.renderer")
  local path = vim.fn.tempname() .. ".md"
  local bom = "\239\187\191"
  local fh = assert(io.open(path, "wb"))
  fh:write(bom .. "x\r\n\r\n| a | b |\r\n| --- | --- |\r\n| 1 | 2 |\r\nend")
  fh:close()

  renderer.render_tables(require("markdown.tableview.parser").get_tables_from_file(path), {})
  renderer.write_back()
  renderer.close_view()

  fh = assert(io.open(path, "rb"))
  local bytes = fh:read("a")
  fh:close()
  os.remove(path)
  H.eq(bytes:sub(1, 8), bom .. "x\r\n\r\n", "start")
  H.eq(bytes:sub(-6), "|\r\nend", "end")
  H.eq(select(2, bytes:gsub("[^\r]\n", "")), 0, "no bare line feed: " .. vim.inspect(bytes))
end
