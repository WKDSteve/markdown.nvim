---@module 'markdown.core.file_refs'
---@brief Find markdown files that link to a given filesystem path.
---@description
--- Project-wide reference search: finds `*.md` files whose links
--- (`link_scan.references`: inline, HTML, `[ref]: target`) resolve (`util.path.resolve_traced`) to a given path. Used by
--- third-party integrations (e.g. a file manager's delete/rename flow) to warn
--- before a linked-to file disappears, or to rewrite links after it moves.
---
--- One caller is now markdown.nvim's own: `core.link_delete` (the `DD` key)
--- asks for the count before offering to delete a file, which is what turns
--- that dialog into a decision. It still only *reports* -- nothing here acts
--- on the result, and `retarget` below produces a string rather than writing
--- one.
---
--- Performance: instead of reading every `*.md` file under the root, a ripgrep
--- prefilter (`rg --files-with-matches`) narrows the set to files that even
--- mention the target's basename, or hold an escape (`%20`) that may spell it,
--- so only those handful of files are read and parsed. What git ignores and
--- hidden folders are searched too: a private note's link breaks like any other. A pure-Lua walk is the fallback when
--- ripgrep isn't installed. Both sync and async entry points share the same
--- candidate → scan pipeline.
---
--- The rg probe goes through `lib.nvim.cross.executable.exists`, which
--- memoizes per name for the whole Neovim process -- including a negative
--- result. Nothing in this module ever installs `rg` itself, so there is no
--- single moment to call `executable.clear("rg")` the way that API expects of
--- its callers. `rg_available` below re-probes on a bounded interval instead:
--- rapid repeated calls (e.g. `DD` pressed several times in a row) still hit
--- the memoized answer, but a user who installs ripgrep mid-session is picked
--- up again within `RECHECK_INTERVAL_NS`, not "never for the rest of the
--- process".

local link_scan = require("markdown.core.link_scan")
local path = require("markdown.util.path")
local share = require("markdown.util.share")
local globbable = require("lib.nvim.fs.globbable")
local collect = require("lib.nvim.fs.collect_recursive")
local executable = require("lib.nvim.cross.executable")
local start_argv = require("markdown.util.start_argv")
local uv = vim.uv or vim.loop

local M = {}

--- How long a negative `rg` probe is trusted before `rg_available` forces a
--- fresh look. Short enough that installing ripgrep mid-session is noticed on
--- the next reference search a user actually runs after that (nobody presses
--- `DD` in a tight loop for 15 real seconds), long enough that it does not
--- erode the memoization this cache exists for.
---@type integer nanoseconds (`uv.hrtime()` units)
local RECHECK_INTERVAL_NS = 15 * 1e9

---@type integer|nil  hrtime() of the next allowed re-probe; nil until the
--- first negative result is observed
local next_recheck_at = nil

--- Whether `rg` is available, re-probing occasionally after a negative result
--- instead of trusting `executable.exists`'s cache for the rest of the
--- process. See the module doc above for why this module -- rather than
--- `lib.nvim.cross.executable` -- owns the invalidation here.
---@param now_fn? fun(): integer  overridable clock; defaults to `uv.hrtime` (test seam)
---@return boolean
local function rg_available(now_fn)
  if executable.exists("rg") then
    next_recheck_at = nil
    return true
  end

  local now = (now_fn or uv.hrtime)()
  if next_recheck_at == nil then
    next_recheck_at = now + RECHECK_INTERVAL_NS
    return false
  end
  if now < next_recheck_at then return false end

  next_recheck_at = now + RECHECK_INTERVAL_NS
  executable.clear("rg")
  return executable.exists("rg")
end

---@class MarkdownFileRef
---@field file           string   Absolute path of the markdown file containing the link.
---@field line           integer  1-indexed line number.
---@field target         string   Raw link target as written (e.g. `./old.md#part`).
---@field kind           string   `Mkdn.Link` kind: `mdlink`, `html_link` or `html_media`.
---@field fragment       string|nil  The `#part` of the target, with the `#`.
---@field display        string   The link as `link_scan` shows it, e.g. `[text](target)`.
---@field base_dir       string|nil  Dir a relative target resolved against (for `retarget`); nil if absolute.
---@field is_absolute    boolean  Whether the raw target was already absolute.
---@field had_dot_prefix boolean  Whether the raw target started with `./` or `.\`.

--- The folders no search enters. Not the shared ignore list: a note in `build`, `out` or `.github` is a note, and
--- its link breaks like any other when the file is deleted. `.claude/worktrees` holds other checkouts of the same
--- repository, whose links lead to their own copy of the file (167000 of 177000 notes in one vault: minutes).
local SKIP = { ".git", "node_modules", ".claude/worktrees" }

--- The ripgrep prefilter pattern: the final path component of `target_path` (works for files and directories), or
--- an escape that may stand for a part of it. Too many candidates cost a read each, one too few is a wrong count.
---@param target_path string
---@return string|nil
local function needle_for(target_path)
  local base = vim.fn.fnamemodify(target_path, ":t")
  if base == "" then return nil end
  local pattern = base:gsub("[%.%+%*%?%(%)%|%[%]{}%^%$\\]", "\\%0") .. "|%[0-9a-f]{2}"
  -- `a&b.md` is `a&amp;b.md` in HTML
  if base:find("[&<>\"']") then pattern = pattern .. "|&[a-z0-9#]+;" end
  return pattern
end

--- Build the `rg --files-with-matches` argv for the prefilter.
---@param root string
---@param needle string
---@return string[]
local function rg_cmd(root, needle)
  local cmd = {
    "rg",
    "--no-config",
    "--files-with-matches",
    "--ignore-case",
    "--text",
    "--no-ignore",
    "--hidden",
    "--color=never",
    "--iglob",
    "*.md",
  }
  for _, name in ipairs(SKIP) do
    vim.list_extend(cmd, { "-g", "!**/" .. name })
  end
  return vim.list_extend(cmd, { "--", needle, root })
end

--- Parse `rg --files-with-matches` stdout into a file list, and report
--- whether rg actually completed a determination. rg exits 0 with matches, 1
--- with none -- both are a real, trustworthy answer. Any other exit code (or
--- none at all, e.g. the process was killed) means rg did NOT determine
--- anything, and callers must not treat that the same as "confirmed zero
--- references": `find_references`/`find_references_async` fall back to the
--- exhaustive glob scan in that case rather than silently reporting an empty
--- list. Collapsing "no matches" and "search failed" into the same `{}` is
--- exactly the kind of ambiguity that turned a delete confirmation ("N other
--- links point at it") into a false "0 others" when rg errored out.
---@param result vim.SystemCompleted
---@return string[] files
---@return boolean determined  false when rg errored and `files` cannot be trusted
local function rg_files(result)
  local files = {}
  -- a killed rg reports code 0 and a signal
  local determined = result.code ~= nil and result.code <= 1 and (result.signal or 0) == 0
  if determined then
    for line in (result.stdout or ""):gmatch("[^\r\n]+") do
      files[#files + 1] = line
    end
  end
  return files, determined
end

--- The `*.md` files among `paths`.
---@param paths string[]
---@return string[]
local function markdown_files(paths)
  return vim.tbl_filter(function(p) return p:lower():match("%.md$") ~= nil end, paths)
end

---@param abs_path string
---@param is_dir boolean
---@return boolean
local function skipped(abs_path, is_dir)
  if not is_dir then return false end
  abs_path = "/" .. abs_path:gsub("\\", "/")
  for _, dir in ipairs(SKIP) do
    if vim.endswith(abs_path, "/" .. dir) then return true end
  end
  return false
end

--- Pure-Lua fallback candidate list: every `*.md` under root, in hidden folders too, without the folders in `SKIP`.
--- `globpath` itself took 1.1 to 7.3 s on a real repository on Windows; this walk is 10 to 20 times
--- faster (lib.nvim `collect_recursive`, measured 2026-11-17).
---@param root string
---@return string[]
---@return boolean complete  false when a folder could not be read
local function glob_files(root)
  local paths, errors = collect.files(globbable(root), { ignore = skipped })
  return markdown_files(paths), errors == nil
end

--- `glob_files` without blocking the editor.
---@param root string
---@param on_done fun(files: string[], complete: boolean)
local function glob_files_async(root, on_done)
  collect.files_async(
    globbable(root),
    { ignore = skipped },
    function(paths, errors) on_done(markdown_files(paths), errors == nil) end
  )
end

--- The target, spelled the way the scanned candidates are spelled.
---
--- `glob_files` puts its root through `globbable`, which rewrites an 8.3
--- short name -- `C:/Users/RUNNER~1/...`, what `%TEMP%` and `tempname()`
--- expand to for a profile name longer than eight characters -- into the long
--- form, because glob reads `~` as a home-directory reference. Every
--- candidate path, and so every link resolved against its directory, then
--- carries the LONG form, while `wanted` was built from the caller's
--- `target_path`, still short. Two spellings of one file never compare equal,
--- and find_references answered "no references" for a file that has them.
---
--- That is this function's worst failure mode: the delete-confirm caller
--- cannot tell "confirmed nothing links here" from "the comparison missed",
--- and would offer to delete a file out from under live links. Putting the
--- target through the same rewrite keeps both sides in one spelling.
---@param target_path string
---@return string
local function comparable(target_path) return globbable(target_path) end

---@class Mkdn.WantedFile
---@field name string  The file name, lower case.
---@field is fun(p: string): boolean  `path.same_file` of it.

---@param target_path string
---@return Mkdn.WantedFile
local function wanted_file(target_path)
  local p = comparable(target_path)
  return { name = vim.fn.tolower(vim.fs.basename((p:gsub("[/\\]+$", "")))), is = path.same_file(p) }
end

--- Whether `target`, written in a file of `dir`, points at the wanted file. `t.md#part` is a link to t.md, unless a
--- file has that very name.
---@param target string
---@param dir string
---@param is_wanted fun(p: string): boolean
---@return boolean hit
---@return string|nil base_used
---@return boolean is_absolute
---@return string|nil fragment  the `#part` that does not belong to the file name
local function points_at(target, dir, is_wanted)
  local resolved, base_used, is_abs = path.resolve_traced(target, dir)
  if resolved and is_wanted(resolved) then return true, base_used, is_abs, nil end
  local file, fragment = target:match("^([^#]+)(#.*)$")
  if not file or share.stat(resolved, dir) then return false, nil, false, nil end
  resolved, base_used, is_abs = path.resolve_traced(file, dir)
  return resolved ~= nil and is_wanted(resolved), base_used, is_abs, fragment
end

--- Add the links in `file` that point at `wanted` to `out`. The file is read whole so fenced code
--- blocks are skipped (link_scan.references is fence-aware).
---
--- ERR-11: a candidate surviving the rg/glob prefilter can still fail to read
--- here (permission error, or it vanished in the TOCTOU window between that
--- listing and this call) -- `readfile` is pcall'd exactly because of that.
--- A file that fails to read contributes nothing to `out`, which looks
--- identical to a file that read fine and simply had no matching link. The
--- return value keeps that apart: with one `false` the list is a lower bound,
--- not a confirmed count -- the same distinction `rg_files` already draws for
--- an errored rg run, just at the per-file read instead of the whole search.
---@param file string
---@param wanted Mkdn.WantedFile
---@param out MarkdownFileRef[]
---@return boolean read  false when the file could not be read
local function scan_file(file, wanted, out)
  local ok, lines = pcall(vim.fn.readfile, file)
  if not ok or not lines then return false end
  local file_dir = vim.fn.fnamemodify(file, ":h")
  for _, lk in ipairs(link_scan.references(lines)) do
    if not lk.target:match("^#") and path.may_name(lk.target, wanted.name) then
      local hit, base_used, is_abs, fragment = points_at(lk.target, file_dir, wanted.is)
      if hit then
        out[#out + 1] = {
          file = file,
          line = lk.lnum,
          target = lk.target,
          kind = lk.kind,
          fragment = fragment,
          display = lk.display,
          base_dir = base_used,
          is_absolute = is_abs,
          had_dot_prefix = lk.target:match("^%.[/\\]") ~= nil,
        }
      end
    end
  end
  return true
end

---@param files string[]
---@param wanted Mkdn.WantedFile
---@param complete boolean  false when `files` may lack some
---@return MarkdownFileRef[]
---@return boolean determined  false when a candidate file or a folder could not be read
local function scan(files, wanted, complete)
  local out = {}
  for _, file in ipairs(files) do
    if not scan_file(file, wanted, out) then complete = false end
  end
  return out, complete
end

--- How long `scan_async` reads before it lets the editor go on.
local SLICE_NS = 10 * 1e6

--- `scan` in slices on the main loop.
---@param files string[]
---@param wanted Mkdn.WantedFile
---@param complete boolean
---@param callback fun(refs: MarkdownFileRef[], determined: boolean)
local function scan_async(files, wanted, complete, callback)
  local out, i = {}, 0
  local function slice()
    local stop_at = uv.hrtime() + SLICE_NS
    while i < #files do
      i = i + 1
      if not scan_file(files[i], wanted, out) then complete = false end
      -- a timer, not `vim.schedule`: scheduled calls run before the next key is read
      if uv.hrtime() >= stop_at then return vim.defer_fn(slice, 1) end
    end
    callback(out, complete)
  end
  slice()
end

--- Find every `*.md` file under `root` whose link(s) resolve to `target_path`.
--- Synchronous. Uses the ripgrep prefilter when available, else globs.
---@param target_path string  Absolute filesystem path being searched for.
---@param opts? { root?: string }  `root` defaults to the current working directory.
---@return MarkdownFileRef[]
---@return boolean determined  false when a candidate file could not be read,
---  so the list above is a lower bound, not a confirmed count (ERR-11).
function M.find_references(target_path, opts)
  opts = opts or {}
  if not target_path or target_path == "" then return {}, true end

  -- Canonicalize the root BEFORE it reaches either candidate source. rg is
  -- handed this root and echoes it back in every path it reports, and
  -- glob_files rewrites it anyway -- so resolving here once is what keeps the
  -- candidates and `wanted` in a single spelling. Fixing only `wanted` moves
  -- the mismatch from the glob path to the rg path instead of removing it.
  local root = comparable(opts.root or vim.fn.getcwd())
  local wanted = wanted_file(target_path)
  local needle = needle_for(target_path)

  local files
  local complete = true
  if needle and rg_available() then
    local rg_result, determined =
      rg_files(vim.system(start_argv(rg_cmd(root, needle)), { text = true }):wait())
    -- An errored rg run (root vanished, permission denied, killed, ...) is
    -- "we don't know", not "zero candidates" -- fall back to the exhaustive
    -- glob so a real answer, not a false negative, reaches the caller.
    files = rg_result
    if not determined then
      files, complete = glob_files(root)
    end
  else
    files, complete = glob_files(root)
  end

  return scan(files, wanted, complete)
end

--- Async variant: identical result to `find_references`, but the (potentially
--- slow) candidate discovery runs off the main loop via `vim.system`. The
--- `callback` receives the ref list and the same `determined` flag
--- `find_references` returns (ERR-11: false when a candidate file could not
--- be read, so `refs` is a lower bound), scheduled on the main loop so it may
--- touch buffers/vim state freely. The candidates are read in slices, and the walk
--- without ripgrep is asynchronous too, so the editor stays usable in a large tree.
---@param target_path string
---@param opts? { root?: string }
---@param callback fun(refs: MarkdownFileRef[], determined: boolean)
function M.find_references_async(target_path, opts, callback)
  opts = opts or {}
  if not target_path or target_path == "" then
    vim.schedule(function() callback({}, true) end)
    return
  end

  -- Canonicalize the root BEFORE it reaches either candidate source. rg is
  -- handed this root and echoes it back in every path it reports, and
  -- glob_files rewrites it anyway -- so resolving here once is what keeps the
  -- candidates and `wanted` in a single spelling. Fixing only `wanted` moves
  -- the mismatch from the glob path to the rg path instead of removing it.
  local root = comparable(opts.root or vim.fn.getcwd())
  local wanted = wanted_file(target_path)
  local needle = needle_for(target_path)

  local function without_rg()
    glob_files_async(
      root,
      function(files, complete) scan_async(files, wanted, complete, callback) end
    )
  end

  if needle and rg_available() then
    vim.system(start_argv(rg_cmd(root, needle)), { text = true }, function(result)
      local files, determined = rg_files(result)
      -- the scan and the walk use vim.fn.*, which needs the main loop
      vim.schedule(function()
        if determined then return scan_async(files, wanted, true, callback) end
        without_rg()
      end)
    end)
  else
    without_rg()
  end
end

--- Re-express a moved/renamed target in the same style the original ref used,
--- so an auto-updated link reads the way the author wrote it:
---   - absolute original          → absolute new path (slash-normalized)
---   - relative-to-a-base original → new path relative to that same base,
---                                   preserving a leading `./` when it doesn't
---                                   climb up
---   - `t%20x.md#part`            → escapes and the `#part` are kept
--- Falls back to a cwd-relative path if the ref carries no base info.
---@param ref MarkdownFileRef
---@param new_abs_path string  New absolute path of the moved/renamed file.
---@return string  The link target to write in place of `ref.target`.
function M.retarget(ref, new_abs_path)
  local out
  if ref.is_absolute then
    out = path.literal(new_abs_path)
  else
    local base = ref.base_dir or vim.fn.getcwd()
    out = path.relative_to(base, new_abs_path)
    if ref.had_dot_prefix and not out:match("^%.%.?/") and out ~= "." then out = "./" .. out end
    if out:match("^~") then out = "./" .. out end -- a bare `~x.md` is read as a home folder
  end
  local old = ref.target:sub(1, #ref.target - #(ref.fragment or ""))
  -- escaped before, or a blank that `[t](old.md)` cannot hold without angle brackets: escape. Letters like `Ü` are
  -- written the way the old target wrote them.
  if old:find("%%%x%x") or (out:find("%s") and not old:find("%s")) then
    local plain = old:find("%%[89A-Fa-f]%x") and "[^%w%-%._~/:]" or "[^%w%-%._~/:\128-\255]"
    out = out:gsub(plain, function(c) return ("%%%02X"):format(c:byte()) end)
  end
  return out .. (ref.fragment or "")
end

-- Exposed for tests only.
M._rg_available = rg_available
M._RG_RECHECK_INTERVAL_NS = RECHECK_INTERVAL_NS

return M
