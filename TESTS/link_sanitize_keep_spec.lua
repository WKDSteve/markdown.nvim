-- TESTS/link_sanitize_keep_spec.lua -- the rewrite on save must not break a link that works: escaped characters,
-- targets in angle brackets, examples in code spans.

return function(H)
  local sanitize = require("markdown.core.link_sanitize")

  for _, line in ipairs({
    [[[a](./foo\(1\).md)]],
    [[[a](./a\_b.md)]],
    [[[a](<./my file.md>)]],
    "write `[a](b.md)` for a link",
    "``[a](b.md)`` too",
  }) do
    H.eq(sanitize.sanitize_line(line), line, "stays as it is")
  end

  for line, want in pairs({
    ["[a](<my file.md>)"] = "[a](<./my file.md>)",
    [ [[[a](foo\(1\).md)]] ] = [[[a](./foo\(1\).md)]],
    [ [[[a](dir\sub\x.md "a \ title")]] ] = [[[a](./dir/sub/x.md "a \ title")]],
    [ [[[a](.\.github\x.md)]] ] = "[a](./.github/x.md)",
    ["[a](<my (1).md>) [b](c(1).md)"] = "[a](<./my (1).md>) [b](./c(1).md)",
    ["`x` [a](b.md)"] = "`x` [a](./b.md)",
  }) do
    H.eq(sanitize.sanitize_line(line), want, "the path is normalized, nothing else")
  end
end
