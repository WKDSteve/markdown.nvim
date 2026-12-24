-- TESTS/path_names_spec.lua — names and folders that are ordinary on Linux: a `#` or a variable in a file name, a
-- name with spaces between angle brackets, two names that differ in case only, a project below `build`, a folder
-- reached through a link (dotfiles), an rg that was killed.
---@diagnostic disable: need-check-nil

return function(H)
  local eq, ok = H.eq, H.ok
  local path = require("markdown.util.path")
  local file_refs = require("markdown.core.file_refs")
  local windows = vim.fn.has("win32") == 1

  local root = H.tmproot("mdnvim_pathnames"):gsub("\\", "/")
  root = vim.uv.fs_realpath(root):gsub("\\", "/")
  local real_system = vim.system

  local function write(rel, lines)
    vim.fn.mkdir(vim.fs.dirname(root .. "/" .. rel), "p")
    vim.fn.writefile(lines, root .. "/" .. rel)
  end

  local function refs_of(rel, dir)
    local refs, determined = file_refs.find_references(root .. "/" .. rel, { root = dir or root })
    return #refs, determined
  end

  local run_ok, err = pcall(function()
    -- ── opening a link ──
    for _, name in ipairs({ "a#b.md", "$HOME.md", "d [x]/f g.md" }) do
      write(name, { "# T" })
    end
    write("notes.md", { "[1](a#b.md)", "[2]($HOME.md)", "[3](<d [x]/f g.md>)" })
    for row, name in ipairs({ "a#b.md", "$HOME.md", "d [x]/f g.md" }) do
      vim.cmd("edit " .. vim.fn.fnameescape(root .. "/notes.md"))
      if row == 1 then
        eq(#require("markdown.core.link_diagnostics").collect(0), 0, "a#b.md is no dead link")
      end
      vim.api.nvim_win_set_cursor(0, { row, 1 })
      require("markdown.handler").handle_cursor_action({})
      eq(path.key(vim.api.nvim_buf_get_name(0)), path.key(root .. "/" .. name), "opens " .. name)
      vim.cmd("silent! %bwipeout!")
    end

    -- ── create fs: the anchor is not part of the name ──
    vim.cmd("edit " .. vim.fn.fnameescape(root .. "/notes.md"))
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "[n](new.md#section)", "[1](a#b.md)" })
    require("markdown.commands.create").run({ "fs" })
    vim.cmd("silent! %bwipeout!")
    eq(vim.fn.filereadable(root .. "/new.md"), 1, "create fs makes new.md")
    eq(vim.fn.filereadable(root .. "/new.md#section"), 0, "and no file with the anchor in its name")
    eq(vim.fn.filereadable(root .. "/a"), 0, "a#b.md is there already")

    eq(
      require("markdown.commands.markdown_links").for_paths({ root .. "/d [x]/f g.md" }),
      ("[f g.md](<%s/d [x]/f g.md>)"):format(root),
      "links create: a name with a space goes between angle brackets"
    )

    -- ── who links here ──
    write("build/proj/t.md", { "# T" })
    write("build/proj/i.md", { "[t](t.md)" })
    write("build/proj/dist/gen.md", { "[t](../t.md)" })
    write("build/proj/UP.MD", { "[t](t.md)" })
    eq(refs_of("build/proj/t.md", root .. "/build/proj"), 2, "a project below build/ is searched")

    vim.system = function()
      local killed = { code = 0, signal = 9, stdout = "", stderr = "" }
      return { wait = function() return killed end }
    end
    local executable = require("lib.nvim.cross.executable")
    local exists = executable.exists
    executable.exists = function() return true end
    local n = refs_of("build/proj/t.md", root .. "/build/proj")
    vim.system, executable.exists = real_system, exists
    eq(n, 2, "a killed rg is no answer")

    if windows then return end

    if vim.fn.has("mac") == 0 then
      write("case/readme.md", { "# r" })
      write("case/README.md", { "[r](readme.md)", "[R](README.md)" })
      eq(refs_of("case/readme.md"), 1, "readme.md and README.md are two files")

      -- DD in i.md: the same line of I.md is another link
      write("dd/t.md", { "# T" })
      write("dd/i.md", { "[t](t.md)" })
      write("dd/I.md", { "[t](t.md)" })
      local confirm = package.loaded["ui.kit.confirm"]
      local asked, cwd = nil, vim.fn.getcwd()
      package.loaded["ui.kit.confirm"] = { open = function(o) asked = o.question end }
      vim.cmd("cd " .. vim.fn.fnameescape(root .. "/dd"))
      vim.cmd("edit i.md")
      require("markdown.core.link_delete").run(0)
      vim.wait(5000, function() return asked ~= nil end)
      package.loaded["ui.kit.confirm"] = confirm
      vim.cmd("cd " .. vim.fn.fnameescape(cwd))
      vim.cmd("silent! %bwipeout!")
      ok(tostring(asked):find("1 other link", 1, true), "DD counts I.md: " .. tostring(asked))
    end

    assert(vim.uv.fs_symlink(root .. "/build/proj", root .. "/linked"))
    eq(refs_of("linked/t.md", root .. "/build/proj"), 2, "a target opened through a linked folder")

    assert(vim.uv.fs_symlink(root .. "/new.md", root .. "/d [x]/linked.md"))
    ok(
      require("markdown.commands.markdown_links")
        .for_paths({ root .. "/d [x]" })
        :find("[linked.md]", 1, true),
      "links create lists a linked file"
    )
  end)
  vim.system = real_system
  vim.fn.delete(root, "rf")
  if not run_ok then error(err, 0) end
end
