---@module 'markdown.core.table_fmt'
---@brief Markdown table formatter with per-role and per-column alignment control.
---@description
--- Thin wrapper around `lib.nvim.markdown.table`'s parse/render engine — see
--- that module's README for why the engine lives there (it used to be two
--- byte-drifted copies, one here and one in buffer-ctx.nvim). This file keeps
--- everything the lib module deliberately doesn't do: config read (get_cfg),
--- notify wiring, the HTML import (parse_html_table, unescape_html,
--- strip_tags, rows_to_gfm), and the `:Markdown table format` argument
--- parsing/completion. Public API:
---   M.format_table_at_cursor(bufnr, opts)   – format the table under the cursor
---   M.format_tables_in_buffer(bufnr, opts)  – format every table in a buffer
---   M.format_tables_in_scope(opts)          – scope: "cursor"|"buffer"|"cwd"|<path>
---   M.format_lines(lines, opts)             – the same on plain lines, for every table in them
---   M.parse_args(args)                      – parse :Markdown table format ARGS
---   M.complete(arg_lead)                    – completion for the format args
---   M.parse_html_table(html)                – parse an HTML <table> into rows of plain-text cells
---   M.rows_to_gfm(rows, opts)               – render parsed rows as GFM table lines (:Markdown table import)
---
--- Also re-exports lib.nvim.markdown.table's lower-level primitives under
--- their historical names (trim, display_width, pad_cell, is_table_line,
--- is_separator_line, separator_index, parse_row, parse_all_tables, find_table_at_cursor,
--- calc_widths, gen_separator, format_row, resolve_overrides) so
--- `markdown.core.table_wrap`, `markdown.core.fold`, `markdown.core.table_mode`
--- and `markdown.commands.mdtable` keep working unchanged.

local notify = require("markdown.util.notify").create("[markdown.core.table_fmt]")
local lib_table = require("lib.nvim.markdown.table")
local collect_md_files = require("markdown.util.md_files").collect
local disk_lines = require("markdown.util.disk_lines")
local expand_path = require("lib.nvim.cross.fs.expand_path")

local M = {}

-- ─────────────────────────────────────────────────────────────────────────────
-- Module-level defaults
-- ─────────────────────────────────────────────────────────────────────────────

--- `config.table` (header_align/entry_align/col_overrides), read lazily so a
--- call before `markdown.config` is set up still gets sane hard-coded defaults.
---@return { header_align: string, entry_align: string, col_overrides: table[]|nil }
---@internal
local function get_cfg()
  local ok, config = pcall(require, "markdown.config")
  local t = (ok and config.get().table) or {}
  return {
    header_align = t.header_align or "left",
    entry_align = t.entry_align or "left",
    col_overrides = t.col_overrides,
  }
end

local VALID_ALIGN = { left = true, center = true, right = true }

--- Configured `col_overrides` first, the call's (`skip=`) after: per column the later
--- entry wins field by field, so `skip=` adds to the config instead of replacing it.
---@internal
---@param call table[]|nil
---@param configured table[]|nil
---@return table[]|nil
local function merge_overrides(call, configured)
  if not call then return configured end
  local out = vim.list_slice(configured or {})
  vim.list_extend(out, call)
  return out
end

---@internal
---@param warnings string[]|nil
local function report_warnings(warnings)
  for _, w in ipairs(warnings or {}) do
    notify.warn(w)
  end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Re-exported primitives (see module doc: kept for table_wrap/fold/table_mode/mdtable)
-- ─────────────────────────────────────────────────────────────────────────────

M.trim = lib_table.trim
M.display_width = lib_table.display_width
M.pad_cell = lib_table.pad_cell
M.is_table_line = lib_table.is_table_line
M.is_separator_line = lib_table.is_separator_line
M.separator_index = lib_table.separator_index
M.parse_row = lib_table.parse_row

-- ─────────────────────────────────────────────────────────────────────────────
-- Column alignment: what the colons of the delimiter row say, what the call says, the configured default
-- ─────────────────────────────────────────────────────────────────────────────

