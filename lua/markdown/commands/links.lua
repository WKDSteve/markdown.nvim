---@module 'markdown.commands.links'
--- `:Markdown links <sub>` router.
---   show     [%|cwd|<file>]   Collect links in the scope and open the chosen one.
---   create   [-r] [...] <p>   Generate markdown links from filesystem paths.
---   sanitize [%|cwd|<file>]   Normalize link-target paths (./, forward slashes).
--- A bare path (no known subcommand) defaults to `create` for backwards compat.
local notify = require("markdown.util.notify").create("[markdown.commands.links]")
local progress = require("markdown.util.progress")

local M = {}

local uv = vim.uv or vim.loop
local globbable = require("lib.nvim.fs.globbable")
-- `**/*.md` below the cwd: globpath walks node_modules and took seconds on Windows (lib.nvim
-- collect_recursive.files_with_ext, 10 to 20 times faster, measured 2026-11-17).
local walker = require("lib.nvim.fs.collect_recursive")
local expand_path = require("lib.nvim.cross.fs.expand_path")

--- Files processed per event-loop tick once a `cwd` scope spans more than
--- this. `collect` reads+parses each file and `sanitize` reads+writes each, so
--- a big docs tree freezes the editor in one synchronous loop. A smaller scope
--- stays synchronous with no indicator.
local CHUNK = 20

-- ---------------------------------------------------------------------------
-- create (delegates to the existing filesystem-link generator)
-- ---------------------------------------------------------------------------

---@internal
---@param argv string[]
local function do_create(argv) require("markdown.commands.markdown_links").run(argv) end

-- ---------------------------------------------------------------------------
-- show
-- ---------------------------------------------------------------------------

--- Resolve a relative link target against a source-file directory so it can be
--- opened independently of the current buffer. URLs and absolute paths pass
--- through unchanged.
---@param target string
---@param base_dir string
---@return string
local function resolve_against(target, base_dir)
  if target:match("^https?://") then return target end
  if target:match("^#") then return target end
  -- `:p` would look at it; opening it asks first
  if require("markdown.util.share").host(target) then return target end
  if target:match("^/") or target:match("^%a:[/\\]") then
    return vim.fn.fnamemodify(target, ":p")
  end
  return vim.fn.fnamemodify(base_dir .. "/" .. target, ":p")
end

