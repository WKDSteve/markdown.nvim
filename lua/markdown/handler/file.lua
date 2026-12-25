---@module 'markdown.handler.file'
--- Opens a local file target, resolved relative to the buffer.
local notify = require("markdown.util.notify").create("[markdown.handler.file]")
local platform = require("markdown.util.platform")

local M = {}

M.config = {
  resolve_relative_to_buffer = true,
  notify_on_error = true,
  html_scan_radius = 12,
}

local api = vim.api
-- DEP-01: matches the fallback pattern every other module in this repo
-- already uses, rather than the bare vim.loop this one had.
local uv = vim.uv or vim.loop

local function trim(s) return s:match("^%s*(.-)%s*$") or "" end

local function find_href_or_imgsrc_in_buffer_near_cursor(bufnr, curline, radius)
  radius = radius or M.config.html_scan_radius
  if not bufnr or not curline then return nil end

  local start_line = math.max(1, curline - radius)
  local end_line = curline + radius
  local ok, lines = pcall(api.nvim_buf_get_lines, bufnr, start_line - 1, end_line, false)
  if not ok or not lines then return nil end

  for _, l in ipairs(lines) do
    local href = l:match('<a[^>]-href%s*=%s*"(.-)"') or l:match("<a[^>]-href%s*=%s*'(.-)'")
    if href and href ~= "" then return trim(href) end
    local img = l:match('<img[^>]-src%s*=%s*"(.-)"') or l:match("<img[^>]-src%s*=%s*'(.-)'")
    if img and img ~= "" then return trim(img) end
  end

  local joined = table.concat(lines, "\n")
  local href = joined:match('<a.-href%s*=%s*"(.-)"') or joined:match("<a.-href%s*=%s*'(.-)'")
  if href and href ~= "" then return trim(href) end

  local img = joined:match('<img.-src%s*=%s*"(.-)"') or joined:match("<img.-src%s*=%s*'(.-)'")
  if img and img ~= "" then return trim(img) end

  local source_src = joined:match('<source.-src%s*=%s*"(.-)"')
    or joined:match("<source.-src%s*=%s*'(.-)'")
  if source_src and source_src ~= "" then return trim(source_src) end

  return nil
end

local function extract_file_target_from_line(line)
  if not line or line == "" then return nil end

  local target = line:match("%[.-%]%((.-)%)")
  if target and target ~= "" then
    target = trim(target)
    if target and target:match("^<.+>$") then target = target:sub(2, -2) end
    return target
  end

  local href = line:match('<a[^>]-href%s*=%s*"(.-)"') or line:match("<a[^>]-href%s*=%s*'(.-)'")
  if href and href ~= "" then return trim(href) end

  local img_src = line:match('<img[^>]-src%s*=%s*"(.-)"') or line:match("<img[^>]-src%s*=%s*'(.-)'")
  if img_src and img_src ~= "" then return trim(img_src) end

  local ok, bufnr = pcall(api.nvim_get_current_buf)
  if not ok or not bufnr then return nil end

  local ok2, cursor = pcall(api.nvim_win_get_cursor, 0)
  local curline = (ok2 and cursor and cursor[1]) or 1

  local found = find_href_or_imgsrc_in_buffer_near_cursor(bufnr, curline, M.config.html_scan_radius)
  if found and found ~= "" then return found end

  return nil
end

local function is_url(target) return target and target:match("^https?://") ~= nil end

local path = require("markdown.util.path")
local share = require("markdown.util.share")

---@param target string|nil
---@param yes? string  What the user agreed to (`markdown.util.share`).
---@return string|nil
local function resolve_target_to_path(target, yes)
  if not target then return nil end
  if is_url(target) then return target end
  return path.resolve(target, yes)
end

---@param p string
---@param yes? string
---@return boolean|nil ok  nil while the user is asked whether the program may start
local function open_with_system_viewer(p, yes)
  return share.ask(p, yes, function(agreed)
    return require("markdown.util.ask_program").before(p, function()
      local ok, err = platform.open(p)
      if not ok and M.config.notify_on_error then
        notify.error("Failed to open: " .. tostring(err or p))
      end
      return ok
    end, agreed)
  end)
end

--- Open an already-resolved path with the system application.
---@param p string
---@param yes? string  What the user agreed to when asked about another computer (`markdown.util.share`).
---@return boolean ok
function M.system_open(p, yes) return open_with_system_viewer(p, yes) ~= false end

--- Open a resolved `.pdf` path. If pdfport.nvim is installed, ask whether to
--- open with the system application or render it into a new buffer via
--- pdfport's own backend fallback chain; otherwise open with the system
--- application directly (no prompt, since there is no in-nvim alternative).
---@param p string
---@param yes? string
---@param here? Mkdn.Asked  The window for pdfport's buffer; default: the current one, now
---@return boolean ok
function M.open_pdf(p, yes, here)
  local asked = require("markdown.util.asked")
  here = here or asked.here()
  if share.foreign(p, nil, yes) then
    return share.ask(p, yes, function(agreed) return M.open_pdf(p, agreed, here) end) ~= false
  end
  local ok_pdfport = pcall(require, "pdfport")
  if not ok_pdfport then return M.system_open(p, yes) end

  require("markdown.util.picker").select(
    { "System app", "pdfport (new buffer)" },
    { prompt = "Open PDF with:" },
    function(choice)
      if choice == "pdfport (new buffer)" then
        if not asked.still(here, p) then return end
        -- pdfport may take a while and then uses the current window: the focus goes along
        vim.api.nvim_set_current_win(here.win)
        require("pdfport").open({ path = p, mode = "buffer" })
      else
        open_with_system_viewer(p, yes)
      end
    end
  )
  return true
end

function M.is_file_line(line)
  local target = extract_file_target_from_line(line)
  if not target then return false end
  return not is_url(target)
end

function M.extract(line) return extract_file_target_from_line(line) end

function M.resolve(target) return resolve_target_to_path(target) end

local open_target

---@param line? string
---@return boolean ok
function M.open(line)
  line = line or api.nvim_get_current_line()
  local target = extract_file_target_from_line(line)
  if not target then
    if M.config.notify_on_error then notify.info("No link/file found under cursor") end
    return false
  end
  return open_target(target)
end

---@param target string
---@param yes? string
---@return boolean ok
function open_target(target, yes)
  local ask_program = require("markdown.util.ask_program")
  if ask_program.is_address(target) then
    return ask_program.to_path(target, open_target) ~= false
  end

  local resolved = resolve_target_to_path(target, yes)
  if not resolved or resolved == "" then
    if M.config.notify_on_error then
      notify.error("Could not resolve path: " .. tostring(target))
    end
    return false
  end

  if is_url(resolved) then return open_with_system_viewer(resolved) end

  if share.foreign(resolved, nil, yes) then
    return share.ask(resolved, yes, function(agreed) return open_target(target, agreed) end)
      ~= false
  end

  local stat = uv.fs_stat(resolved)
  if not stat then
    if M.config.notify_on_error then notify.warn("File does not exist: " .. resolved) end
    return false
  end

  local ok = open_with_system_viewer(resolved, yes)
  if ok == nil then return true end
  if ok then
    if M.config.notify_on_error then notify.info("Opening -> " .. resolved) end
  else
    if M.config.notify_on_error then notify.error("Failed to open -> " .. resolved) end
  end
  return ok
end

return M
