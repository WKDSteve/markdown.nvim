-- TESTS/table_keep_align_spec.lua -- the colons of a delimiter row (`:--`, `:-:`, `--:`) say how a column is aligned
-- on every page that shows the table. Whatever rewrites a table keeps them, unless the call names an alignment.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local config = require("markdown.config")
  local mdtable = require("markdown.commands.mdtable")
  local tcmd = require("markdown.commands.table")

  local MIXED = {
    "| Left | Mid | Right | Plain |",
    "|:--|:-:|--:|---|",
    "| a | b | c | d |",
    "| long left | long mid | long right | long plain |",
  }

  ---@param lines string[]
  ---@param row? integer
  ---@param col? integer
  local function buffer(lines, row, col)
    local buf = H.scratch("markdown")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.api.nvim_win_set_cursor(0, { row or 1, col or 2 })
    return buf
  end
  local function get(buf) return vim.api.nvim_buf_get_lines(buf, 0, -1, false) end
  ---The delimiter row with one dash per run and no blanks: `|:-|:-:|-:|-|`.
  local function marks(line) return (line:gsub("%s", ""):gsub("%-+", "-")) end
  local function text(lines) return table.concat(lines, "\n") end

  ---Runs `fn` twice on `lines`; the second run changes nothing. Returns the text.
  local function twice(label, lines, fn, row, col)
    local buf = buffer(lines, row, col)
    fn(buf)
    local first = get(buf)
    fn(buf)
    eq(text(get(buf)), text(first), label .. ": the second run changes nothing")
    local width = vim.fn.strdisplaywidth(first[1])
    for i, l in ipairs(first) do
      eq(vim.fn.strdisplaywidth(l), width, label .. ": line " .. i .. " is as wide as the first")
    end
    return first
  end

  config.setup({})

  -- ── every way through the formatter ────────────────────────────────────────
  local out = twice("format", MIXED, function() tcmd.run({ "format" }) end)
  eq(
    text(out),
    text({
      "| Left      |   Mid    |      Right | Plain      |",
      "|:----------|:--------:|-----------:|------------|",
      "| a         |    b     |          c | d          |",
      "| long left | long mid | long right | long plain |",
    }),
    "format: the colons stay, the cells follow them, a column without colons is left and gets none"
  )
  local KEPT = "|:-|:-:|-:|-|"
  for label, fn in pairs({
    ["format scope=buffer"] = function() tcmd.run({ "format", "scope=buffer" }) end,
    ["format max=6"] = function() tcmd.run({ "format", "max=6" }) end,
    ["format max=6 scope=buffer"] = function() tcmd.run({ "format", "max=6", "scope=buffer" }) end,
    ["wrap"] = function(buf) mdtable.wrap_at_cursor(buf, { max = 6 }) end,
    ["flavor github"] = function(buf) mdtable.set_flavor(buf, "github") end,
    ["reflow header"] = function(buf)
      tcmd.run({ "format" })
      mdtable.reflow_header(buf)
    end,
    ["unwrap"] = function(buf) mdtable.unwrap_at_cursor(buf) end,
  }) do
    eq(marks(twice(label, MIXED, fn)[2]), KEPT, label .. ": the colons stay")
  end
  local nudged = buffer(MIXED, 3, 2)
  mdtable.col_nudge(nudged, 2)
  eq(marks(get(nudged)[2]), KEPT, "a wider column: the colons stay")

  -- narrow columns: the colons need their room, in both styles of the row
  for _, sep in ipairs({ "|:-:|:-:|", "| :-: | :-: |", "| :- | -: |", "|:-|-:|" }) do
    local narrow = twice(
      "narrow " .. sep,
      { "| a | b |", sep, "| 1 | 2 |" },
      function() tcmd.run({ "format" }) end
    )
    eq(marks(narrow[2]), marks(sep), "narrow " .. sep .. ": the colons stay")
    eq(
      narrow[2]:find("| ", 1, true) ~= nil,
      sep:find("| ", 1, true) ~= nil,
      "narrow " .. sep .. ": so does the style"
    )
  end
  twice(
    "an empty column",
    { "| a | |", "|---|:-:|", "| 1 | |" },
    function() tcmd.run({ "format" }) end
  )

  -- files, with their line endings
  for _, max in ipairs({ "nowrap", "max=6" }) do
    local path = vim.fn.tempname() .. ".md"
    vim.fn.writefile(vim.split(table.concat(MIXED, "\r\n") .. "\r\n", "\n"), path, "b")
    tcmd.run({ "format", max, "scope=" .. path })
    local raw = table.concat(vim.fn.readfile(path, "b"), "\n")
    eq(marks(vim.split(raw, "\r\n")[2]), KEPT, "a file, " .. max .. ": the colons stay")
    eq(
      select(2, raw:gsub("\r\n", "")),
      select(2, raw:gsub("\n", "")),
      "a file, " .. max .. ": still CRLF"
    )
    vim.fn.delete(path)
  end

  -- other formats and back
  local registry = require("markdown.tables.registry")
  local parsed = registry.find(MIXED, { formats = { "gfm" } })[1]
  eq(marks(registry.render("gfm", parsed)[2]), KEPT, "convert to markdown: the colons stay")

  -- the table view, written back
  local viewed = vim.fn.tempname() .. ".md"
  vim.fn.writefile(MIXED, viewed)
  local renderer = require("markdown.tableview.renderer")
  renderer.render_tables(require("markdown.tableview.parser").get_tables_from_file(viewed), {})
  renderer.write_back()
  renderer.close_view()
  eq(marks(vim.fn.readfile(viewed)[2]), KEPT, "TableView, :w: no colon is lost and none is added")
  vim.fn.delete(viewed)

  -- ── what the call names counts for the whole table ─────────────────────────
  for _, a in ipairs({
    { "left", "|:-|:-|:-|-|" },
    { "center", "|:-:|:-:|:-:|-|" },
    { "right", "|-:|-:|-:|-|" },
  }) do
    local named = twice("format " .. a[1], MIXED, function() tcmd.run({ "format", a[1] }) end)
    eq(marks(named[2]), a[2], "format " .. a[1] .. ": colons that are there follow, none are added")
    local cells = {
      left = "| a         | b        |",
      center = "|     a     |    b     |",
      right = "|         a |        b |",
    }
    ok(vim.startswith(named[3], cells[a[1]]), "format " .. a[1] .. ": every column: " .. named[3])
  end
  local entry = twice(
    "format cell=right",
    MIXED,
    function() tcmd.run({ "format", "cell=right" }) end
  )
  eq(marks(entry[2]), "|-:|-:|-:|-|", "cell= names the alignment of the columns")
  local header = twice(
    "format header=right",
    MIXED,
    function() tcmd.run({ "format", "header=right" }) end
  )
  eq(marks(header[2]), KEPT, "header= is about the header row only")
  ok(vim.startswith(header[1], "|      Left |"), "header=right: the header is right")
  local skipped = twice(
    "format center skip=3,4",
    MIXED,
    function() tcmd.run({ "format", "center", "skip=3,4" }) end
  )
  eq(marks(skipped[2]), "|:-:|:-:|-:|-|", "skip= keeps a column as it is")
  ok(
    vim.endswith(skipped[3], "|          c | d          |"),
    "skip=: its cells, too: " .. skipped[3]
  )

  -- ── :MDTableAlign: the column under the cursor, and no other ───────────────
  local aligned = twice(
    "align right",
    MIXED,
    function(buf) mdtable.align_cycle(buf, "right") end,
    3,
    2
  )
  eq(marks(aligned[2]), "|-:|:-:|-:|-|", "align right: the first column")
  local buf = buffer({ "| a | b |", "|---|---|", "| 1 | 2 |" }, 3, 2)
  mdtable.align_cycle(buf, "center")
  vim.api.nvim_win_set_cursor(0, { 3, #get(buf)[3] - 2 })
  mdtable.align_cycle(buf, "right")
  tcmd.run({ "format" })
  eq(
    marks(get(buf)[2]),
    "|:-:|-:|",
    "one column after the other, then a format: both keep what was set"
  )
  mdtable.align_cycle(buf, "cycle")
  eq(marks(get(buf)[2]), "|:-:|:-|", "cycle goes on from what the column has")

  -- ── the configuration ──────────────────────────────────────────────────────
  config.setup({ table = { header_align = "right", entry_align = "right" } })
  local configured = twice("entry_align = right", MIXED, function() tcmd.run({ "format" }) end)
  eq(marks(configured[2]), KEPT, "a configured default gives way to the colons of a column")
  ok(
    vim.endswith(configured[3], "|          d |"),
    "and counts for a column without: " .. configured[3]
  )
  config.setup({
    table = { col_overrides = { { col = "Left", align = "right" }, { col = 4, align = "center" } } },
  })
  local override = twice("col_overrides", MIXED, function() tcmd.run({ "format" }) end)
  eq(
    marks(override[2]),
    "|-:|:-:|-:|-|",
    "col_overrides names the column: its colons follow, none are added"
  )
  config.setup({})

  -- ── table mode ─────────────────────────────────────────────────────────────
  local mode = buffer(MIXED, 3, 2)
  local tm = require("markdown.core.table_mode")
  tm.enable(mode)
  vim.api.nvim_buf_set_lines(mode, 2, 3, false, { "| typed | b | c | d |" })
  vim.api.nvim_exec_autocmds("InsertLeave", { buffer = mode })
  vim.wait(2000, function() return get(mode)[2]:find("%-%-%-%-") ~= nil end, 10)
  eq(marks(get(mode)[2]), KEPT, "table mode: the colons stay")
  ok(get(mode)[2]:find("%-%-%-%-") ~= nil, "table mode has formatted the table")
  tm.disable(mode)
end
