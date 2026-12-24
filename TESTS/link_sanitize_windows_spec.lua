-- TESTS/link_sanitize_windows_spec.lua -- which backslash of a link target is a separator and which an escape, and code
-- spans on a task line.

return function(H)
  local sanitize = require("markdown.core.link_sanitize").sanitize_line
  for _, case in ipairs({
    { [=[[a](docs\_internal\x.md)]=], "[a](./docs/_internal/x.md)", "a folder that starts with _" },
    { [=[[a](.\_index.md)]=], "[a](./_index.md)", "directly behind the dot" },
    { [=[[a](\\srv\share\x.md)]=], "[a](//srv/share/x.md)", "a network path" },
    { [=[[a](./foo\_bar.md)]=], [=[[a](./foo\_bar.md)]=], "an escape" },
    { "- [ ] see `[a](b.md)`", "- [ ] see `[a](b.md)`", "an example on a task line" },
    { "- [ ] `[a](b.md)` [c](d.md)", "- [ ] `[a](b.md)` [c](./d.md)", "and a link behind it" },
  }) do
    H.eq((sanitize(case[1])), case[2], case[3])
  end
end
