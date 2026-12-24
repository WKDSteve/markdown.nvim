-- TESTS/literal_name_md_walk_spec.lua -- `scope=cwd` in a folder that is really called `$NAME`, with the variable set,
-- takes the files of that folder. What the user types is expanded, once.

return function(H)
  local root = H.tmproot("literal_name_md_walk")
  vim.env.MDLIT_WALK = "val"
  vim.env.MDLIT_ROOT = root
  local cwd = vim.uv.cwd()
  local table_md = { "|a|b|", "|-|-|", "|long cell|2|" }
  local function text(path) return table.concat(vim.fn.readfile(root .. path), "\n") end
  local ok, err = pcall(function()
    for dir, name in pairs({ ["/$MDLIT_WALK"] = "mine", ["/val"] = "other" }) do
      vim.fn.mkdir(root .. dir .. "/sub", "p")
      vim.fn.writefile(table_md, root .. dir .. "/same.md")
      vim.fn.writefile(table_md, root .. dir .. "/sub/" .. name .. ".md")
    end
    local files = require("markdown.util.md_files").collect(root .. "/$MDLIT_WALK")
    H.eq(
      table.concat(files, " "),
      root .. "/$MDLIT_WALK/same.md " .. root .. "/$MDLIT_WALK/sub/mine.md",
      "the files of the folder itself"
    )

    vim.uv.chdir(root .. "/$MDLIT_WALK")
    require("markdown.core.table_fmt").format_tables_in_scope({ scope = "cwd" })
    local before = table.concat(table_md, "\n")
    H.ok(text("/$MDLIT_WALK/sub/mine.md") ~= before, "scope=cwd formats the file of the folder")
    H.eq(text("/val/sub/other.md"), before, "and leaves the other folder alone")

    -- typed by the user: `$NAME` is a variable, and what it gives is not expanded again
    local scope = require("markdown.util.scope")
    local typed = scope.resolve("$MDLIT_ROOT/val")
    H.eq(typed and #typed.paths, 2, "a typed variable is expanded")
    vim.env.MDLIT_ONCE = root .. "/$MDLIT_WALK"
    local once = scope.resolve("$MDLIT_ONCE/sub/mine.md")
    H.eq(once and once.paths[1], root .. "/$MDLIT_WALK/sub/mine.md", "a typed file: once")
  end)
  vim.env.MDLIT_WALK, vim.env.MDLIT_ROOT, vim.env.MDLIT_ONCE = nil, nil, nil
  vim.uv.chdir(cwd)
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
