---@module 'markdown.util.md_files'
---@brief Collect every *.md file under a directory, recursively.
---@description
--- Shared by `core.table_fmt`'s `scope = "cwd"` / path formatting and
--- `tableview`'s `%`/path/`cwd` preview scopes, so both features agree on what
--- "every markdown file under this directory" means.
---
--- What counts: a regular file whose name ends in `.md` in any letter case (`README.MD` too), found by walking the
--- tree. What does not: a directory called `docs.md`, and everything below a vendored or generated folder
--- (`SKIP_DIRS`: `node_modules`, `.git`, `.deps`, ...). Those are somebody else's files, and `scope=cwd` rewrites the
--- files it finds. The folder the walk starts in is never skipped, whatever its name: running it inside
--- `node_modules/pkg` is a choice.

local walker = require("lib.nvim.fs.collect_recursive")

local M = {}

---Folders the walk does not enter (compared with the name of the folder, not the path). Version-control
---folders, dependency folders and the usual build output.
---@type table<string, true>
M.SKIP_DIRS = {
  node_modules = true,
  [".git"] = true,
  [".hg"] = true,
  [".svn"] = true,
  [".deps"] = true,
  [".venv"] = true,
  venv = true,
  vendor = true,
  target = true,
  __pycache__ = true,
}

---@param dir string
---@return string[]
function M.collect(dir)
  dir = dir:gsub("[/\\]+$", "")
  if dir == "" then dir = "/" end
  if dir:match("^%a:$") then dir = dir .. "/" end -- `C:` alone is the current folder of that drive
  -- Not `vim.fs.dir`: that puts the value of a variable for a `$NAME` in `dir`. A link to a file is a file we can
  -- rewrite; a link to a directory is not walked.
  local result = vim.tbl_filter(
    function(path) return path:lower():match("%.md$") ~= nil end,
    walker.files(dir, {
      ignore = function(path, is_dir) return is_dir and M.SKIP_DIRS[path:match("[^/\\]+$")] == true end,
    })
  )
  table.sort(result, function(a, b) return a:lower() < b:lower() end)
  return result
end

return M