---What the delimiter row says per column: `:--` "left", `:-:` "center", `--:` "right", nothing for `---`.
---@param line string
---@return table<integer, Mkdn.TableAlign>
function M.separator_marks(line)
  local marks = {}
  for ci, cell in ipairs(lib_table.parse_row(line)) do
    local before, after = cell:sub(1, 1) == ":", #cell > 1 and cell:sub(-1) == ":"
    marks[ci] = before and after and "center" or before and "left" or after and "right" or nil
  end
  return marks
end

---Adds `marks` (`M.separator_marks`) to every table parsed out of `lines`. The style of the delimiter row is read
---again: lib.nvim looks for a space next to a dash, and `| :-: |` has none.
---@internal
---@param tables table[]
---@param lines string[]
---@return table[] tables
local function with_marks(tables, lines)
  for _, t in ipairs(tables) do
    local idx = lib_table.separator_index(lines, t.start_line, t.end_line)
    local line = idx and lines[idx] or ""
    t.marks = M.separator_marks(line)
    -- a table in a list item is indented; written back without that it leaves the list
    t.indent = lines[t.start_line]:match("^%s*")
    if line:find("%s:%-") or line:find("%-:%s*|%s") then t.separator_style = "spaced" end
  end
  return tables
end

---@class Mkdn.TableColumnAlign
---@field header table<integer, Mkdn.TableAlign>  # per column, for the header row
---@field entry table<integer, Mkdn.TableAlign>  # per column, for the body rows
---@field marks table<integer, Mkdn.TableAlign>  # the colons to write; none for a column without

---The alignment of every column of `parsed`. The first of these that says something wins:
---  1. `col_overrides` for the column: the config's, then the call's (`:MDTableAlign`, `skip=`)
---  2. `header_align` / `entry_align` of the call, for the whole table
---  3. the colons the column has in the delimiter row
---  4. `default_align`: the config's `header_align` / `entry_align`
---Colons follow the alignment that is used, and a column without colons gets none, except from an override with
---`mark` (`:MDTableAlign`). An override with `skip` keeps the column out of 2: its own colons count, else "left".
---@param parsed table
---@param opts { header_align?: string, entry_align?: string, col_overrides?: table[], default_align?: { header?: string, entry?: string } }
---@return Mkdn.TableColumnAlign
---@return string[] warnings
function M.column_alignment(parsed, opts)
  local own = parsed.marks or {}
  local default = opts.default_align or {}
  local out = { header = {}, entry = {}, marks = {} }
  local by_col, warnings = {}, {}
  for _, ov in ipairs(opts.col_overrides or {}) do
    local map, warned = lib_table.resolve_overrides(
      { { col = ov.col, align = true } },
      parsed.rows[1],
      parsed.col_count
    )
    vim.list_extend(warnings, warned)
    local idx = next(map)
    if idx and ov.align then by_col[idx] = ov end
  end
  for i = 1, parsed.col_count do
    local ov = by_col[i]
    if ov and ov.skip then
      out.marks[i] = own[i]
      out.header[i], out.entry[i] = own[i] or ov.align, own[i] or ov.align
    elseif ov then
      out.marks[i] = (own[i] or ov.mark) and ov.align or nil
      out.header[i], out.entry[i] = ov.align, ov.align
    else
      local mark = own[i] and (opts.entry_align or own[i]) or nil
      out.marks[i] = mark
      out.header[i] = opts.header_align or mark or default.header or "left"
      out.entry[i] = opts.entry_align or mark or default.entry or "left"
    end
  end
  return out, warnings
end

---The width a column needs for its colons and one dash in the delimiter row.
---@param mark Mkdn.TableAlign|nil
---@param style "spaced"|"compact"
---@return integer
function M.mark_width(mark, style)
  if not mark then return 0 end
  if style ~= "spaced" then return 1 end
  return mark == "center" and 3 or 2
end

