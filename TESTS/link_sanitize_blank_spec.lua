-- TESTS/link_sanitize_blank_spec.lua -- blanks before a link target are Markdown, not part of the target: the rewrite
-- on save must not put `./` in front of them.

return function(H)
  local sanitize = require("markdown.core.link_sanitize")

  for line, want in pairs({
    ["[a]( https://example.com )"] = "[a]( https://example.com )",
    ["[a]( #part)"] = "[a]( #part)",
    ["[a]( x.md)"] = "[a]( ./x.md)",
    ["[a]( <my file.md>)"] = "[a]( <./my file.md>)",
  }) do
    H.eq((sanitize.sanitize_line(line)), want, "the blank stays in front of the target")
  end
end