--- Collect links for a scope, delivering the enriched list (targets already
--- resolved for links from a file on disk) through `on_done`. The `%`/buffer
--- and single-file scopes finish synchronously — `on_done` just fires within
--- the call. A `cwd` scope over more than `CHUNK` files reads and parses them
--- in chunks across event-loop ticks with a progress indicator.
---@param scope string
---@param on_done fun(links: Mkdn.Link[])
local function collect(scope, on_done)
  local scan = require("markdown.core.link_scan")

  if scope == "" or scope == "%" then
    -- Current buffer: leave targets relative (handler resolves to buffer dir).
    on_done(scan.from_buffer(0))
    return
  end

  local function links_from_file(path)
    -- ERR-01: readfile raises (E484) on a permission-denied file or one that
    -- vanished between the listing and this read. One bad file must not
    -- abort the whole scan (below CHUNK, that would surface as a raw
    -- scheduler error; above it, it would kill the vim.schedule(step) chain
    -- outright and leave the progress handle unfinished for the session).
    local ok, lines = pcall(vim.fn.readfile, path)
    if not ok then return {} end
    local base = vim.fn.fnamemodify(path, ":p:h")
    local found = scan.from_lines(lines)
    for _, lk in ipairs(found) do
      lk.target = resolve_against(lk.target, base)
      lk.file = path
    end
    return found
  end

  if scope == "cwd" then
    local md_files = walker.files_with_ext(globbable(vim.fn.getcwd()), { "md" })
    local out = {}

    if #md_files <= CHUNK then
      for _, path in ipairs(md_files) do
        for _, lk in ipairs(links_from_file(path)) do
          out[#out + 1] = lk
        end
      end
      on_done(out)
      return
    end

    local h = progress.create("scanning links…", #md_files)
    local i = 0
    local function step()
      if h and h.cancelled then
        on_done(out)
        return
      end
      local last = math.min(i + CHUNK, #md_files)
      for j = i + 1, last do
        for _, lk in ipairs(links_from_file(md_files[j])) do
          out[#out + 1] = lk
        end
      end
      i = last
      if h then h:update({ text = "scanning links…", current = i, total = #md_files }) end
      if i < #md_files then
        vim.schedule(step)
        return
      end
      if h then h:finish(string.format("%d link(s) in %d file(s)", #out, #md_files)) end
      on_done(out)
    end
    step()
    return
  end

  -- Treat scope as a file path. expand_path, not vim.fn.expand (SEC-34):
  -- `scope` is user-typed command argument text, not a Vim cmdline special.
  local path = expand_path(scope)
  if uv.fs_stat(path) then
    on_done(links_from_file(path))
    return
  end

  notify.warn("links show: scope not found: " .. tostring(scope))
  on_done({})
end

---@internal
---@param lk Mkdn.Link
---@return string
local function format_item(lk)
  local where = lk.file and (" — " .. vim.fn.fnamemodify(lk.file, ":t")) or ""
  return lk.display .. where
end

local IMAGE_EXTS = { png = 1, jpg = 1, jpeg = 1, gif = 1, webp = 1, bmp = 1, svg = 1 }

---@internal
--- Extension-only check, deliberately not a call into images.nvim's own
--- config (`extensions`): classifying a link as "image-shaped" for preview
--- purposes should not need images.nvim installed at all, only its presence
--- as a preview *provider* is optional (see `images_browse` below).
---@param target string|nil
---@return boolean
local function is_image_target(target)
  if not target then return false end
  local ext = target:match("%.([%w]+)%s*$") or target:match("%.([%w]+)[?#]")
  return ext ~= nil and IMAGE_EXTS[ext:lower()] == 1
end

---@internal
--- images.nvim's browse module, soft dep — only its already-public
--- `draw_in_window(file, winid)` helper is used here (drawing an image into
--- an arbitrary already-open window's geometry), the same primitive
--- images.nvim's own `:Image pickers` preview uses. No new API needed there.
---@return table|nil
local function images_browse()
  local ok, browse = pcall(require, "images.browse")
  return (ok and type(browse) == "table" and browse.draw_in_window) and browse or nil
end

--- The engine that `links.picker` names; any other value leaves the choice to lib.nvim.pick.
local ENGINES = { telescope = "telescope", fzf = "fzf-lua" }

---@internal
--- lib.nvim.pick, where its list has a preview window a picture can be drawn into. "select" is the user's wish for a
--- plain `vim.ui.select`, and fzf-lua draws its preview outside the editor.
---@param backend string|nil `links.picker`
---@return table|nil pick, string|nil engine
local function preview_pick(backend)
  if backend == "select" then return nil end
  local ok, pick = pcall(require, "lib.nvim.pick")
  if not ok or type(pick.preview_window) ~= "function" then return nil end
  local engine = ENGINES[backend]
  if not pick.preview_window(engine) then return nil end
  return pick, engine
end

---@internal
--- `:Markdown links show` with a live image preview, via lib.nvim.pick + images.nvim (soft dep).
---@param links Mkdn.Link[]
---@param pick table lib.nvim.pick
---@param engine string|nil
---@param browse table
---@param open fun(target: string)
---@return boolean opened
local function show_with_preview(links, pick, engine, browse, open)
  --- The picture belongs to the terminal, not to the window: it stays until it is taken away.
  local function clear()
    pcall(function() require("images.terminal").clear() end)
  end

  local handle = pick.list({
    engine = engine,
    title = string.format("Markdown links (%d)", #links),
    items = links,
    format = function(lk) return { { format_item(lk) } } end,
    text = format_item,
    marks = false,
    preview = function(lk, surface)
      local function say(line) surface.set_lines({ line }) end
      if not is_image_target(lk.target) then
        clear()
        return say("No preview for this link type")
      end
      local resolved = require("markdown.util.path").resolve(lk.target)
      if not resolved then
        clear()
        return say("Could not resolve: " .. lk.target)
      end
      if require("markdown.util.share").foreign(resolved) then
        clear()
        return say("On another computer, not previewed")
      end
      if not surface.winid then return say("This picker has no window for a picture") end
      surface.set_lines({})
      local ok_guard, guard = pcall(require, "images.guard")
      if ok_guard then pcall(guard.check) end
      if not browse.draw_in_window(resolved, surface.winid) then
        say("Image can't be drawn here")
      end
    end,
    on_select = function(lk) open(lk.target) end,
    on_close = clear,
  })
  return handle ~= nil
end

---@internal
---@param argv string[]
local function do_show(argv)
  local cfg = require("markdown.config").get()
  local scope = argv[1] or "%"
  local open = require("markdown.handler").target_opener()

  collect(scope, function(links)
    if #links == 0 then
      notify.info("No links found in scope: " .. scope)
      return
    end

    -- Live preview only pays for itself with images.nvim there and an image link to preview —
    -- otherwise the plain cross-backend picker below is exactly as good.
    local has_image = false
    for _, lk in ipairs(links) do
      if is_image_target(lk.target) then
        has_image = true
        break
      end
    end

    if has_image then
      local browse = images_browse()
      local pick, engine = preview_pick(cfg.links and cfg.links.picker)
      if browse and pick and show_with_preview(links, pick, engine, browse, open) then return end
    end

    local picker = require("markdown.util.picker")
    picker.select(links, {
      prompt = string.format("Markdown links (%d)", #links),
      format = format_item,
      backend = (cfg.links and cfg.links.picker) or "hover_select",
    }, function(lk) open(lk.target) end)
  end)
end

-- ---------------------------------------------------------------------------
-- check (dead relative-file links / duplicate heading anchors)
-- ---------------------------------------------------------------------------

---@internal
---@param _argv string[]
local function do_check(_argv)
  local diag = require("markdown.core.link_diagnostics")
  local bufnr = vim.api.nvim_get_current_buf()
  local count = diag.check(bufnr)
  if count == 0 then
    notify.info("Link check: no issues found")
  else
    -- `:copen`, not `:lopen`. The old message named the location list, which
    -- `vim.diagnostic.set` never populates -- following that advice raised
    -- E776. `check` now fills the quickfix list, matching `refs check`.
    notify.warn(
      string.format("Link check: %d issue(s) — see vim.diagnostic.open_float() / :copen", count)
    )
  end
end

-- ---------------------------------------------------------------------------
-- sanitize
-- ---------------------------------------------------------------------------

local function do_sanitize(argv)
  local sanitize = require("markdown.core.link_sanitize")
  local scope = argv[1] or "%"

  if scope == "" or scope == "%" then
    local n = sanitize.buffer(0)
    notify.info(
      n > 0 and string.format("links sanitize: normalized %d link target(s)", n)
        or "links sanitize: nothing to normalize"
    )
    return
  end

  if scope == "cwd" then
    local files = walker.files_with_ext(globbable(vim.fn.getcwd()), { "md" })
    local total, touched, skipped = 0, 0, 0

    local function done()
      notify.info(
        string.format(
          "links sanitize: normalized %d link target(s) across %d file(s)%s",
          total,
          touched,
          skipped > 0 and (", " .. skipped .. " file(s) skipped (unreadable/unwritable)") or ""
        )
      )
    end

    -- ERR-11: sanitize.path's error return distinguishes "read but nothing to
    -- normalize" (not counted) from "could not read/write this file at all"
    -- (counted separately) -- both used to collapse into the same "0 changed".
    local function sanitize_one(path)
      local n, err = sanitize.path(path)
      if err then
        skipped = skipped + 1
      elseif n > 0 then
        total = total + n
        touched = touched + 1
      end
    end

    if #files <= CHUNK then
      for _, path in ipairs(files) do
        sanitize_one(path)
      end
      done()
      return
    end

    -- Chunked: sanitize.path reads and writes each file, so a large tree is a
    -- multi-second freeze done in one loop.
    local h = progress.create("sanitizing links…", #files)
    local i = 0
    local function step()
      if h and h.cancelled then
        done()
        return
      end
      local last = math.min(i + CHUNK, #files)
      for j = i + 1, last do
        sanitize_one(files[j])
      end
      i = last
      if h then h:update({ text = "sanitizing links…", current = i, total = #files }) end
      if i < #files then
        vim.schedule(step)
        return
      end
      if h then h:finish(string.format("%d link(s) in %d file(s)", total, touched)) end
      done()
    end
    step()
    return
  end

  -- expand_path, not vim.fn.expand (SEC-34): `scope` is user-typed
  -- command argument text, not a Vim cmdline special.
  local path = expand_path(scope)
  if not uv.fs_stat(path) then
    notify.warn("links sanitize: scope not found: " .. tostring(scope))
    return
  end
  local n, err = sanitize.path(path)
  if err then
    notify.warn("links sanitize: " .. err .. ": " .. path)
    return
  end
  notify.info(
    n > 0 and string.format("links sanitize: normalized %d link target(s)", n)
      or "links sanitize: nothing to normalize"
  )
end

-- ---------------------------------------------------------------------------
-- dispatch
-- ---------------------------------------------------------------------------

local subcommands = {
  show = do_show,
  create = do_create,
  check = do_check,
  sanitize = do_sanitize,
}

--- Runs `:Markdown links <sub>` (defaults to `create` for a bare path).
---@param argv string[]
---@return nil
function M.run(argv)
  argv = argv or {}
  local sub = argv[1]

  local fn = sub and subcommands[sub]
  if fn then
    table.remove(argv, 1)
    fn(argv)
    return
  end

  -- Backwards compatible: `:Markdown links <path>` == create.
  do_create(argv)
end

--- Completion for `:Markdown links …`: the sub-subcommand, then whatever that
--- sub takes — `show`'s scope (`%` | `cwd` | a file), `create`'s paths.
---@param arglead string
---@param cmdline string?
---@return string[]
function M.complete(arglead, cmdline)
  -- tokens: Markdown(1) links(2) <sub>(3) <arg>(4…). The slot being completed
  -- is one past the last token when arglead is empty, else the last token.
  local tokens = vim.split(vim.trim(cmdline or ""), "%s+")
  local sub = tokens[3]
  local slot = (arglead == "") and (#tokens + 1) or #tokens

  if sub and slot >= 4 then
    if sub == "show" then
      -- One scope argument only; nothing to offer past it.
      if slot > 4 then return {} end
      local out = {}
      if vim.startswith("%", arglead) then out[#out + 1] = "%" end
      if vim.startswith("cwd", arglead) then out[#out + 1] = "cwd" end
      vim.list_extend(out, vim.fn.getcompletion(arglead, "file"))
      return out
    end
    -- `create` takes one or more filesystem paths (plus its own -r flag,
    -- which markdown_links parses); `check` takes nothing.
    if sub == "create" then return vim.fn.getcompletion(arglead, "file") end
    return {}
  end

  local out = {}
  for name in pairs(subcommands) do
    if vim.startswith(name, arglead) then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

return M
