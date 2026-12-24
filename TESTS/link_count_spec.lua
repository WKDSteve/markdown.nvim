-- TESTS/link_count_spec.lua — "who links to this file" guards a deletion (`DD`), so no kind of link and no folder may be
-- missing from the count; and `sp%20ace.md` is a link to `sp ace.md`.
---@diagnostic disable: need-check-nil

return function(H)
  local eq = H.eq
  local file_refs = require("markdown.core.file_refs")
  local path = require("markdown.util.path")
  local executable = require("lib.nvim.cross.executable")
  local exists = executable.exists

  local root = vim.uv.fs_realpath(H.tmproot("mdnvim_linkcount")):gsub("\\", "/")
  local function write(rel, lines)
    vim.fn.mkdir(vim.fs.dirname(root .. "/" .. rel), "p")
    vim.fn.writefile(lines, root .. "/" .. rel)
  end

  local run_ok, err = pcall(function()
    vim.fn.mkdir(root .. "/.git", "p") -- makes rg read .gitignore
    write(".gitignore", { "private/" })
    write(".ignore", { "ignored.md" })
    write("t.md", { "# T" })
    write("sp ace.md", { "# S" })
    write("a&b.md", { "# A" })

    local links = {
      ["plain.md"] = { "[a](t.md)" },
      ["anchor.md"] = { "[a](./t.md#part)" },
      ["title.md"] = { '[a](<t.md> "title")' },
      ["badge.md"] = { "[![b](b.png)](t.md)" },
      ["wrapped.md"] = { "see [a long", "text](t.md)" },
      ["brackets.md"] = { "[a [b]](t.md)" },
      ["definition.md"] = { "[a][r]", "", "[r]: t.md 'title'" },
      ["html.md"] = { '<a href="t.md">x</a>' },
      ["escaped.md"] = { "[a](%74.md)" },
      ["private/note.md"] = { "[a](../t.md)" },
      ["ignored.md"] = { "[a](t.md)" },
      [".notes/n.md"] = { "[a](../t.md)" },
      ["build/out/b.md"] = { "[a](../../t.md)" },
      [".github/g.md"] = { "[a](../t.md)" },
      [".claude/c.md"] = { "[a](../t.md)" },
      ["worktrees/w.md"] = { "[a](../t.md)" },
    }
    local want = vim.tbl_keys(links)
    for rel, lines in pairs(links) do
      write(rel, lines)
    end
    -- none of these is a link to t.md
    write("no.md", { "`[a](t.md)`", "[^r]: t.md", "[a](#t.md)", "```", "[a](t.md)", "```", "t.md" })
    write("node_modules/p/x.md", { "[a](../../t.md)" })
    write(".git/x.md", { "[a](../t.md)" })
    write(".claude/worktrees/x/n.md", { "[a](../../../t.md)" })
    write(".claude/worktrees/x/own.md", { "# O" })
    write(".claude/worktrees/x/link.md", { "[a](own.md)" })
    write("spaces.md", { "[a](sp%20ace.md)", "[b](<sp ace.md>)", "[c](sp%20ace.md#p)" })
    write("amp.md", { '<img src="a&amp;b.md">' })

    ---@param target string
    ---@return string[] files
    ---@return MarkdownFileRef[] refs
    local function linking(target)
      local refs, determined = file_refs.find_references(root .. "/" .. target, { root = root })
      eq(determined, true, "every file was read")
      local files = {}
      for _, ref in ipairs(refs) do
        files[#files + 1] = ref.file:gsub("\\", "/"):sub(#root + 2)
      end
      table.sort(files)
      return files, refs
    end

    table.sort(want)
    for _, with_rg in ipairs({ true, false }) do
      executable.exists = function() return with_rg end
      local how = with_rg and " (rg)" or " (without rg)"
      eq(table.concat(linking("t.md"), " "), table.concat(want, " "), "links to t.md" .. how)
      local later, complete
      file_refs.find_references_async(root .. "/t.md", { root = root }, function(refs, determined)
        later, complete = #refs, determined
      end)
      vim.wait(5000, function() return later ~= nil end)
      eq(later, #want, "the same count asynchronously" .. how)
      eq(complete, true, "which is complete" .. how)
      local inner = root .. "/.claude/worktrees/x"
      local own = file_refs.find_references(inner .. "/own.md", { root = inner })
      eq(#own, 1, "a project that is such a checkout is searched" .. how)
      eq(#linking("sp ace.md"), 3, "links to a name with a space" .. how)
      eq(#linking("a&b.md"), 1, "an HTML entity in the name" .. how)
    end

    -- a folder that cannot be read: the count is a lower bound, and says so
    if vim.fn.has("win32") == 0 and vim.uv.getuid() ~= 0 then
      write("locked/x.md", { "[a](../t.md)" })
      vim.uv.fs_chmod(root .. "/locked", 0)
      for _, with_rg in ipairs({ true, false }) do
        executable.exists = function() return with_rg end
        local refs, determined = file_refs.find_references(root .. "/t.md", { root = root })
        eq(#refs, #want, "the readable files are counted")
        eq(determined, false, "an unreadable folder is reported")
      end
      vim.uv.fs_chmod(root .. "/locked", 448)
      vim.fn.delete(root .. "/locked", "rf")
    end

    -- a moved file: the link keeps its escapes and its anchor
    local _, refs = linking("sp ace.md")
    local new = {}
    for i, ref in ipairs(refs) do
      new[i] = file_refs.retarget(ref, root .. "/sub/new name.md")
    end
    eq(
      table.concat(new, " | "),
      "sub/new%20name.md | sub/new name.md | sub/new%20name.md#p",
      "retarget"
    )
    write("esc.md", { "[a](%74.md)", "[b](t.md#a%20b)", "[c](t.md)" })
    local how = {}
    for _, ref in ipairs(select(2, linking("t.md"))) do
      if ref.file:find("esc.md", 1, true) then
        how[#how + 1] = file_refs.retarget(ref, root .. "/Ü.md")
        how[#how + 1] = file_refs.retarget(ref, root .. "/n w.md")
      end
    end
    eq(
      table.concat(how, " | "),
      "Ü.md | n%20w.md | Ü.md#a%20b | n%20w.md#a%20b | Ü.md | n%20w.md",
      "retarget: a letter stays as it is, a blank is escaped where no angle brackets stand"
    )
    vim.fn.delete(root .. "/esc.md")

    -- ── DD: the whole repository counts, not only the current directory ──
    local confirm, link_delete =
      package.loaded["ui.kit.confirm"], require("markdown.core.link_delete")
    local find, hint_ms, notify, cwd =
      file_refs.find_references_async, link_delete.HINT_MS, vim.notify, vim.fn.getcwd()
    local asked, said = nil, {}
    package.loaded["ui.kit.confirm"] = { open = function(o) asked = o.question end }
    vim.cmd("cd " .. vim.fn.fnameescape(root .. "/private"))
    vim.cmd("edit note.md")
    local dd_ok, dd_err = pcall(function()
      link_delete.run(0)
      vim.wait(5000, function() return asked ~= nil end)
      local others = ("%d other links"):format(#want - 1)
      H.ok(tostring(asked):find(others, 1, true), "DD in a subfolder: " .. tostring(asked))

      -- the note and the file in two repositories, the current directory in neither: both are searched
      vim.fn.mkdir(root .. "/two/a/.git", "p")
      vim.fn.mkdir(root .. "/two/b/.git", "p")
      vim.fn.mkdir(root .. "/two/c", "p")
      write("two/b/f.md", { "# F" })
      write("two/a/one.md", { "[f](../b/f.md)" })
      write("two/a/two.md", { "[f](../b/f.md)" })
      write("two/b/three.md", { "[f](f.md)" })
      write("two/c/four.md", { "[f](../b/f.md)" })
      vim.cmd("cd " .. vim.fn.fnameescape(root .. "/two/c"))
      vim.cmd("edit " .. vim.fn.fnameescape(root .. "/two/a/one.md"))
      asked = nil
      link_delete.run(0)
      vim.wait(5000, function() return asked ~= nil end)
      H.ok(tostring(asked):find("3 other links", 1, true), "both repositories: " .. tostring(asked))

      -- a buffer that is gone when the answer comes: no dialog, no error
      asked = nil
      link_delete.run(0)
      vim.cmd("bwipeout!")
      vim.wait(500, function() return asked ~= nil end)
      eq(asked, nil, "no dialog for a closed buffer")
      vim.cmd("cd " .. vim.fn.fnameescape(root .. "/private"))
      vim.cmd("edit note.md")

      -- a search that takes its time is announced, a quick one is not
      vim.notify = function(msg) said[#said + 1] = tostring(msg) end
      link_delete.HINT_MS, asked = 20, nil
      file_refs.find_references_async = function(_, _, callback)
        vim.defer_fn(function() callback({}, true) end, 200)
      end
      link_delete.run(0)
      vim.wait(5000, function() return asked ~= nil end)
      H.ok(table.concat(said, "\n"):find("other links to t.md", 1, true), "a slow search says so")
      said, asked = {}, nil
      file_refs.find_references_async = function(_, _, callback) callback({}, true) end
      link_delete.run(0)
      vim.wait(100)
      eq(#said, 0, "a quick one says nothing")
    end)
    file_refs.find_references_async, link_delete.HINT_MS, vim.notify = find, hint_ms, notify
    package.loaded["ui.kit.confirm"] = confirm
    vim.cmd("cd " .. vim.fn.fnameescape(cwd))
    if not dd_ok then error(dd_err, 0) end

    -- ── %20: no dead link, opened and created under the decoded name ──
    write("100%41.md", { "# literal" })
    vim.cmd("edit " .. vim.fn.fnameescape(root .. "/spaces.md"))
    eq(#require("markdown.core.link_diagnostics").collect(0), 0, "sp%20ace.md is no dead link")
    eq(path.key(path.resolve("sp%20ace.md")), path.key(root .. "/sp ace.md"), "resolved decoded")
    eq(path.key(path.resolve("100%41.md")), path.key(root .. "/100%41.md"), "a literal name wins")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "[n](new%20one.md)", "[d](gone%20too.md)" })
    eq(#require("markdown.core.link_diagnostics").collect(0), 2, "missing files are dead links")
    require("markdown.commands.create").run({ "fs" })
    eq(vim.fn.filereadable(root .. "/new one.md"), 1, "create fs makes `new one.md`")
  end)
  executable.exists = exists
  vim.cmd("silent! %bwipeout!")
  vim.fn.delete(root, "rf")
  if not run_ok then error(err, 0) end
end
