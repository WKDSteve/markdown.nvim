-- TESTS/disk_lines_failed_write_spec.lua -- a write that breaks off leaves the file as it was. A second Neovim formats
-- it under a file size limit of 4 KiB, which stands for a full disk.

return function(H)
  local root = H.tmproot("mdnvim_failedwrite")
  local path = root .. "/a.md"
  local lines = {}
  for i = 1, 2000 do
    lines[i] = "**line** " .. i
  end
  vim.fn.writefile(lines, path)
  local before = table.concat(vim.fn.readfile(path, "b"), "\n")

  -- the byte content survives a normal write, NUL included
  local disk = require("markdown.util.disk_lines")
  local nul = root .. "/nul.md"
  local fh = assert(io.open(nul, "wb"))
  fh:write("a\0b\r\nc\r\n")
  fh:close()
  local read, meta = disk.read(nul)
  H.ok(disk.write(nul, read, meta), "written")
  fh = assert(io.open(nul, "rb"))
  H.eq(fh:read("a"), "a\0b\r\nc\r\n", "byte for byte")
  fh:close()

  if vim.fn.has("unix") == 1 then
    local script = root .. "/run.lua"
    vim.fn.writefile({
      "vim.opt.runtimepath:append(" .. vim.inspect(vim.o.runtimepath) .. ")",
      "require('markdown.core.body_format').format_path("
        .. vim.inspect(path)
        .. ", { 'strip-bold' })",
    }, script)
    local cmd = 'ulimit -f 8; exec "$1" -n -i NONE --headless -u NONE -l "$2"'
    vim.system({ "sh", "-c", cmd, "sh", vim.v.progpath, script }):wait(20000)
    H.eq(#table.concat(vim.fn.readfile(path, "b"), "\n"), #before, "the file is whole")
  end
  vim.fn.delete(root, "rf")
end
