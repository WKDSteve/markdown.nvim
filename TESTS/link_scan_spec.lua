-- docs/TESTS/link_scan_spec.lua — link extraction from lines (pure).
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local ls = require("markdown.core.link_scan")

  -- a markdown link and a bare URL on one line
  local got = ls.from_line("see [docs](./a.md) and https://example.com here", 5)
  eq(#got, 2, "two links found")
  eq(got[1].kind, "mdlink", "first is mdlink")
  eq(got[1].target, "./a.md", "mdlink target")
  eq(got[1].lnum, 5, "lnum threaded through")
  eq(got[2].kind, "url", "second is bare url")
  eq(got[2].target, "https://example.com", "url target (trailing word not swallowed)")

  -- a URL that is already a link target is not double-reported
  local one = ls.from_line("[site](https://example.com)", 1)
  eq(#one, 1, "link target url not double counted")
  eq(one[1].kind, "mdlink", "kept as mdlink")

  -- no links
  eq(#ls.from_line("just prose, no links", 1), 0, "no links -> empty")

  -- from_lines skips fenced code blocks
  local links = ls.from_lines({
    "```",
    "[hidden](inside.md)",
    "```",
    "[visible](outside.md)",
  })
  eq(#links, 1, "fenced link skipped")
  eq(links[1].target, "outside.md", "only the unfenced link is returned")

  -- a bracket before a link is not part of its text
  local br = ls.from_lines({ "See [Ticket 123] and [docs](https://x.org/a)" })
  eq(#br, 1, "one link after a bare bracket")
  eq(br[1].text, "docs", "link text holds no bracket")
  eq(br[1].target, "https://x.org/a", "link target after a bare bracket")
  eq(br[1].col, 21, "link starts at its own bracket")

  -- balanced parentheses stay in the target
  local par = ls.from_lines({ "[Foo](https://w.org/wiki/Foo_(bar))" })
  eq(#par, 1, "one link with parentheses in its target")
  eq(par[1].target, "https://w.org/wiki/Foo_(bar)", "target keeps balanced parentheses")

  -- a title is not part of the target
  local ti = ls.from_lines({ "[a](https://x.org/b \"Title\") and [c](<d e.md> 'T')" })
  eq(#ti, 2, "two links with titles")
  eq(ti[1].target, "https://x.org/b", "double-quoted title dropped")
  eq(ti[2].target, "d e.md", "angle target keeps its space, title dropped")

  -- links and URLs in a code span are not read
  local cs = ls.from_lines({ "`[x](y.md)` and ``https://a.org`` but [z](w.md)" })
  eq(#cs, 1, "only the link outside the code spans")
  eq(cs[1].target, "w.md", "link outside the code span")
  ok(true, "done")
end
