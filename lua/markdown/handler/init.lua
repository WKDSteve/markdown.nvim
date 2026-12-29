---@module 'markdown.handler'
--- Opens the anchor, image, URL or file under the cursor, or a raw target string.
local notify = require("markdown.util.notify").create("[markdown.handler]")

local M = {}

local api = vim.api
local image = require("markdown.handler.image")
local url = require("markdown.handler.url")
local file = require("markdown.handler.file")
local anchor = require("markdown.anchor.jump")
local is_inside_toc_block = require("markdown.anchor.is_inside_toc_block")
local is_html_anchor_line = require("markdown.anchor.is_html_anchor_line")
local is_html_extern_anchor_line = require("markdown.anchor.is_html_extern_anchor_line")

-- DEP-01: matches the fallback pattern every other module in this repo
-- already uses, rather than the bare vim.loop this one had.
local uv = vim.uv or vim.loop
local cfg = require("markdown.config").get

--- Decide whether a path should open in the system application (media/binary)
--- rather than via :edit (text-like). Driven by config.open.external_extensions.
---@param path string
---@return boolean
local function should_open_externally(path)
  local ext = path:match("%.([%w]+)$")
  if not ext then return false end
  ext = ext:lower()
  local list = (cfg().open and cfg().open.external_extensions) or {}
  for _, e in ipairs(list) do
    if e:lower() == ext then return true end
  end
  return false
end

--- A `.pdf` target gets its own opener (system app vs. pdfport.nvim), rather
--- than the plain system-app path every other external extension takes.
---@param path string
---@return boolean
local function is_pdf(path)
  local ext = path:match("%.([%w]+)$")
  return ext ~= nil and ext:lower() == "pdf"
end

local function slugify(s)
  if not s then return "" end
  -- (`string.lower` is not for UTF-8; `slug.gfm` lowercases)
  local t = s:gsub("%s*{#.-}$", "")
  t = t:gsub("<.->", "")
  -- the same rule as the TOC: it keeps umlauts and the other letters beyond ASCII
  return require("markdown.core.slug").gfm(t)
end

local function escape_lua_pattern(s) return (s:gsub("([^%w])", "%%%1")) end

local function strip_leading_hash(s)
  if not s then return s end
  return s:gsub("^%s*#%s*", "")
end

---Find the line a fragment resolves to, without moving the cursor.
---@param fragment string
---@return integer|nil line, boolean center whether the match wants the view re-centered (heading matches)
local function find_fragment_line(fragment)
  if not fragment or fragment == "" then return nil, false end

  local frag = strip_leading_hash(fragment)
  local frag_esc = escape_lua_pattern(frag)

  local bufnr = api.nvim_get_current_buf()
  local total = api.nvim_buf_line_count(bufnr)
  local fenced = require("markdown.util.fence").tracker()
  -- the numbered anchor of a duplicate title (`#note-1`) names one heading, not the first of them
  local anchored = require("markdown.core.slug").heading_anchors(bufnr, { style = "gfm" }).list
  for _, heading in ipairs(anchored) do
    if heading.anchor == frag then return heading.row, true end
  end

  for i = 1, total do
    local line = api.nvim_buf_get_lines(bufnr, i - 1, i, false)[1] or ""

    if not fenced(line) then
      local id_pattern = "id%s*=%s*['\"]?#?" .. frag_esc .. "['\"]?"
      if line:match(id_pattern) then return i, false end

      if line:match("{#*" .. frag_esc .. "}") then return i, false end

      local hashes, title = line:match("^(%s*#+)%s+(.*%S)")
      if hashes and title then
        local base = slugify(title)
        if base == "" then base = "section-" .. i end
        if base == frag then return i, true end
        if frag:match("^" .. escape_lua_pattern(base) .. "%-?%d*$") then return i, true end
      end
    end
  end

  local radius = 5
  for i = 1, total do
    local start_line = i
    local end_line = math.min(total, i + radius)
    local ok, chunk_lines = pcall(api.nvim_buf_get_lines, bufnr, start_line - 1, end_line, false)
    if ok and chunk_lines then
      local chunk = table.concat(chunk_lines, " ")
      if
        chunk:match("id%s*=%s*['\"]?#?" .. frag_esc .. "['\"]?")
        or chunk:match("{#*" .. frag_esc .. "}")
      then
        return i, false
      end
      if
        (
          chunk:lower():match("<figure")
          or chunk:lower():match("<img")
          or chunk:lower():match("<figcaption")
        ) and chunk:match(frag_esc)
      then
        return i, false
      end
    end
  end

  for i = 1, total do
    local line = api.nvim_buf_get_lines(bufnr, i - 1, i, false)[1] or ""
    if line:match(frag_esc) then
      if
        line:match("id")
        or line:match("style")
        or line:match("figure")
        or line:match("img")
        or line:match("figcaption")
        or line:match("src")
        or line:match("alt")
      then
        return i, false
      end
    end
  end

  return nil, false
