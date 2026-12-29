---@module 'markdown.util.path'
---@brief Robust, cross-platform resolution of link targets to filesystem paths.
---@description
--- The single source of truth for turning a raw link target (as written in a
--- markdown file / HTML attribute) into an absolute path. Fixes two classes of
--- bug that the old per-handler resolvers shared on Windows:
---   * `vim.fn.fnamemodify(:p)` does not reliably collapse `.`/`..` segments or
---     mixed `/`+`\` separators, so `bufdir\.\foo` survived verbatim.
---   * relative links were only ever resolved against the *buffer* directory,
---     which breaks links authored relative to the project root (cwd).
--- Resolution tries each candidate base in order (buffer dir, then cwd) and
--- returns the first that exists; if none exist it returns the buffer-relative
--- candidate so the caller can report a clean, normalized path.
---
--- Cross-platform primitives (Windows-drive detection, cwd, OS-native separator
--- output) are delegated to lib.nvim when present, with inline fallbacks so the
--- plugin still works standalone.
---
--- A path that a document leads to on another computer is never looked at here (`markdown.util.share`): it comes back as
--- if nothing were there, and the caller that opens it on a key asks first and resolves again with the answer.

local M = {}

local uv = vim.uv or vim.loop
local share = require("markdown.util.share")

-- Soft dependency on lib.nvim's cross-platform helpers (see [[lib-nvim-dependency]]).
local function optional(mod)
  local ok, m = pcall(require, mod)
  if ok then return m end
  return nil
end

local lib_has_win_sep = optional("lib.nvim.cross.fs.separators.has_win_sep")
local lib_cwd = optional("lib.nvim.cross.fs._cwd")
local lib_sep_norm = optional("lib.nvim.cross.fs.separators.normalize")
local lib_unify = optional("lib.nvim.cross.fs.separators.unify_slashes")
local lib_collapse = optional("lib.nvim.cross.fs.separators.collapse_dots")
-- an older lib.nvim makes `/server/x` of the share `//server/share/../x`: then the copy below does it
if lib_collapse and lib_collapse("//s/s/../x", { win = true }) ~= "//s/s/x" then
  lib_collapse = nil
end
local lib_expand_path = optional("lib.nvim.cross.fs.expand_path")
local lib_same_file = optional("lib.nvim.fs.same_file")

--- Expand `~` and environment variables in a path, and nothing else.
---
--- Deliberately **not** `vim.fn.expand`. That is Vim's filename expansion:
--- a backtick span in its argument is a *command substitution*, run through
--- `&shell`. Every caller below hands it a link target read out of a Markdown
--- buffer, so `![x](`mkdir /tmp/pwned; echo a.png#`)` was arbitrary command
--- execution from opening a file and putting the cursor on it -- confirmed,
--- the directory appeared. It also expands `%`, `#` and `<cfile>`, none of
--- which is meaningful in a link target either.
---@param p string
---@return string
local function expand_path(p)
  if lib_expand_path then return lib_expand_path(p) end
  -- Fallback with the same contract, for a load without lib.nvim present.
  if type(p) ~= "string" or p == "" then return p end
  local out = p
  if out:sub(1, 1) == "~" then
    local home = uv.os_homedir()
    if home then out = home .. out:sub(2) end
  end
  out = out:gsub("%%([%w_]+)%%", function(n) return vim.env[n] or ("%" .. n .. "%") end)
  out = out:gsub("%${([%w_]+)}", function(n) return vim.env[n] or ("${" .. n .. "}") end)
  out = out:gsub("%$([%w_]+)", function(n) return vim.env[n] or ("$" .. n) end)
  return out
end
local lib_relpath = optional("lib.nvim.fs.relpath")

