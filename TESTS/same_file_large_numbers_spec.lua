-- TESTS/same_file_large_numbers_spec.lua -- device and file numbers above 2^53 are rounded in Lua: two files whose
-- numbers read as equal are not one file for that alone, nor are two files of a disk that has no file numbers.

return function(H)
  local uv = vim.uv or vim.loop
  local path = require("markdown.util.path")
  local root = vim.fs.normalize(H.tmproot("mdnvim_samefile"))
  vim.fn.delete(root, "rf")
  vim.fn.mkdir(root .. "/Dir", "p")
  vim.fn.writefile({ "one" }, root .. "/Notes.md")
  vim.fn.writefile({ "one" }, root .. "/Dir/a.md")
  local folds = uv.fs_stat(root .. "/notes.md") ~= nil
  if not folds then
    vim.fn.writefile({ "two" }, root .. "/notes.md")
    vim.fn.mkdir(root .. "/dir", "p")
    vim.fn.writefile({ "two" }, root .. "/dir/a.md")
  end
  vim.fn.writefile({ "one" }, root .. "/Only.md")

  local real = uv.fs_stat
  local ino, dev = 2 ^ 55, 2 ^ 54
  -- every file under the fixture answers the same numbers and times, so that nothing a stat result holds tells two
  -- apart; `only.md` is found whatever the disk does
  uv.fs_stat = function(p, ...)
    local asked = p:gsub("\\", "/")
    if asked == root .. "/only.md" then asked = root .. "/Only.md" end
    local st = real(asked, ...)
    if st and vim.startswith(asked, root .. "/") then
      st.ino, st.dev = ino, dev
      st.birthtime, st.mtime = { sec = 1, nsec = 0 }, { sec = 1, nsec = 0 }
    end
    return st
  end
  local ran, err = pcall(function()
    if folds then
      print("n/a  this folder does not tell upper from lower case: no two files to tell apart")
    else
      H.eq(
        path.same_file(root .. "/Notes.md")(root .. "/notes.md"),
        false,
        "two files, equal rounded numbers"
      )
      H.eq(
        path.same_file(root .. "/Dir/a.md")(root .. "/dir/a.md"),
        false,
        "two folders, equal rounded numbers"
      )
    end
    H.eq(
      path.same_file(root .. "/Only.md")(root .. "/only.md"),
      true,
      "one entry under two spellings"
    )
    H.eq(path.same_file(root .. "/Notes.md")(root .. "/Notes.md"), true, "the very same path")
    ino, dev = 0, 1
    if not folds then
      H.eq(
        path.same_file(root .. "/Notes.md")(root .. "/notes.md"),
        false,
        "two files, no file numbers"
      )
    end
    H.eq(path.same_file(root .. "/Only.md")(root .. "/only.md"), true, "one entry, no file numbers")
  end)
  uv.fs_stat = real
  vim.fn.delete(root, "rf")
  if not ran then error(err, 0) end
end
