-- TESTS/latex_bracket_cell_spec.lua -- a LaTeX table keeps a first cell that starts with `[`.

return function(H)
  local registry = require("markdown.tables.registry")
  local tbl = registry.from_strings({ "A", "B" }, { { "[x]", "1" }, { "[y] z", "2" } })
  local out = registry.render("latex", tbl)
  local _, rows = registry.strings(registry.find(out, { formats = { "latex" } })[1])
  H.eq(rows[1][1], "[x]", "behind a rule: " .. table.concat(out, " / "))
  H.eq(rows[2][1], "[y] z", "behind a row")
end
