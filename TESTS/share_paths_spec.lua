-- TESTS/share_paths_spec.lua -- links of a document on a share, and links that lead to another computer. Windows only,
-- and played on every system: whatever would look at a disk or start something is replaced, writes down what it was
-- asked and answers from the case (exactly one file exists, the one a person means). No network, no dialog, no program.

return function(H)
  local ok = H.ok
  local function eq(got, want, msg) H.eq(vim.inspect(got), vim.inspect(want), msg) end
  local uv = vim.uv
  local platform = require("markdown.util.platform")
  local COLLAPSE, HOST = "lib.nvim.cross.fs.separators.collapse_dots", "lib.nvim.fs.foreign_host"
  local ASK, DIALOG = "lib.nvim.fs.open.ask_program", "lib.nvim.ui.dialog"
  local OWN = {
    "markdown.util.share",
    "markdown.util.path",
    "markdown.util.ask_program",
    "markdown.util.scope",
    "markdown.handler",
    "markdown.handler.file",
    "markdown.handler.image",
    "markdown.core.link_diagnostics",
    "markdown.core.link_delete",
    "markdown.core.file_refs",
    "markdown.commands.links",
    "markdown.commands.create",
    "markdown.hover",
  }

  local case = {}
  local function key(p) return (tostring(p):gsub("\\", "/"):lower()) end
  local function there(p) return case.exists ~= nil and key(p) == key(case.exists) end

  -- replacements --------------------------------------------------------------------------------------------------
  local undo = {}
  ---@param tbl table
  ---@param name string
  ---@param value any
  local function put(tbl, name, value)
    local old = rawget(tbl, name)
    undo[#undo + 1] = function() rawset(tbl, name, old) end
    rawset(tbl, name, value)
  end

  local function looked(p) case.log[#case.log + 1] = key(p) end
  local STAT = { type = "file", size = 1, ino = 1, dev = 1, mtime = { sec = 0, nsec = 0 } }

  local function replace()
    put(
      uv,
      "os_uname",
      function() return { sysname = "Windows_NT", version = "Windows 11", release = "10" } end
    )
    put(uv, "cwd", function() return case.cwd end)
    for _, name in ipairs({ "fs_stat", "fs_lstat", "fs_access" }) do
      put(uv, name, function(p)
        looked(p)
        return there(p) and STAT or nil
      end)
    end
    put(uv, "fs_realpath", function(p)
      looked(p)
      return there(p) and p or nil
    end)
    put(vim.fn, "filereadable", function(p)
      looked(p)
      return there(p) and 1 or 0
    end)
    put(vim.fn, "isdirectory", function(p)
      looked(p)
      return 0
    end)
    put(vim.fn, "mkdir", function(p)
      looked(p)
      return 0
    end)
    put(vim.fn, "getcwd", function() return case.cwd end)
    put(vim.fn, "expand", function(p)
      if p == "%:p:h" then return case.dir end
      return p == "<cfile>" and case.cfile or p
    end)
    put(vim.fn, "fnamemodify", function(p, mods)
      if mods:find(":p", 1, true) then looked(p) end
      -- `vim.fs.basename` asks here on Neovim 0.13
      if mods == ":t" then return (p:match("[^/\\]*$")) end
      return mods:find(":h", 1, true) and p:match("^(.*)[/\\]") or p
    end)
    put(vim.api, "nvim_buf_get_name", function() return case.dir .. "/index.md" end)
    put(vim.api, "nvim_list_uis", function() return case.uis or { {} } end)
    put(vim, "notify", function(msg) case.said = (case.said or "") .. msg .. "\n" end)
    put(platform, "os", function() return "windows" end)
    put(platform, "open", function(p)
      case.opened = p
      return true
    end)
    put(package.loaded, ASK, function(p, open, _, opts)
      looked(p)
      case.handed = opts
      return open()
    end)
    put(package.loaded, DIALOG, {
      yesno = function(question, _, cb, opts)
        case.asked[#case.asked + 1] = {
          question = question,
          before = #case.log,
          opts = opts,
          win = vim.api.nvim_get_current_win(),
        }
        if case.answer ~= nil then cb(case.answer) end
      end,
    })
    -- modules hold what they found when they were loaded
    for _, name in ipairs(OWN) do
      put(package.loaded, name, nil)
    end
  end

  ---@param dir string
  ---@param exists string|nil
  ---@param more? table
  local function start(dir, exists, more)
    case = vim.tbl_extend("force", {
      dir = dir,
      cwd = (dir:gsub("[/\\]docs$", "")),
      exists = exists,
      log = {},
      asked = {},
    }, more or {})
  end

  ---The computers that were looked at, without the user's own.
  local function strangers(from, to)
    local out = {}
    for i = from or 1, to or #case.log do
      local host = case.log[i]:match("^//([^/]+)")
      if host and host ~= (key(case.dir):match("^//([^/]+)")) then out[#out + 1] = case.log[i] end
    end
    return out
  end

  -- the cases -----------------------------------------------------------------------------------------------------
  ---What a person means by `target` in a document in `dir`: `..` never leaves the drive or the share.
  local function meant(dir, target)
    local p = target:gsub("\\", "/")
    if not (p:match("^/") or p:match("^%a:/")) then p = dir:gsub("\\", "/") .. "/" .. p end
    local root, rest = p:match("^(//[^/]+/[^/]+)(.*)$")
    if not root then
      root, rest = p:match("^(%a:)(.*)$")
    end
    local segs = {}
    for seg in rest:gmatch("[^/]+") do
      if seg == ".." then
        table.remove(segs)
      elseif seg ~= "." then
        segs[#segs + 1] = seg
      end
    end
    return root .. "/" .. table.concat(segs, "/")
  end

  local DOCS = {
    "//nas/share/proj/docs",
    "C:/proj/docs",
    [[\\nas\share\proj\docs]],
    "//wsl.localhost/Distro/proj/docs",
  }
  -- `foreign`: on another computer than any of the documents. `literal`: only a look can tell that the name is meant
  -- as written. `uri`: a `file:` address; lib.nvim asks about it (`file_address_keys_spec.lua`), an older one cannot.
  local TARGETS = {
    { "x.png" },
    { "./img/x.png" },
    { "../x.png" },
    { "../../../../x.png" },
    { "C:/anderswo/x.png" },
    { "//andere/share/x.png", foreign = true },
    { [[\\andere\share\x.png]], foreign = true },
    { "file://andere/share/x.png", means = "//andere/share/x.png", uri = true },
    { "$TSHARE_SUB/x.png", means = "sub/x.png" },
    { "$TSHARE_NAS/x.png", means = "//andere/share/x.png", foreign = true },
    { "//andere/share/$TSHARE_SUB/x.png", means = "//andere/share/sub/x.png", foreign = true },
    { "//andere/share/$TSHARE_SUB/x.png", foreign = true, literal = true },
  }

  ---@param title string
  ---@param addresses boolean  Whether this lib.nvim asks about a `file:` address
  local function cases(title, addresses)
    local file, image = require("markdown.handler.file"), require("markdown.handler.image")
    local path = require("markdown.util.path")
    image.config.preview = "system"
    for _, dir in ipairs(DOCS) do
      for _, t in ipairs(TARGETS) do
        local name = ("%s: %s in %s"):format(title, t[1], dir)
        local want = (addresses or not t.uri) and meant(dir, t.means or t[1]) or nil

        for _, open in ipairs({
          function() return file.open("[x](" .. t[1] .. ")") end,
          function() return image.open("![x](" .. t[1] .. ")") end,
        }) do
          start(dir, want, { answer = true })
          ok(open() == (want ~= nil), name .. ": opened")
          eq(
            case.opened and key(case.opened),
            want and key(want),
            name .. ": the file a person means"
          )
          eq(#case.asked, t.foreign and 1 or 0, name .. ": asked")
          if t.foreign then
            eq(strangers(1, case.asked[1].before), {}, name .. ": nothing looked before the answer")
          end
          if want then
            eq(
              case.handed,
              { host_asked = (t.foreign or t.uri) == true },
              name .. ": lib.nvim is told"
            )
          end
        end

        start(dir, want)
        local made, base = path.resolve_traced(t[1], dir)
        eq(strangers(), {}, name .. ": a search looks at no other computer")
        eq(#case.asked, 0, name .. ": and does not ask")
        if want and not t.literal and not t.uri then
          eq(key(made), key(want), name .. ": resolve_traced")
        end
        if base then eq(key(base), key(dir), name .. ": the folder it is relative to") end
      end
    end
  end

  local function body()
    vim.env.TSHARE_SUB, vim.env.TSHARE_NAS = "sub", "//andere/share"
    local real_collapse, real_host = package.loaded[COLLAPSE], package.loaded[HOST]

    replace()
    cases("this lib.nvim", type(require("lib.nvim.uri").as_file) == "function")

    -- an older lib.nvim: its collapse_dots loses the share, and it has no foreign_host
    local function without(mod)
      put(package.loaded, mod, nil)
      put(package.preload, mod, function() error("module '" .. mod .. "' not found") end)
    end
    local function forget()
      for _, name in ipairs(OWN) do
        package.loaded[name] = nil
      end
    end
    put(package.loaded, COLLAPSE, function(p) return (p:gsub("\\", "/"):gsub("/+", "/")) end)
    without(HOST)
    forget()
    cases("an older lib.nvim", false)
    eq(require("markdown.util.share").host([[\\?\UNC\nas\share\x]]), "", "coarse: unclear")
    eq(
      require("markdown.util.share").host([[\??\UNC\nas\share\x]]),
      "",
      "coarse: the third spelling"
    )
    eq(require("markdown.util.share").host([[\\?\C:\x]]), nil, "coarse: a drive")
    eq(require("markdown.util.share").host("//nas/share/../../x"), "", "coarse: `..`")

    package.loaded[COLLAPSE], package.loaded[HOST] = real_collapse, real_host
    package.preload[HOST] = nil
    forget()

    -- the answers -------------------------------------------------------------------------------------------------
    local file, handler = require("markdown.handler.file"), require("markdown.handler")
    local FAR = "//andere/share/x.png"
    -- <Esc> and a dialog that is closed come as a no; one that is never answered calls nothing
    for _, a in ipairs({ { "no", false }, { "no answer", nil } }) do
      for way, open in pairs({
        file = function() return file.open("[x](" .. FAR .. ")") end,
        ["open_target"] = function() return handler.open_target(FAR) end,
        ["system_open"] = function() return file.system_open(FAR) end,
        ["open_pdf"] = function() return file.open_pdf(FAR) end,
        image = function() return require("markdown.handler.image").open_image(FAR) end,
        cursor = function()
          vim.api.nvim_buf_set_lines(0, 0, -1, false, { "[x](//andere/share/x.md#part)" })
          vim.api.nvim_win_set_cursor(0, { 1, 6 })
          handler.handle_cursor_action()
          return true
        end,
      }) do
        start("C:/proj/docs", FAR, { answer = a[2] })
        ok(open(), way .. ": taken")
        eq(#case.asked, 1, way .. ": asked once")
        ok(case.asked[1].question:find("andere", 1, true), way .. ": names the computer")
        eq(case.asked[1].opts.unprompted, true, way .. ": keys typed before do not count")
        eq({ case.opened, strangers() }, { nil, {} }, way .. ": " .. a[1])
      end
    end

    start("C:/proj/docs", FAR, { answer = true })
    ok(handler.open_target(FAR), "yes: taken")
    eq({ #case.asked, key(case.opened) }, { 1, FAR }, "yes: opened after one question")

    -- the dialog itself: "No" is offered first, and <Esc> is a no
    local fake = package.loaded[DIALOG]
    package.loaded[DIALOG] = nil
    without("ui.kit")
    without("lib.nvim.ui.kit")
    for _, a in ipairs({ { "yes", 2, 1 }, { "no", 1, 0 }, { "<Esc>", nil, 0 } }) do
      start("C:/proj/docs", FAR)
      local answered
      put(vim.ui, "select", function(items, opts, cb)
        ok(items[1] == "No" and items[2]:find("^Yes"), "dialog: No comes first")
        ok(opts.prompt:find("andere", 1, true), "dialog: names the computer")
        cb(items[a[2]], a[2])
        vim.schedule(function() answered = true end)
      end)
      ok(file.system_open(FAR), "dialog: taken")
      vim.wait(1000, function() return answered end, 5)
      eq(case.opened and 1 or 0, a[3], "dialog: " .. a[1])
    end
    package.loaded[DIALOG] = fake

    -- a picker answers while another window is visited: the link still opens in its own
    start("C:/proj/docs", "//andere/share/x.md", { answer = true })
    local home, opened_in = vim.api.nvim_get_current_win(), nil
    put(package.loaded, "lib.nvim.buffer.open_literal", function(p)
      opened_in = vim.api.nvim_get_current_win()
      case.opened = p
    end)
    local pick = handler.target_opener()
    vim.cmd.new()
    local visited = vim.api.nvim_get_current_win()
    ok(pick("//andere/share/x.md"), "picker: taken")
    eq(case.asked[1].win, visited, "picker: the question comes up where the user is")
    eq(
      { #case.asked, key(case.opened), opened_in },
      { 1, "//andere/share/x.md", home },
      "picker: asked once"
    )
    vim.cmd.close({ bang = true })

    -- a PDF: the question about the computer comes before the choice of a program
    start("C:/proj/docs", "//andere/share/x.pdf", { answer = false })
    local chose = false
    put(package.loaded, "pdfport", {})
    put(package.loaded, "markdown.util.picker", { select = function() chose = true end })
    ok(file.open_pdf("//andere/share/x.pdf"), "pdf: taken")
    eq({ #case.asked, chose }, { 1, false }, "pdf: asked first")

    -- the hover's key for the whole file
    local routed
    put(
      package.loaded,
      "hover",
      { target_under_cursor = function() return { target = case.link } end }
    )
    put(package.loaded, "hover.registry", { register = function() end })
    put(package.loaded, "hover.classify", {
      classify = function(target) return { type = "url", url = target, raw = target } end,
      file = function(p) return { type = uv.fs_stat(p) and "markdown" or "missing", path = p } end,
    })
    put(package.loaded, "markdown.commands.mdview", { run = function(argv) routed = argv[1] end })
    for _, a in ipairs({ { false, nil }, { true, "//andere/share/x.md" } }) do
      start(
        "C:/proj/docs",
        "//andere/share/x.md",
        { answer = a[1], link = "//andere/share/x.md#part" }
      )
      routed = nil
      ok(require("markdown.hover").escalate(), "escalate: taken")
      eq(#case.asked, 1, "escalate: asked once")
      eq(strangers(1, case.asked[1].before), {}, "escalate: nothing looked before")
      eq(routed and key(routed), a[2], "escalate: answered " .. tostring(a[1]))
    end

    -- the previews of `:Markdown links show`
    start("//nas/share/docs", FAR)
    local pickers, drawn
    put(package.loaded, "lib.nvim.pick", {
      preview_window = function() return true end,
      list = function(opts)
        pickers = opts
        return {}
      end,
    })
    put(package.loaded, "images.browse", {
      draw_in_window = function(p)
        drawn = p
        return true
      end,
    })
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "![a](//andere/share/x.png) ![b](y.png)" })
    require("markdown.commands.links").run({ "show" })
    if pickers then
      local surface = { winid = 0, set_lines = function(lines) case.told = lines[1] end }
      for i, item in ipairs(pickers.items) do
        drawn = nil
        pickers.preview(item, surface)
        eq(
          drawn and key(drawn),
          i == 2 and "//nas/share/docs/y.png" or nil,
          "links show: preview " .. i
        )
      end
    end
    ok(pickers, "links show: the previews were there")
    eq(strangers(), {}, "links show: no look")

    -- nobody can be asked
    start("C:/proj/docs", FAR, { uis = {}, answer = true })
    eq(file.open("[x](" .. FAR .. ")"), false, "without a user interface it is refused")
    eq({ #case.asked, case.opened, strangers() }, { 0, nil, {} }, "... and not looked at")

    -- a computer without a clear name is never the user's own, and a yes counts for that path only
    local share = require("markdown.util.share")
    start([[\\?\GLOBALROOT\docs]], nil, { answer = true })
    local PIPE, agreed = "//./pipe/x", nil
    share.ask(PIPE, nil, function(yes) agreed = yes end)
    eq(#case.asked, 1, "unclear: asked, also from a document in such a folder")
    eq(share.foreign([[\\.\pipe\x]], nil, agreed), nil, "unclear: agreed")
    eq(share.foreign("//./pipe/y", nil, agreed), "", "unclear: another path is not")
    start("//nas/share/docs")
    eq(share.foreign("//NAS/other/x"), nil, "the computer of the document, whatever the case")
    start("C:/docs", nil, { cwd = [[\\nas\share]] })
    eq(share.foreign("//nas/share/x"), nil, "the computer of the working directory")

    -- what runs by itself ----------------------------------------------------------------------------------------
    local function lines(...) vim.api.nvim_buf_set_lines(0, 0, -1, false, { ... }) end
    local LINKS = {
      "[a](//andere/share/a.md)",
      [[[b](\\andere\share\b.md)]],
      "[c](//andere/share/c%20c.md#part)",
      "[d](//andere/share/$TSHARE_SUB/d.md)",
    }

    start("//nas/share/proj/docs")
    lines(LINKS[1], LINKS[2], LINKS[3], LINKS[4], "[gone](gone.md)")
    local found = require("markdown.core.link_diagnostics").collect(0)
    eq(strangers(), {}, "links check: no look")
    eq(
      { #found, found[1] and found[1].lnum },
      { 1, 4 },
      "links check: only the local one is called dead"
    )

    for _, line in ipairs(LINKS) do
      start("C:/proj/docs", "//andere/share/a.md")
      local cand, reason = require("markdown.core.link_delete").candidate(line, 1)
      eq({ cand, strangers() }, { nil, {} }, "DD: the file is left alone")
      ok(reason and reason:find("another computer", 1, true), "DD: and it says why")
    end

    start("C:/proj/docs", nil, { cfile = "$TSHARE_NAS/a.md" })
    local _, err = require("markdown.util.scope").resolve("cfile")
    ok(err and err:find("another computer", 1, true), "scope=cfile: refused")
    eq(strangers(), {}, "scope=cfile: no look")

    start("C:/proj/docs")
    lines("[a](//andere/share/a.md)", "[b]($TSHARE_NAS/b.md)", [[[c](\\andere\share\c.md)]])
    local io_open = io.open
    io.open = looked -- answers nothing: no file is made here, whatever goes wrong
    local made, why = pcall(require("markdown.commands.create").run, { "fs" }, {})
    io.open = io_open
    ok(made, why)
    eq(case.log, {}, "create fs: neither looked at nor made")
    eq(
      case.said:match("%d+ link[^\n]*"),
      "3 link(s) to another computer left alone",
      "create fs: and it says so"
    )

    -- notes on the disk: the list of their links, and the search for the links to a file
    put(
      vim.fn,
      "readfile",
      function()
        return { "[a](//andere/share/a.md#part)", [[[b](\\andere\share\a.md)]], "[c](../a.md#part)" }
      end
    )
    start("C:/proj/docs", "C:/proj/docs/note.md")
    require("markdown.commands.links").run({ "show", "C:/proj/docs/note.md" })
    eq(strangers(), {}, "links show, a file: no look")

    put(
      package.loaded,
      "lib.nvim.fs.collect_recursive",
      { files = function() return { "C:/proj/docs/note.md" } end }
    )
    put(package.loaded, "lib.nvim.fs.globbable", function(p) return p end)
    put(
      package.loaded,
      "lib.nvim.cross.executable",
      { exists = function() return false end, clear = function() end }
    )
    package.loaded["markdown.core.file_refs"] = nil
    start("C:/proj/docs", "C:/proj/a.md")
    local hits =
      require("markdown.core.file_refs").find_references("C:/proj/a.md", { root = "C:/proj" })
    eq({ #hits, hits[1] and hits[1].line }, { 1, 3 }, "references: the local link is found")
    eq(strangers(), {}, "references: no look")

    -- renames: no look, and a path that is right
    local path, refs = require("markdown.util.path"), require("markdown.core.file_refs")
    start("C:/proj/docs")
    ok(path.same_file("//andere/share/a.md")([[\\andere\share\A.md]]), "same_file: by the text")
    ok(not path.same_file("C:/proj/a.md")("//andere/share/a.md"), "same_file: another computer")
    path.key("//andere/share/a.md")
    eq(strangers(), {}, "same_file, key: no look")
    local function to(base, abs, new)
      return refs.retarget({ target = "a.md", base_dir = base, is_absolute = abs }, new)
    end
    eq(
      to(nil, true, [[\\nas\share\b.md]]),
      "//nas/share/b.md",
      "retarget: an absolute link keeps the share"
    )
    eq(
      to("//nas/share/docs", false, "C:/b.md"),
      "C:/b.md",
      "retarget: no `..` from a share to a drive"
    )
    eq(
      to("//nas/share/docs", false, "//andere/share/b.md"),
      "//andere/share/b.md",
      "retarget: nor to another one"
    )

    -- everywhere else two slashes in front are an ordinary path
    platform.os = function() return "unix" end
    start("/proj/docs", "/andere/share/x.png")
    eq(path.literal("//andere/share/../x"), "/andere/x", "elsewhere: collapsed as before")
    ok(file.open("[x](" .. FAR .. ")"), "elsewhere: opened")
    eq(#case.asked, 0, "elsewhere: nobody is asked")
  end

  vim.cmd.enew({ bang = true })
  local saved = { sub = vim.env.TSHARE_SUB, nas = vim.env.TSHARE_NAS }
  local done, err = xpcall(body, debug.traceback)
  for i = #undo, 1, -1 do
    undo[i]()
  end
  vim.env.TSHARE_SUB, vim.env.TSHARE_NAS = saved.sub, saved.nas
  vim.bo.modified = false
  assert(done, err)
end