end

---Find `fragment`'s line and jump the cursor there, re-centering for a
---heading match.
---@param fragment string
---@return boolean found
local function goto_fragment(fragment)
  local line, center = find_fragment_line(fragment)
  if not line then return false end
  vim.cmd("normal! m'") -- <C-o> leads back
  api.nvim_win_set_cursor(0, { line, 0 })
  if center then vim.cmd("normal! zz") end
  return true
end

local path = require("markdown.util.path")
local share = require("markdown.util.share")
local ask_program = require("markdown.util.ask_program")

---@param target string|nil
---@param yes? string  What the user agreed to (`markdown.util.share`).
---@return string|nil
local function resolve_target_path(target, yes)
  if not target then return nil end
  if target:match("^https?://") then return target end
  return path.resolve(target, yes)
end

---@param p string  A path the user may look at: `share.foreign` was asked before.
---@param yes? string
---@param here? Mkdn.Asked  The window a PDF may be shown in; default: the current one
---@return boolean ok
local function open_file_in_current_window(p, yes, here)
  if not p or p == "" then return false end
  if p:match("^https?://") then return url.open_target(p) end
  local stat = uv.fs_stat(p)
  if not stat then
    notify.warn("External anchor: target file not found: " .. tostring(p))
    return false
  end
  -- Media/binary -> system app (pdf -> system-app/pdfport choice);
  -- text-like -> open in the current window.
  if should_open_externally(p) then
    if is_pdf(p) then return file.open_pdf(p, yes, here) end
    return file.system_open(p, yes)
  end
  require("lib.nvim.buffer.open_literal")(p)
  return true
end

--- Open a raw target string (URL / path / anchor), resolving relative paths
--- against the current buffer's directory. URLs open in the system browser,
--- in-document anchors jump within the buffer, existing files open in the
--- current window. Used by `:Markdown links show` and the multi-link `ml`
--- fallback.
---@param target string
---@param yes? string  What the user agreed to when asked about another computer (`markdown.util.share`).
---@return boolean ok
function M.open_target(target, yes)
  if not target or target == "" then return false end

  if target:match("^https?://") then return url.open_target(target) end

  if target:match("^#") then
    if goto_fragment(target) then return true end
    notify.info("No heading found for anchor: " .. target:sub(2))
    return false
  end

  if ask_program.is_address(target) then return M.target_opener()(target) end

  local resolved = resolve_target_path(target, yes)
  if not resolved then
    notify.warn("Could not resolve target: " .. tostring(target))
    return false
  end
  if share.foreign(resolved, nil, yes) then
    local open = M.target_opener()
    return share.ask(resolved, yes, function(agreed) return open(target, agreed) end) ~= false
  end
  return open_file_in_current_window(resolved, yes)
end

--- `open_target` for a target that is chosen later. A link picker stays open while another window is visited, so the
--- window and buffer are remembered now: the target is resolved and opened there, and the focus stays where it is.
--- An anchor or a file needs that window; when it is closed or shows another buffer, nothing is opened.
---@return fun(target: string, yes?: string): boolean ok
function M.target_opener()
  local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
  local open
  ---@param target string
  ---@param yes? string
  ---@return boolean ok
  function open(target, yes)
    if target:match("^https?://") then return M.open_target(target) end
    if ask_program.is_address(target) then return ask_program.to_path(target, open) ~= false end
    if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= buf then
      notify.warn(
        "Not opened, the window of the link is closed or shows another buffer: " .. target
      )
      return false
    end
    if api.nvim_get_current_win() == win then return M.open_target(target, yes) end
    if not target:match("^#") then
      local resolved, far
      api.nvim_win_call(win, function()
        resolved = resolve_target_path(target, yes)
        far = share.foreign(resolved, nil, yes)
      end)
      -- another program shows it, or a question comes first: neither belongs into `nvim_win_call`
      if resolved and far then
        return share.ask(resolved, yes, function(agreed) return open(target, agreed) end) ~= false
      end
      if resolved and should_open_externally(resolved) then
        return open_file_in_current_window(resolved, yes, { win = win, buf = buf })
      end
    end
    return api.nvim_win_call(win, function() return M.open_target(target, yes) end)
  end
  return open
end

