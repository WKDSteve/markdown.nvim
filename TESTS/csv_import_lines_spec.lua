-- TESTS/csv_import_lines_spec.lua -- CSV import: a quoted cell over several lines is one cell, and the CR of a CRLF
-- file is not part of the last one.

return function(H)
  local from_csv = require("markdown.core.table_wrap").from_csv
  ---@param lines string[]
  ---@return string
  local function parsed(lines)
    return table.concat(
      vim.tbl_map(function(r) return table.concat(r, "|") end, from_csv(lines)),
      "/"
    )
  end
  H.eq(parsed({ 'a,"x', 'y",c', "d,e,f" }), "a|x y|c/d|e|f", "one cell over two lines")
  H.eq(parsed({ "a,b\r", "c,d\r" }), "a|b/c|d", "CRLF")
  local bom = "\239\187\191"
  H.eq(
    parsed({ bom .. "a,b", "c,d" }),
    "a|b/c|d",
    "a byte order mark is not part of the first cell"
  )
  H.eq(parsed({ bom .. [["a",b]] }), "a|b", "also in front of a quoted cell")
  local records = require("markdown.tables.formats.csv").records
  H.eq(records(bom .. "a,b", ",")[1][1], "a", "and for `table convert from=csv`")
  H.eq(parsed({ 'a,"x', "b,c" }), "a|x/b|c", "a quote that is never closed")
  H.eq(
    parsed({ '5" pipe,1', '6" pipe,2' }),
    "5 pipe,1/6 pipe,2",
    "a quote inside a cell does not join rows"
  )

  -- a stray quote in front of a long file: read once, not once per line
  local long = { 'a,"open' }
  for i = 2, 20000 do
    long[i] = "some text,more text,a third cell"
  end
  local t = vim.uv.hrtime()
  H.eq(#from_csv(long), 20000, "a row per line")
  H.ok((vim.uv.hrtime() - t) / 1e9 < 20, "in linear time")
end