--- True when `p` starts with a Windows drive prefix (`C:/` or `C:\`).
---@param p string
---@return boolean
local function has_drive(p)
  if lib_has_win_sep then return lib_has_win_sep(p) and true or false end
  return p:match("^%a:[/\\]") ~= nil
end

--- Current working directory (libuv-based, version-compatible).
---@return string
local function cwd()
  if lib_cwd then return lib_cwd() end
  return (uv and uv.cwd()) or vim.fn.getcwd()
end

--- Convert a finished slash-space path to the OS-native separator style for
--- the return value (backslashes on Windows). Internal computation stays in
--- slash-space; this only runs at the boundary.
---@param p string
---@return string
local function to_os(p)
  if lib_sep_norm then
    local ok, r = pcall(lib_sep_norm, p)
    if ok and type(r) == "string" then return r end
  end
  if share.is_windows() then return (p:gsub("/", "\\")) end
  return p
end

--- Canonicalize separators to forward slashes for internal splitting/joining.
---@param p string
---@return string
local function to_slashes(p)
  if lib_unify then return lib_unify(p) end
  return (p:gsub("\\", "/"))
end

--- True for absolute paths on any platform (POSIX `/…` or Windows `C:/…`).
--- Expects a slash-space path.
---@param p string
---@return boolean
local function is_absolute(p) return p:match("^/") ~= nil or has_drive(p) end

--- Collapse `.`/`..` segments and repeated separators; returns slash form.
--- Keeps a leading `/` (POSIX root) and a `C:` drive prefix intact, and never
--- pops past either of them. On Windows the same goes for the `//server/share` of
--- a path on a share. Delegates to lib.nvim; the inline fallback mirrors
--- `lib.nvim.cross.fs.separators.collapse_dots` exactly.
---@param p string
---@return string
-- luacheck: push ignore 542 -- deliberately empty branches below (self-documenting no-ops)
local function collapse(p)
  p = to_slashes(p)
  local on_share = p:find("^//+[^/]") ~= nil and share.is_windows()
  if lib_collapse then return lib_collapse(p, { win = on_share }) end
  local leading = on_share and "//" or p:match("^/") and "/" or ""
  -- how many segments behind `//` stay: the server and the share, or a device path (`//?/C:`, `//?/UNC/server/share`)
  local pinned = not on_share and 0 or p:lower():match("^//+[?.]/+unc/") and 4 or 2
  local segs = {}
  for seg in p:gmatch("[^/]+") do
    if seg == "." and on_share and #segs == 0 then
      segs[1] = seg
    elseif seg == "." then
      -- drop
    elseif seg == ".." then
      local top = segs[#segs]
      if top and top:match("^%a:$") then
        -- at a Windows drive root ('C:'): '..' is a no-op, drop it
      elseif on_share and #segs <= pinned then
        -- at the share: '..' is a no-op, drop it
      elseif #segs > 0 and top ~= ".." then
        table.remove(segs)
      elseif leading == "" then
        -- relative path climbing above its base: keep the `..`
        table.insert(segs, seg)
      end
      -- POSIX absolute at root: a `..` is a no-op (drop it)
    else
      table.insert(segs, seg)
    end
  end
  return leading .. table.concat(segs, "/")
end
-- luacheck: pop

--- Normalize a path *logically*: expand `~`/env vars, unify separators to
--- forward slashes, collapse `.`/`..`. Deterministic and platform-independent;
--- does not touch the filesystem and does not make relative paths absolute.
--- (For an OS-native, real-world path use `M.resolve`.)
---@param p string
---@return string
function M.normalize(p)
  -- Separators are still unified first, though the reason is now historical:
  -- vim.fn.expand() treated a bare backslash as an escape and ate it, so
  -- "a\b\c" came back as "abc". expand_path does not, but the order costs
  -- nothing and the result is the same.
  return collapse(expand_path(to_slashes(p)))
end

--- `M.normalize` for the name of a real file: `~` and `$NAME` are part of the name.
---@param p string
---@return string
function M.literal(p) return collapse(to_slashes(p)) end

--- Ordered list of base directories a relative target is resolved against.
---@param first_base? string  Override for the primary base (defaults to the
---                            current buffer's directory — the markdown
---                            convention). Pass the containing file's own
---                            directory when resolving links found while
---                            scanning a file on disk that isn't the current
---                            buffer.
---@return string[]
local function candidate_bases(first_base)
  local raw = { first_base or vim.fn.expand("%:p:h"), cwd() } -- file dir, project root/cwd
  local bases = {}
  for _, dir in ipairs(raw) do
    if dir and dir ~= "" then bases[#bases + 1] = collapse(to_slashes(dir)) end
  end
  return require("lib.lua.tables").dedup_list(bases)
end

---@param base string
---@param p string
---@return string
local function join(base, p) return (base:gsub("/$", "")) .. "/" .. p end

--- On a non-Windows host, a literal `C:/...` prefix (e.g. a link authored on
--- Windows, opened on POSIX) has no filesystem meaning. When the path as
--- written doesn't exist, retry with the drive prefix stripped and treated
--- as a POSIX absolute path; use that instead when it exists on disk.
---@param collapsed string  Already-collapsed, slash-form absolute path.
---@return string
local function drive_fallback_if_exists(collapsed)
  if share.is_windows() then return collapsed end
  if not has_drive(collapsed) then return collapsed end
  local stripped = "/" .. (collapsed:gsub("^%a:/?", ""))
  if uv.fs_stat(stripped) then return stripped end
  return collapsed
end

--- `target` with `~` and variables expanded, unless a file or folder has the literal name (`$HOME.md`).
---@internal
---@param target string
---@param first_base? string
---@param yes? string  See `markdown.util.share`.
---@return string
local function expand_target(target, first_base, yes)
  local plain = to_slashes(target)
  local expanded = to_slashes(expand_path(plain))
  if expanded == plain or plain:match("^~") then return expanded end
  if is_absolute(plain) then
    return share.stat(collapse(plain), first_base, yes) and plain or expanded
  end
  for _, base in ipairs(candidate_bases(first_base)) do
    if share.stat(collapse(join(base, plain)), first_base, yes) then return plain end
  end
  return expanded
end

--- `target` with its `%XX` escapes decoded: a link writes `sp%20ace.md` for the file `sp ace.md`.
---@param target string
---@return string
function M.percent_decode(target)
  return (
    target:gsub("%%(%x%x)", function(hex)
      if hex ~= "00" then return string.char(tonumber(hex, 16)) end
    end)
  )
end

--- The absolute path for `p`: under its literal name when that exists (`100%41.md` is a file name too), else decoded.
---@internal
---@param p string
---@param first_base? string
---@param yes? string
---@return string path
---@return boolean exists
local function on_disk(p, first_base, yes)
  local literal = collapse(p)
  if share.stat(literal, first_base, yes) then return literal, true end
  local decoded = collapse(M.percent_decode(p))
  return decoded, decoded ~= literal and share.stat(decoded, first_base, yes) ~= nil
end

--- One spelling per folder, to ask whether one absolute path lies in another (for "is it the same file" there is
--- `same_file`, which asks the disk): links in the folder part are resolved (a buffer opened as
--- `~/.config/nvim/x.md` lives in the dotfiles folder the link points at), and upper and lower case count as one only
--- where the file system does the same.
---@param p string
---@return string
function M.key(p)
  p = collapse(to_slashes(p))
  local dir, name = p:match("^(.*)/([^/]+)$")
  local real = dir and not share.foreign(p) and uv.fs_realpath(dir == "" and "/" or dir)
  if real then p = to_slashes(real):gsub("/$", "") .. "/" .. name end
  if share.is_windows() or vim.fn.has("mac") == 1 then p = p:lower() end
  return p
end

--- libuv hands the device and file numbers to Lua as a double, which holds no integer above 2^53 exactly: two files
--- whose numbers differ only there read as equal (NTFS numbers are often that large).
local EXACT_BELOW = 2 ^ 53

---@param st { dev: number, ino: number }
---@return boolean
local function exact_numbers(st)
  -- a number with its highest bit set (NTFS) arrives negative, and is rounded just the same
  return math.abs(st.dev) < EXACT_BELOW and math.abs(st.ino) < EXACT_BELOW
end

--- What two stat results say about being one file: lib.nvim's `same_file`, or with an older lib.nvim the numbers
--- alone. nil: they cannot tell.
---@param a uv.fs_stat.result
---@param b uv.fs_stat.result
---@return boolean|nil
local function by_stat(a, b)
  if lib_same_file then return (lib_same_file(a, b)) end
  if a.ino ~= b.ino or a.dev ~= b.dev then return false end
  if a.ino ~= 0 and exact_numbers(a) then return true end
  return nil
end

--- Whether two existing spellings that differ in case only are one entry, asked of the folder listings, which need no
--- numbers: where a part differs, a folder that folds case has one entry for both, one that does not has two.
--- Anything it cannot tell is "no".
---@param a string  Absolute, forward slashes.
---@param b string  The same but for upper and lower case.
---@return boolean
local function one_entry(a, b)
  local as, bs = vim.split(a, "/", { plain = true }), vim.split(b, "/", { plain = true })
  if #as ~= #bs then return false end
  for i = 1, #as do
    if as[i] ~= bs[i] then
      local parent = table.concat(as, "/", 1, i - 1)
      local handle =
        uv.fs_scandir(parent == "" and "/" or (parent:match("^%a:$") and parent .. "/" or parent))
      if not handle then return false end
      local wanted, found = vim.fn.tolower(as[i]), 0
      while true do
        local name = uv.fs_scandir_next(handle)
        if not name then break end
        if vim.fn.tolower(name) == wanted then found = found + 1 end
      end
      if found ~= 1 then return false end
    end
  end
  return true
end

--- A test for "names the same file as `p`", for absolute paths. Two spellings that differ in case only are one file
--- when the disk says so (a Windows drive mounted on Linux folds case, a Linux folder does not); when there is nothing
--- on disk to ask, the habit of the system decides. Main loop only.
---@param p string
---@return fun(other: string): boolean
function M.same_file(p)
  local lower = vim.fn.tolower
  ---@param q string
  ---@return string
  local function real_folder(q)
    local dir, name = q:match("^(.*)/([^/]+)$")
    local real = dir and not share.foreign(q) and uv.fs_realpath(dir == "" and "/" or dir)
    return real and (to_slashes(real):gsub("/$", "") .. "/" .. name) or q
  end
  p = collapse(to_slashes(p))
  local name, wanted, stat = lower(vim.fs.basename(p)), real_folder(p), share.stat(p)
  local folded = lower(wanted)
  local folds = share.is_windows() or vim.fn.has("mac") == 1
  return function(other)
    other = collapse(to_slashes(other))
    if lower(vim.fs.basename(other)) ~= name then return false end
    other = real_folder(other)
    if other == wanted then return true end
    if lower(other) ~= folded then return false end
    local st = stat and share.stat(other)
    if stat and st then
      local same = by_stat(stat, st)
      if same == false then return false end
      -- equal and exact numbers are proof; for rounded or missing ones the folders are asked
      return (same == true and exact_numbers(st)) or one_entry(wanted, other)
    end
    return folds
  end
end

--- Whether the link `target` may point at a file called `name`, judged by its last component alone and without the
--- disk. A search asks this of every link before it resolves one.
---@param target string
---@param name string  A lower-case file name.
---@return boolean
function M.may_name(target, name)
  target = to_slashes(target)
  for _, t in ipairs({ target, (target:gsub("#.*$", "")) }) do
    for _, spelled in ipairs({ t, M.percent_decode(t) }) do
      local last = to_slashes(spelled):gsub("/+$", ""):match("[^/]*$")
      -- a dot folder or a variable says nothing about the name
      if last:match("^%.*$") or last:find("[$~]") or last:find("%%[%w_]+%%") then return true end
      if vim.fn.tolower(last) == name then return true end
    end
  end
  return false
end

--- Resolve a raw link target to an absolute filesystem path (OS-native seps),
--- against an explicit base directory list (see `candidate_bases`).
---@param target string
---@param first_base? string
---@param yes? string
---@return string|nil path
local function resolve_impl(target, first_base, yes)
  if not target or target == "" then return nil end
  if target:match("^%w[%w+.%-]*://") then return target end

  local expanded = expand_target(target, first_base, yes)

  if is_absolute(expanded) then
    return to_os(drive_fallback_if_exists((on_disk(expanded, first_base, yes))))
  end

  local first
  for _, base in ipairs(candidate_bases(first_base)) do
    local cand, exists = on_disk(join(base, expanded), first_base, yes)
    if not first then first = cand end
    if exists then return to_os(cand) end
  end

  return to_os(first or collapse(expanded))
end

--- Resolve a raw link target to an absolute filesystem path (OS-native seps).
--- URLs (scheme://…) are returned unchanged. Absolute paths are only
--- normalized. Relative paths are joined against each candidate base in order;
--- the first that exists on disk wins. If none exist, the buffer-relative
--- candidate is returned so the caller can notify with a clean path.
---@param target string
---@param yes? string  What the user agreed to when asked about another computer (`markdown.util.share`).
---@return string|nil path  Resolved path, original URL, or nil for empty input.
function M.resolve(target, yes) return resolve_impl(target, nil, yes) end

--- `uv.fs_stat` for what `M.resolve` returned; nil for an address (`scheme://...`), which is never a file. Windows takes
--- `..` out of a name by its text alone and finds `notes.md` under `foo://x/../../notes.md`, while whoever opens that
--- text acts on the scheme.
---@param p string
---@return uv.fs_stat.result|nil
function M.stat(p)
  if require("markdown.util.ask_program").has_scheme(p) then return nil end
  return uv.fs_stat(p)
end

--- The path a `file:` address names. A `#` starts a fragment, unless there is a file with it in its name. Looks at the
--- disk: the user was asked about the computer before.
---@param address string
---@param yes? string  What the user agreed to (`markdown.util.share`)
---@return string|nil path
function M.from_address(address, yes)
  local uri = require("lib.nvim.uri")
  address = uri.as_file(address) or address
  ---@param text string
  ---@return string|nil
  local function name(text)
    local ok, file = pcall(uri.to_fname, text)
    if not ok or file == "" then return nil end
    -- `file:////server/x`: the conversion does not leave the two separators
    local host = share.is_windows() and require("lib.nvim.fs.foreign_host")(text)
    local on_share = "//" .. file:gsub("^[/\\]+", "")
    if host and share.host(on_share) == host then file = on_share end
    return M.literal(file)
  end
  local whole = address:find("[#?]") and name((address:gsub("#", "%%23"):gsub("?", "%%3F")))
  if whole and share.stat(whole, nil, yes) then return to_os(whole) end
  local file = name(address)
  return file and to_os(file)
end

--- Like `M.resolve`, but resolves relative targets against `base_dir` first
--- (instead of the current buffer's directory) before falling back to cwd.
--- For resolving links found while scanning a file on disk that is not the
--- current buffer (e.g. a project-wide reference search).
---@param target string
---@param base_dir string
---@return string|nil path
function M.resolve_from(target, base_dir) return resolve_impl(target, base_dir) end

--- Like `M.resolve_from`, but also reports *how* the target resolved, so a
--- caller can later re-express a moved/renamed target in the same style the
--- original link used (relative-to-a-base vs absolute vs URL). This is what
--- lets a rename rewrite `./old.md` -> `./new.md` and `docs/old.md` ->
--- `docs/new.md` instead of collapsing every link to one canonical form.
---@param target string
---@param base_dir string
---@return string|nil path        Resolved path (OS-native), URL, or nil.
---@return string|nil base_used   The base dir a *relative* target resolved
---                               against (slash-normalized); nil for
---                               absolute paths and URLs.
---@return boolean is_absolute    True when the raw target was already absolute.
function M.resolve_traced(target, base_dir)
  if not target or target == "" then return nil, nil, false end
  if target:match("^%w[%w+.%-]*://") then return target, nil, false end

  local expanded = expand_target(target, base_dir)
  if is_absolute(expanded) then
    return to_os(drive_fallback_if_exists((on_disk(expanded, base_dir)))), nil, true
  end

  local first, first_base
  for _, base in ipairs(candidate_bases(base_dir)) do
    local cand, exists = on_disk(join(base, expanded), base_dir)
    if not first then
      first, first_base = cand, base
    end
    if exists then return to_os(cand), base, false end
  end

  return to_os(first or collapse(expanded)), first_base, false
end

--- POSIX-style relative path from `base_dir` to `target_path`, using `..`
--- segments where the target isn't a descendant of the base. Both sides are
--- names of real files: a `$NAME` in them stays as it is. `.`/`..` are collapsed
--- first (no filesystem access). Returns "." when the two paths are the same
--- directory.
---
--- Delegates the actual computation to lib.nvim.fs.relpath when present
--- (identical common-ancestor-climb algorithm, upstreamed from this
--- function — see lib.nvim commit 43b49db); as a bonus that version also
--- correctly declines to climb across differing Windows drive letters,
--- which this file's inline fallback below does not guard against.
---@param base_dir string
---@param target_path string
---@return string
function M.relative_to(base_dir, target_path)
  local b = M.literal(base_dir)
  local t = M.literal(target_path)

  -- between two shares, or a share and a drive, no `..` leads
  local from, to = b:match("^//[^/]+/[^/]+"), t:match("^//[^/]+/[^/]+")
  if (from or ""):lower() ~= (to or ""):lower() then return t end

  if lib_relpath then
    local ok, rel = pcall(lib_relpath, t, b)
    if ok and type(rel) == "string" then return rel end
  end

  local bp, tp = {}, {}
  for seg in b:gmatch("[^/]+") do
    bp[#bp + 1] = seg
  end
  for seg in t:gmatch("[^/]+") do
    tp[#tp + 1] = seg
  end

  local i = 1
  while bp[i] and tp[i] and bp[i] == tp[i] do
    i = i + 1
  end

  local parts = {}
  for _ = i, #bp do
    parts[#parts + 1] = ".."
  end
  for j = i, #tp do
    parts[#parts + 1] = tp[j]
  end

  return #parts > 0 and table.concat(parts, "/") or "."
end

--- The loaded buffer of a file. Not `bufnr(path)`: that takes its argument for a pattern, and answers `a.md.bak` for an
--- `a.md` that is not open.
---@param p string
---@return integer|nil bufnr
function M.loaded_buffer(p)
  -- compares the names first: this runs for every file of a batch against every open buffer
  local same = M.same_file(vim.fn.fnamemodify(p, ":p"))
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].buftype == "" then
      local name = vim.api.nvim_buf_get_name(bufnr)
      if name ~= "" and same(name) then return bufnr end
    end
  end
  return nil
end

return M
