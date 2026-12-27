-- TESTS/heading_capitalize_umlaut_spec.lua — capitalizing a heading raises the first letter, also when that is an
-- umlaut, and never a letter inside a word.

return function(H)
  local eq = H.eq
  local hf = require("markdown.core.heading_format")
  require("markdown.config").setup({})

  eq(hf.format_title("über uns"), "Über uns", "first: the umlaut")
  eq(hf.format_title("„öl“ im Tank"), "„Öl“ im Tank", "first: behind a quote")
  eq(hf.format_title("Änderungen"), "Änderungen", "first: already capital")
  eq(
    hf.format_title("die änderung – über alles", { capitalize = "title" }),
    "Die Änderung – Über Alles",
    "title case"
  )
  eq(
    hf.format_title("maß und iÖffnung", { capitalize = "title" }),
    "Maß Und iÖffnung",
    "own capitals stay"
  )
end
