---@module 'markdown.commands.create'
--- `:Markdown create fs` — create filesystem entries for the markdown-link
--- targets found in the given range (visual selection) or, without a range,
--- the whole buffer. Existing paths are left untouched.
local notify = require("markdown.util.notify").create("[markdown.commands.create]")

local M = {}

local uv = vim.uv or vim.loop
local expand_path = require("lib.nvim.cross.fs.expand_path")
local share = require("markdown.util.share")

---@param p string
---@return boolean
local function is_absolute(p)
  return p:match("^/") ~= nil or p:match("^%a:[/\\]") ~= nil or share.host(p) ~= nil
end

--- `target` as an absolute path, relative to the buffer dir. Its variables are left alone.
---@param target string
---@param base_dir string
---@return string
local function locate(target, base_dir)
  local folder = is_absolute(target) and ""
    or ((base_dir ~= "" and base_dir) or vim.fn.getcwd()) .. "/"
  -- `new.md#section` asks for new.md, unless a file has that very name. Only the last component: a folder may be `C#`.
  -- Only the link is decoded: the folder of the note is a real name, also one like `a%20b`.
  if not uv.fs_stat(folder .. target) then
    target = require("markdown.util.path").percent_decode((target:gsub("#[^/\\]*$", "")))
  end
  return vim.fn.fnamemodify(folder .. target, ":p")
end

--- Resolve a link target the way following the link does: the literal name if it exists, then the one with `~` and
--- variables expanded. With neither on disk, `$NAME` is a variable when it stands for a folder that is not there under
--- its literal name and the path with its value is absolute (`$NOTES/x.md`), else a part of the name to create.
---@param target string
---@param base_dir string
---@return string
local function resolve(target, base_dir)
  -- expand_path, not vim.fn.expand (SEC-34): `target` is a link target
  -- the user typed when creating the file, not a Vim cmdline special.
  local expanded = expand_path(target)
  if expanded == target or target:match("^~") then return locate(expanded, base_dir) end
  local literal, meant = locate(target, base_dir), locate(expanded, base_dir)
  if uv.fs_stat(literal) then return literal end
  if uv.fs_stat(meant) then return meant end
  local folder = target:match("^(.-%$[^/\\]*)[/\\]") or target:match("^(.-%%[%w_]+%%[^/\\]*)[/\\]")
  if folder and is_absolute(expanded) and not uv.fs_stat(locate(folder, base_dir)) then
    return meant
  end
  return literal
end

--- Ensure a path exists. Trailing slash => directory, otherwise a file (with
--- its parent directories).
---@param path string
---@return "created"|"exists"|"error"
local function ensure_path(path)
  if uv.fs_stat(path) then return "exists" end

  if path:match("[/\\]$") then
    local ok, res = pcall(vim.fn.mkdir, path, "p")
    return (ok and res == 1) and "created" or "error"
  end

  local dir = vim.fn.fnamemodify(path, ":h")
  if dir and dir ~= "" and vim.fn.isdirectory(dir) == 0 then
    local ok = pcall(vim.fn.mkdir, dir, "p")
    if not ok then return "error" end
  end

  local fh = io.open(path, "a")
  if not fh then return "error" end
  fh:close()
  return "created"
end

--- Whether a link target denotes a local filesystem path we should create.
---@param target string
---@return boolean
local function is_local_path(target)
  if target == "" then return false end
  if target:match("^#") then return false end -- in-document anchor
  if target:match("^%a[%w+.-]*://") then return false end -- url scheme (http, file, ...)
  -- any other scheme (mailto:, tel:, data:); one letter is a Windows drive
  if target:match("^%a[%w+.-]+:") then return false end
  return true
end

--- Whether the target, as written or with its variables and escapes resolved, is on another computer.
---@param target string
---@param base_dir string
---@return boolean
local function leads_away(target, base_dir)
  local util = require("markdown.util.path")
  local dir = base_dir ~= "" and base_dir or nil
  for _, t in ipairs({ target, expand_path(target) }) do
    for _, spelled in ipairs({ t, util.percent_decode(t) }) do
      if share.foreign(spelled, dir) then return true end
    end
  end
  return false
end

---@internal
---@param lines string[]
---@param base_dir string
---@param first integer    line number of `lines[1]` in the buffer
---@param in_code boolean[]  per buffer line: inside a fenced code block
local function do_fs(lines, base_dir, first, in_code)
  local scan = require("markdown.core.link_scan")
  local created, existed, errors, foreign = {}, 0, {}, 0
  local seen = {}

  for i, line in ipairs(lines) do
    -- a link shown in a code block is an example, not a file somebody wants
    for _, lk in ipairs(in_code[first + i - 1] and {} or scan.from_line(line, i)) do
      if lk.kind == "mdlink" and leads_away(lk.target, base_dir) then
        foreign = foreign + 1
      elseif lk.kind == "mdlink" and is_local_path(lk.target) then
        local path = resolve(lk.target, base_dir)
        if not seen[path] then
          seen[path] = true
          local status = ensure_path(path)
          if status == "created" then
            created[#created + 1] = path
          elseif status == "exists" then
            existed = existed + 1
          else
            errors[#errors + 1] = path
          end
        end
      end
    end
  end

  if foreign > 0 then
    notify.warn(("create fs: %d link(s) to another computer left alone"):format(foreign))
  end
  if #created == 0 and existed == 0 and #errors == 0 then
    notify.info("create fs: no local markdown-link paths found")
    return
  end

  notify.info(
    string.format(
      "create fs: %d created, %d already existed%s",
      #created,
      existed,
      #errors > 0 and (", " .. #errors .. " failed") or ""
    )
  )
  if #errors > 0 then notify.warn("create fs failed for:\n  " .. table.concat(errors, "\n  ")) end
end

local subcommands = {
  fs = do_fs,
}

--- Runs `:Markdown create <sub>` (default sub: `fs`).
--- @param argv string[]
--- @param ctx? { range?: integer, line1?: integer, line2?: integer }
--- @return nil
function M.run(argv, ctx)
  argv = argv or {}
  local sub = argv[1] or "fs"
  if not subcommands[sub] then
    notify.warn("create: unknown type '" .. sub .. "' (supported: fs)")
    return
  end

  local bufnr = vim.api.nvim_get_current_buf()
  local base_dir = vim.fn.expand("%:p:h")

  local l1, l2
  if ctx and ctx.range and ctx.range > 0 then
    -- A range means Neovim filled both bounds; the ctx types them optional
    -- because a call without `-range` carries neither.
    l1, l2 = assert(ctx.line1), assert(ctx.line2)
  else
    l1, l2 = 1, vim.api.nvim_buf_line_count(bufnr)
  end

  local lines = vim.api.nvim_buf_get_lines(bufnr, l1 - 1, l2, false)
  local all = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  subcommands[sub](lines, base_dir, l1, require("markdown.util.fence").mask(all))
end

---@param arglead string
---@return string[]
function M.complete(arglead)
  local out = {}
  for name in pairs(subcommands) do
    if vim.startswith(name, arglead) then out[#out + 1] = name end
  end
  table.sort(out)
  return out
end

return M
