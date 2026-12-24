-- TESTS/literal_name_retarget_spec.lua -- a link to a file renamed to a name with `$` in it gets that name, not the value
-- of the variable.

return function(H)
  local retarget = require("markdown.core.file_refs").retarget
  local resolve = require("markdown.util.path").resolve_from
  local root = H.tmproot("literal_name_retarget")
  vim.env.MDLIT_NEW = "val"
  local ok, err = pcall(function()
    local relative =
      { target = "./old.md#p", fragment = "#p", base_dir = root, had_dot_prefix = true }
    H.eq(retarget(relative, root .. "/$MDLIT_NEW.md"), "./$MDLIT_NEW.md#p", "a relative link")
    local absolute = { target = root .. "/old.md", is_absolute = true }
    H.eq(retarget(absolute, root .. "/$MDLIT_NEW.md"), root .. "/$MDLIT_NEW.md", "an absolute link")
    local inside = { target = "old.md", base_dir = root .. "/$MDLIT_NEW" }
    H.eq(
      retarget(inside, root .. "/$MDLIT_NEW/new.md"),
      "new.md",
      "a note in a folder of such a name"
    )
    H.eq(
      retarget(inside, root .. "/val/new.md"),
      "../val/new.md",
      "which is not the folder of the value"
    )

    -- the written link leads to the renamed file
    for _, name in ipairs({ "$MDLIT_NEW.md", "val.md", "~x.md" }) do
      vim.fn.writefile({ "" }, root .. "/" .. name)
    end
    for _, name in ipairs({ "$MDLIT_NEW.md", "~x.md" }) do
      local link = retarget({ target = "old.md", base_dir = root }, root .. "/" .. name)
      local path = (resolve(link, root) or ""):gsub("\\", "/")
      H.eq(path, root .. "/" .. name, "following " .. link)
    end
  end)
  vim.env.MDLIT_NEW = nil
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