---Open the file of an external anchor and go to its `#fragment`.
---@param target string
---@param fragment string|nil
---@param yes? string  What the user agreed to when asked about another computer (`markdown.util.share`).
local function open_external_anchor(target, fragment, yes)
  local resolved = resolve_target_path(target, yes)
  if not resolved then
    notify.warn("External anchor: could not resolve target: " .. tostring(target))
    return
  end
  if share.foreign(resolved, nil, yes) then
    local win, buf = api.nvim_get_current_win(), api.nvim_get_current_buf()
    share.ask(resolved, yes, function(agreed)
      if not api.nvim_win_is_valid(win) or api.nvim_win_get_buf(win) ~= buf then
        notify.warn(
          "Not opened, the window of the link is closed or shows another buffer: " .. target
        )
        return
      end
      api.nvim_set_current_win(win)
      open_external_anchor(target, fragment, agreed)
    end)
    return
  end
  -- `a#b.md` may be the name of a file, not an anchor in `a`
  local whole = fragment and resolve_target_path(target .. "#" .. fragment, yes)
  if whole and share.stat(whole, nil, yes) then
    resolved, fragment = whole, nil
  end
  local ok = open_file_in_current_window(resolved, yes)
  if ok and fragment and fragment ~= "" then
    local jumped = goto_fragment(fragment)
    if not jumped then
      notify.info("External anchor: opened file but anchor '" .. fragment .. "' not found")
    end
  end
end

--- Handle the cursor/mouse action (open anchor/image/URL/file under cursor).
--- `opts.silent`: suppress the final "nothing found" info notification —
--- used for mouse-triggered invocations (double-click / ctrl-click), where a
--- miss is a normal, frequent outcome rather than something to report. Actual
--- problems (unresolvable target, missing file, ...) still notify regardless.
---@param opts? { silent?: boolean, mouse?: boolean }
function M.handle_cursor_action(opts)
  local silent = opts and opts.silent
  local line = api.nvim_get_current_line()

  -- Mouse-only: a double-click on a heading (ATX `#…` or either half of a Setext
  -- heading) toggles that heading's fold instead of running the link/anchor
  -- handler. Keyboard `ma` (no `mouse` flag) keeps the pure cursor-action path.
  if opts and opts.mouse then
    local fold = require("markdown.core.fold")
    local bufnr = api.nvim_get_current_buf()
    local row = api.nvim_win_get_cursor(0)[1]
    local frow = fold.heading_fold_row(bufnr, row)
    if frow then
      if frow ~= row then api.nvim_win_set_cursor(0, { frow, 0 }) end
      fold.toggle_under_cursor()
      return
    end
  end

  -- With several links on the line the one under the cursor counts: the anchor branches must not
  -- take a line for its `#link` while the cursor is on a web or file link beside it.
  local scan = require("markdown.core.link_scan")
  local under = scan.at(line, api.nvim_win_get_cursor(0)[2])
  local elsewhere = under ~= nil and not under.target:match("^#")

  if not elsewhere and line:match("%(#[^)]+%)") then
    if is_inside_toc_block() or line:match("^%s*%-+%s*%[") then
      anchor.jump()
      return
    end
  end

  if not elsewhere and is_html_anchor_line(line) then
    anchor.jump()
    return
  end

  -- External anchor (markdown / HTML link to a file, optionally + #fragment).
  -- This branch "claims" the line: a resolve/open miss has already notified via
  -- open_file_in_current_window, so we return instead of cascading into the
  -- image branch below (which would emit a second, redundant warning).
  local ext = is_html_extern_anchor_line(line, api.nvim_win_get_cursor(0)[2])
  if ext and ext.target then
    open_external_anchor(ext.target, ext.fragment)
    return
  end

  if image.is_image_line(line) then
    image.open(line)
    return
  end

  -- Cursor-aware link/URL resolution (Feature 4):
  --   * cursor on a link  -> use that one
  --   * exactly one link  -> use it even if the cursor is elsewhere
  --   * multiple links    -> let the user choose via the picker
  local row = api.nvim_win_get_cursor(0)[1]
  local links = scan.from_line(line, row)

  if #links > 0 then
    local col = api.nvim_win_get_cursor(0)[2]

    for _, lk in ipairs(links) do
      if col >= lk.col and col <= lk.col_end then
        M.open_target(lk.target)
        return
      end
    end

    if #links == 1 then
      M.open_target(links[1].target)
      return
    end

    local conf = cfg()
    local open = M.target_opener()
    require("markdown.util.picker").select(links, {
      prompt = string.format("Links on line (%d)", #links),
      format = function(lk) return lk.display end,
      backend = (conf.links and conf.links.picker) or "hover_select",
    }, function(lk) open(lk.target) end)
    return
  end

  -- No structured markdown link / URL found: fall back to the legacy
  -- single-target heuristics (handles bare file paths, HTML src, etc.).
  if file.is_file_line(line) then
    file.open(line)
    return
  end

  if not silent then notify.info("Handler: No recognized target under cursor") end
end

return M