---The delimiter row for `widths` in `style`, with the colons of `marks`.
---@param widths integer[]
---@param style "spaced"|"compact"
---@param marks? table<integer, Mkdn.TableAlign>
---@return string
function M.gen_separator(widths, style, marks)
  marks = marks or {}
  local pad = style == "spaced" and " " or ""
  local parts = {}
  for i, w in ipairs(widths) do
    local before = (marks[i] == "left" or marks[i] == "center") and ":" or ""
    local after = (marks[i] == "right" or marks[i] == "center") and ":" or ""
    local dashes = (style == "spaced" and w or w + 2) - #before - #after
    parts[i] = pad .. before .. ("-"):rep(dashes) .. after .. pad
  end
  return "|" .. table.concat(parts, "|") .. "|"
end

---Every table of `lines` that belongs to the document: one inside a fenced code block is an example and is left out,
---so no "all tables" scan (format, wrap, list) rewrites it. The table under the cursor is the user's choice and is
---found by `find_table_at_cursor` on its own.
---@param lines string[]
---@return table[]
function M.parse_all_tables(lines)
  return with_marks(lib_table.parse(lines, { skip_fenced = true }), lines)
end
M.find_table_at_cursor = lib_table.at_cursor
M.calc_widths = lib_table.calc_widths
M.format_row = lib_table.format_row
M.resolve_overrides = lib_table.resolve_overrides

-- ─────────────────────────────────────────────────────────────────────────────
-- HTML import (round-trip with the TableView browser export)
-- ─────────────────────────────────────────────────────────────────────────────

local HTML_ENTITIES = {
  { "&quot;", '"' },
  { "&apos;", "'" },
  { "&#39;", "'" },
  { "&lt;", "<" },
  { "&gt;", ">" },
  { "&nbsp;", " " },
  { "&amp;", "&" }, -- last: avoids re-decoding entities produced by earlier passes
}

---@internal
---@param s string
---@return string
local function unescape_html(s)
  for _, pair in ipairs(HTML_ENTITIES) do
    s = s:gsub(pair[1], pair[2])
  end
  return s
end

---@internal
---@param s string
---@return string
local function strip_tags(s)
  -- line breaks and indentation of the source are one space, as in a browser; a cell is one line in markdown
  s = s:gsub("<[Bb][Rr]%s*/?>", " "):gsub("<[^>]*>", ""):gsub("%s+", " ")
  return M.trim(s)
end

