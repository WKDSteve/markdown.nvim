-- TESTS/links_create_empty_spec.lua -- `links create` over a folder without files has nothing to copy: the clipboard
-- keeps what it holds.

return function(H)
  local clipboard = require("markdown.util.clipboard")
  local links = require("markdown.commands.markdown_links")
  local root = H.tmproot("links-create-empty")

  local real, copies = clipboard.copy, 0
  clipboard.copy = function()
    copies = copies + 1
    return true
  end
  local ok, err = pcall(links.run, { root })
  clipboard.copy = real

  H.ok(ok, err)
  H.eq(copies, 0, "nothing is copied")
end