--- Parse the first `<table>...</table>` in `html` into rows of plain-text
--- cells: HTML tags inside a cell are stripped and entities unescaped. The
--- first row (whether `<th>` or `<td>`) becomes the GFM header row.
---@param html string
---@return string[][]|nil rows
---@return string|nil err
function M.parse_html_table(html)
  if type(html) ~= "string" or html == "" then return nil, "No HTML given" end

  local body = html:match("<[Tt][Aa][Bb][Ll][Ee][^>]*>(.-)</[Tt][Aa][Bb][Ll][Ee]>")
  if not body then return nil, "No <table> element found" end

  local rows = {}
  for tr in body:gmatch("<[Tt][Rr][^>]*>(.-)</[Tt][Rr]>") do
    local cells = {}
    for content in tr:gmatch("<[Tt][HhDd][^>]*>(.-)</[Tt][HhDd]>") do
      cells[#cells + 1] = unescape_html(strip_tags(content))
    end
    if #cells > 0 then rows[#rows + 1] = cells end
  end

  if #rows == 0 then return nil, "No rows found in <table>" end
  return rows, nil
end

--- Render already-parsed HTML rows (`M.parse_html_table`'s result) as GFM
--- table lines, using the same alignment/width machinery as `format_*`. The
--- first row is treated as the header.
---@param rows string[][]
---@param opts? { header_align?: string, entry_align?: string, col_overrides?: Mkdn.TableColOverride[] }
---@return string[]
function M.rows_to_gfm(rows, opts)
  opts = opts or {}
  local dcfg = get_cfg()
  local header_align = opts.header_align or dcfg.header_align
  local entry_align = opts.entry_align or dcfg.entry_align

  -- A literal pipe in cell text (HTML/CSV import) must be written as `\|`, or
  -- the row gains a column; one already escaped is left alone.
  for _, r in ipairs(rows) do
    for ci, cell in ipairs(r) do
      r[ci] = (
        cell:gsub("(\\*)|", function(bs) return #bs % 2 == 1 and (bs .. "|") or (bs .. "\\|") end)
      )
    end
  end

  local col_count = 0
  for _, r in ipairs(rows) do
    col_count = math.max(col_count, #r)
  end
  for _, r in ipairs(rows) do
    while #r < col_count do
      r[#r + 1] = ""
    end
  end

  local override_map, warnings = lib_table.resolve_overrides(
    merge_overrides(opts.col_overrides, dcfg.col_overrides),
    rows[1],
    col_count
  )
  report_warnings(warnings)
  return lib_table.render(
    { rows = rows, col_count = col_count, separator_style = "compact" },
    { header_align = header_align, entry_align = entry_align, override_map = override_map }
  )
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Rendering
-- ─────────────────────────────────────────────────────────────────────────────

---@internal
---@param opts table  # of a call: its `header_align` / `entry_align` were named, the config's are the default
---@return table
local function with_config(opts)
  local dcfg = get_cfg()
  return {
    header_align = opts.header_align,
    entry_align = opts.entry_align,
    default_align = { header = dcfg.header_align, entry = dcfg.entry_align },
    col_overrides = merge_overrides(opts.col_overrides, dcfg.col_overrides),
  }
end

---One table (with `marks`), one line per source line.
---@internal
---@param parsed table
---@param opts table  # `with_config`
---@return string[] lines
---@return string[] warnings
local function render(parsed, opts)
  local align, warnings = M.column_alignment(parsed, opts)
  local style = parsed.separator_style
  local widths = lib_table.calc_widths(parsed.rows, parsed.col_count)
  for i = 1, parsed.col_count do
    widths[i] = math.max(widths[i], M.mark_width(align.marks[i], style))
  end
  local out = {
    lib_table.format_row(parsed.rows[1], widths, "left", align.header),
    M.gen_separator(widths, style, align.marks),
  }
  for i = 2, #parsed.rows do
    out[#out + 1] = lib_table.format_row(parsed.rows[i], widths, "left", align.entry)
  end
  for i, l in ipairs(out) do
    out[i] = (parsed.indent or "") .. l
  end
  return out, warnings
end

---`lines` with `tables` (parsed out of them, top to bottom) rendered anew. A line that ends in a CR keeps it (a CRLF
---block in a file with mixed endings): the parser drops it, and the table has as many lines as before.
---@internal
---@param lines string[]
---@param tables table[]
---@param opts table  # `with_config`
---@return string[] out
---@return string[] warnings
local function replace_tables(lines, tables, opts)
  local out, warnings = vim.list_slice(lines), {}
  for _, t in ipairs(tables) do
    local rendered, warned = render(t, opts)
    vim.list_extend(warnings, warned)
    for k, l in ipairs(rendered) do
      local at = t.start_line + k - 1
      out[at] = lines[at]:sub(-1) == "\r" and (l .. "\r") or l
    end
  end
  return out, warnings
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Public API
-- ─────────────────────────────────────────────────────────────────────────────

--- Formats every GFM table in `lines` (not the ones inside a fenced code block).
---@param lines string[]
---@param opts? { header_align?: string, entry_align?: string, col_overrides?: Mkdn.TableColOverride[] }
---@return string[] out
---@return integer count
---@return string[] warnings
function M.format_lines(lines, opts)
  local tables = M.parse_all_tables(lines)
  local out, warnings = replace_tables(lines, tables, with_config(opts or {}))
  return out, #tables, warnings
end

--- Formats every GFM table of the file at `path` and writes it only when something changed. Keeps the BOM, the CRLF
--- endings and a missing final newline.
---@param path string
---@param opts? table  # as `M.format_lines`
---@return boolean ok
---@return string? err
---@return string[] warnings
local function format_file(path, opts)
  local read_ok, lines, meta = pcall(disk_lines.read, path)
  if not read_ok then return false, string.format("Cannot open %q", path), {} end
  local out, _, warnings = M.format_lines(lines, opts)
  if vim.deep_equal(out, lines) then return true, nil, warnings end
  if not disk_lines.write(path, out, meta) then
    return false, string.format("Cannot write %q", path), warnings
  end
  return true, nil, warnings
end

---The lines of `bufnr`, or why there are none.
---@internal
---@param bufnr integer
---@return string[]|nil lines
---@return string|nil err
local function buffer_lines(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then return nil, "Invalid buffer" end
  local ok, lines = pcall(vim.api.nvim_buf_get_lines, bufnr, 0, -1, false)
  if not ok then return nil, "Failed to read buffer" end
  return lines, nil
end

--- Formats the GFM table under the cursor in `bufnr`.
---@param bufnr integer?
---@param opts? { header_align?: string, entry_align?: string, col_overrides?: Mkdn.TableColOverride[] }
---@return boolean ok
---@return string? err
function M.format_table_at_cursor(bufnr, opts)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local lines, read_err = buffer_lines(bufnr)
  if not lines then return false, read_err end
  -- a table in a code block, too: the one under the cursor is the user's choice
  local parsed, err = lib_table.at_cursor(
    with_marks(lib_table.parse(lines), lines),
    vim.api.nvim_win_get_cursor(0)[1]
  )
  if not parsed then return false, err end
  local out, warnings = replace_tables(lines, { parsed }, with_config(opts or {}))
  report_warnings(warnings)
  local first, last = parsed.start_line, parsed.end_line
  local rendered = vim.list_slice(out, first, last)
  -- Unchanged: no write, or table mode would answer its own `TextChanged` for ever.
  if vim.deep_equal(rendered, vim.list_slice(lines, first, last)) then return true, nil end
  if not pcall(vim.api.nvim_buf_set_lines, bufnr, first - 1, last, false, rendered) then
    return false, "Failed to update buffer"
  end
  return true, nil
end

--- Formats every GFM table in `bufnr`.
---@param bufnr integer?
---@param opts? { header_align?: string, entry_align?: string, col_overrides?: Mkdn.TableColOverride[] }
---@return boolean ok
---@return string? err
---@return integer count
function M.format_tables_in_buffer(bufnr, opts)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local lines, err = buffer_lines(bufnr)
  if not lines then return false, err, 0 end
  local out, count, warnings = M.format_lines(lines, opts)
  report_warnings(warnings)
  if vim.deep_equal(out, lines) then return true, nil, count end
  if not pcall(vim.api.nvim_buf_set_lines, bufnr, 0, -1, false, out) then
    return false, "Failed to update buffer", 0
  end
  return true, nil, count
end

--- Formats table(s) per `opts.scope`: "cursor"|"buffer"|"cwd"|<path>.
---@param opts? { scope?: string, header_align?: string, entry_align?: string, col_overrides?: Mkdn.TableColOverride[] }
---@return boolean ok
---@return string? err
function M.format_tables_in_scope(opts)
  opts = opts or {}
  local scope = opts.scope or "cursor"

  if scope == "cursor" then
    return M.format_table_at_cursor(nil, opts)
  elseif scope == "buffer" then
    local ok, err, count = M.format_tables_in_buffer(nil, opts)
    if ok then notify.info(string.format("Formatted %d table(s) in buffer", count)) end
    return ok, err
  elseif scope == "cwd" then
    local cwd = vim.fn.getcwd()
    local files = collect_md_files(cwd)
    if #files == 0 then
      notify.info("No *.md files found under " .. cwd)
      return true, nil
    end
    local errors, cnt = {}, 0
    for _, path in ipairs(files) do
      local ok, err, warnings = format_file(path, opts)
      report_warnings(warnings)
      if ok then
        cnt = cnt + 1
      else
        errors[#errors + 1] = err
      end
    end
    if #errors > 0 then
      notify.warn(
        string.format(
          "Formatted %d/%d files; %d error(s):\n  %s",
          cnt,
          #files,
          #errors,
          table.concat(errors, "\n  ")
        )
      )
    else
      notify.info(string.format("Formatted tables in %d file(s)", cnt))
    end
    return #errors == 0, #errors > 0 and table.concat(errors, "; ") or nil
  else
    -- expand_path, not vim.fn.expand (SEC-34): `scope` is a user-typed
    -- command argument, not a Vim cmdline special.
    local path = expand_path(scope)
    if vim.fn.filereadable(path) == 0 then
      return false, string.format("File not readable: %q", path)
    end
    local ok, err, warnings = format_file(path, opts)
    report_warnings(warnings)
    if ok then notify.info(string.format("Formatted tables in %q", path)) end
    return ok, err
  end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Argument parsing for `:Markdown table format ...`
-- ─────────────────────────────────────────────────────────────────────────────

--- Parses `:Markdown table format ARGS` into format opts.
---@param args string[]
---@return table opts, string|nil err
function M.parse_args(args)
  local opts, positional = {}, {}
  for _, raw in ipairs(args) do
    local key, val = raw:match("^([%w_]+)=(.+)$")
    if key and val then
      key = key:lower()
      if key == "header" then
        if not VALID_ALIGN[val] then
          return opts, string.format("Invalid alignment for header=: %q", val)
        end
        opts.header_align = val
      elseif key == "cell" or key == "entry" then
        if not VALID_ALIGN[val] then
          return opts, string.format("Invalid alignment for cell=: %q", val)
        end
        opts.entry_align = val
      elseif key == "skip" then
        opts.col_overrides = opts.col_overrides or {}
        for part in val:gmatch("[^,]+") do
          part = part:match("^%s*(.-)%s*$")
          opts.col_overrides[#opts.col_overrides + 1] =
            { col = tonumber(part) or part, align = "left", skip = true }
        end
      elseif key == "scope" then
        opts.scope = val
      elseif key == "max" then
        local n = tonumber(val)
        if not n or n < 1 or n ~= math.floor(n) then
          return opts, string.format("Invalid width for max=: %q", val)
        end
        opts.max = n
      else
        return opts, string.format("Unknown option: %q", raw)
      end
    elseif raw:lower() == "wrap" then
      opts.wrap = true
    elseif raw:lower() == "nowrap" then
      opts.wrap = false
    elseif raw:lower() == "reflow" then
      opts.wrap = true
      opts.reflow = true
    elseif raw:lower() == "auto" then
      opts.auto = true
    elseif VALID_ALIGN[raw:lower()] then
      positional[#positional + 1] = raw:lower()
    else
      return opts, string.format("Unknown argument: %q", raw)
    end
  end
  if #positional >= 1 and not opts.header_align then opts.header_align = positional[1] end
  if #positional >= 2 and not opts.entry_align then
    opts.entry_align = positional[2]
  elseif #positional == 1 and not opts.entry_align then
    opts.entry_align = positional[1]
  end
  return opts, nil
end

--- Completion for `:Markdown table format` arguments.
---@param arg_lead string
---@return string[]
function M.complete(arg_lead)
  local candidates = {
    "left",
    "center",
    "right",
    "header=left",
    "header=center",
    "header=right",
    "cell=left",
    "cell=center",
    "cell=right",
    "skip=",
    "max=",
    "wrap",
    "nowrap",
    "reflow",
    "auto",
    "scope=cursor",
    "scope=buffer",
    "scope=cwd",
  }
  local out = {}
  for _, c in ipairs(candidates) do
    if vim.startswith(c, arg_lead) then out[#out + 1] = c end
  end
  return out
end

return M
