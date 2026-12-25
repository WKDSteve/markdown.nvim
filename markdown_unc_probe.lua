-- markdown_unc_probe.lua -- what markdown.nvim makes of link and image targets when the document lies on a share.
--
--   nvim -n -i NONE --headless -u NONE -l markdown_unc_probe.lua <markdown.nvim> <lib.nvim> [<hover.nvim>] [--answer=yes]
--
-- There is no user interface here, so markdown.nvim asks nobody before it goes to another computer, and opens nothing
-- there. `--answer=yes` plays an interface and answers that question with yes: the column "question" names the computer
-- it was asked with, and QUESTION(...) stands among the lookups at its place in the order.
--
-- Nothing is looked up, neither on a disk nor in the network: every function that would is replaced BEFORE a module of
-- the plugins is loaded, writes down what it was asked, and answers from the table of cases. The only files read are the
-- Lua modules below the given folders (by `require`): keep those on a local drive.
--
-- The answers: exactly one file exists per case, the one a person means by the target. A path counts as that file when
-- it is the same but for upper/lower case and the direction of the slashes; `/nas/share/x` is NOT `//nas/share/x`.

local out = function(s) io.stdout:write(s, "\n") end
local roots, answer_yes, unknown = {}, false, false
for _, a in ipairs(arg) do
  if a == "--answer=yes" then
    answer_yes = true
  elseif a:match("^%-%-") then
    unknown = true
  else
    roots[#roots + 1] = a
  end
end
local md, lib, hover = roots[1], roots[2], roots[3]
if not md or not lib or unknown then
  out("usage: nvim -n -i NONE --headless -u NONE -l markdown_unc_probe.lua <markdown.nvim> <lib.nvim> [<hover.nvim>] [--answer=yes]")
  os.exit(2)
end

-- state of the running case ---------------------------------------------------------------------------------------------
local case = { asked = {}, exists = nil, dir = "C:/none", cwd = "C:/none" }
local function note(what, path) case.asked[#case.asked + 1] = ("%s(%s)"):format(what, tostring(path)) end
local function same(a, b)
  local function key(p) return (tostring(p):gsub("\\", "/"):lower()) end
  return key(a) == key(b)
end
local function there(p) return case.exists ~= nil and same(p, case.exists) end

-- the replacements ------------------------------------------------------------------------------------------------------
local uv = vim.uv or vim.loop
local STAT = { type = "file", size = 1, ino = 1, dev = 1, mode = 33188, mtime = { sec = 0, nsec = 0 } }
local uv_names = {}
for name, f in pairs(uv) do
  if type(f) == "function" and (name:match("^fs_") or name == "spawn" or name:match("^new_fs_") or name:match("^getaddrinfo") or name == "tcp_connect") then
    uv_names[#uv_names + 1] = name
  end
end
for _, name in ipairs(uv_names) do
  uv[name] = function(p, ...)
    note(name, p)
    local answer
    if name == "fs_stat" or name == "fs_lstat" then
      answer = there(p) and vim.deepcopy(STAT) or nil
    elseif name == "fs_realpath" then
      answer = there(p) and p or nil
    elseif name == "fs_access" then
      answer = there(p)
    end
    for i = 1, select("#", ...) do
      local cb = select(i, ...)
      if type(cb) == "function" then
        cb(answer == nil and "ENOENT" or nil, answer)
        return
      end
    end
    if answer == nil then return nil, "ENOENT: replaced by the probe", "ENOENT" end
    return answer
  end
end
uv.cwd = function() return case.cwd end

local real_fn = vim.fn
local fn_used = {}
local stubs = {}
for name, answer in pairs({
  filereadable = function(p) return there(p) and 1 or 0 end,
  filewritable = function(p) return there(p) and 1 or 0 end,
  isdirectory = function() return 0 end,
  readfile = function() return {} end,
  readblob = function() return "" end,
  writefile = function() return -1 end,
  readdir = function() return {} end,
  mkdir = function() return 0 end,
  delete = function() return -1 end,
  rename = function() return -1 end,
  glob = function() return "" end,
  globpath = function() return "" end,
  finddir = function() return "" end,
  findfile = function() return "" end,
  getftype = function(p) return there(p) and "file" or "" end,
  getfsize = function(p) return there(p) and 1 or -1 end,
  getftime = function(p) return there(p) and 1 or -1 end,
  getfperm = function() return "" end,
  resolve = function(p) return p end,
  executable = function() return 0 end,
  exepath = function() return "" end,
  system = function() return "" end,
  systemlist = function() return {} end,
  jobstart = function() return -1 end,
  bufadd = function() return 0 end,
  bufload = function() return 0 end,
}) do
  stubs[name] = function(p, ...)
    note("vim.fn." .. name, type(p) == "table" and table.concat(p, " ") or p)
    return answer(p, ...)
  end
end
stubs.getcwd = function() return case.cwd end
-- ":p" asks the system on Windows (GetFullPathName, and a stat for the trailing slash of a folder): done on the text here
stubs.fnamemodify = function(p, mods)
  local rest = mods
  if mods:find(":p", 1, true) then
    note("vim.fn.fnamemodify " .. mods, p)
    if not (p:match("^[/\\]") or p:match("^%a:[/\\]")) then p = case.cwd .. "/" .. p end
    rest = mods:gsub(":p", "", 1)
  end
  if rest:find(":[~.8S]") then
    note("vim.fn.fnamemodify " .. rest .. " (left out)", p)
    return p
  end
  for m in rest:gmatch(":(%a)") do
    if m == "h" then
      p = p:match("^(.*)[/\\][^/\\]*$") or "."
    elseif m == "t" then
      p = p:match("([^/\\]*)$")
    elseif m == "e" then
      p = p:match("[^/\\]%.([^./\\]*)$") or ""
    elseif m == "r" then
      p = p:gsub("([^/\\])%.[^./\\]*$", "%1")
    end
  end
  return p
end
-- the folder of the document: a buffer with that name would make Neovim look the path up
stubs.expand = function(p)
  if p == "%:p:h" then return case.dir end
  note("vim.fn.expand (left out)", p)
  return p
end
vim.fn = setmetatable({}, {
  __index = function(_, name)
    fn_used[name] = true
    return stubs[name] or real_fn[name]
  end,
})
for name, f in pairs(stubs) do
  real_fn[name] = f -- for a module of the runtime that holds the table itself
end

io.open = function(p) note("io.open", p); return nil, "replaced by the probe" end
io.lines = function(p) note("io.lines", p); return function() end end
io.popen = function(p) note("io.popen", p); return nil, "replaced by the probe" end
os.execute = function(p) note("os.execute", p); return 1 end
vim.system = function(argv)
  note("vim.system", table.concat(argv, " "))
  return { wait = function() return { code = 1, stdout = "", stderr = "" } end }
end
vim.ui.open = function(p) note("vim.ui.open", p); return nil, "replaced by the probe" end

-- the plugins -----------------------------------------------------------------------------------------------------------
for _, root in ipairs({ md, lib, hover }) do
  root = root:gsub("\\", "/"):gsub("/$", "")
  package.path = root .. "/lua/?.lua;" .. root .. "/lua/?/init.lua;" .. package.path
end
local silent = function() end
-- the question before another computer is looked at: the names it was asked with, and whether nobody could be asked
local questions, nobody = {}, false
package.loaded["markdown.util.notify"] = {
  create = function()
    return {
      info = silent,
      warn = function(text) nobody = nobody or tostring(text):find("nobody can be asked", 1, true) ~= nil end,
      error = silent,
      debug = silent,
    }
  end,
}
if answer_yes then
  vim.api.nvim_list_uis = function() return { {} } end
  package.loaded["lib.nvim.ui.dialog"] = {
    yesno = function(question, _, cb)
      local name = question:match("computer: ([^\n]*)") or question:gsub("\n", " ")
      questions[#questions + 1] = name
      note("QUESTION", name)
      cb(true)
    end,
  }
end
-- the question before a program starts, and the opener behind it: written down as the end of the road
local opened
package.loaded["markdown.util.ask_program"] = {
  before = function(p)
    opened = p
    return true
  end,
}
local path = require("markdown.util.path")
local file, image = require("markdown.handler.file"), require("markdown.handler.image")
image.config.preview = "system"
local classify = hover and require("hover.classify") or nil
if hover then require("hover.formats") end
-- in use at all? without lib.nvim the plugin has a copy of its own
local with_lib = package.loaded["lib.nvim.cross.fs.separators.collapse_dots"] ~= nil
local load_asked = case.asked

-- the cases -------------------------------------------------------------------------------------------------------------
---What a person means by `target` in a document in `dir`: `..` never leaves the drive or the share.
local function meant(dir, target)
  local p = target:gsub("\\", "/")
  if not (p:match("^/") or p:match("^%a:/")) then p = dir:gsub("\\", "/") .. "/" .. p end
  local root, rest = p:match("^(//[^/]+/[^/]+)(.*)$")
  if not root then root, rest = p:match("^(%a:)(.*)$") end
  if not root then root, rest = "", p end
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

vim.env.PROBE_SUB = "sub"
vim.env.PROBE_NAS = "//andere/share"
local docs = {
  "C:/proj/docs",
  "//nas/share/proj/docs",
  [[\\nas\share\proj\docs]],
  "//wsl.localhost/Distro/proj/docs",
}
local targets = {
  { "relative", "x.png" },
  { "relative, folder", "./img/x.png" },
  { "with ..", "../x.png" },
  { "with .. above the project", "../../../../x.png" },
  { "absolute on the drive", "C:/anderswo/x.png" },
  { "other share", "//andere/share/x.png" },
  { "other share, backslashes", [[\\andere\share\x.png]] },
  { "file://", "file://andere/share/x.png", means = "//andere/share/x.png" },
  { "variable, relative", "$PROBE_SUB/x.png", means = "sub/x.png" },
  { "variable is a share", "$PROBE_NAS/x.png", means = "//andere/share/x.png" },
  { "share with a variable", "//andere/share/$PROBE_SUB/x.png", means = "//andere/share/sub/x.png" },
  { "share, the name is literal", "//andere/share/$PROBE_SUB/x.png" },
}

local v, u = vim.version(), uv.os_uname()
out(("Neovim %d.%d.%d%s | %s %s | has win32 = %d | shellslash = %s | separator %s | lib.nvim in use: %s"):format(
  v.major, v.minor, v.patch, v.prerelease and " (prerelease)" or "", u.sysname, u.release, real_fn.has("win32"),
  tostring(real_fn.exists("+shellslash") == 1 and vim.o.shellslash), package.config:sub(1, 1), tostring(with_lib)
))
out("the question about another computer: " .. (answer_yes and "answered with yes" or "no user interface, nobody is asked"))
out("lookups while the modules were loaded: " .. (#load_asked == 0 and "none" or table.concat(load_asked, "; ")))

local wrong = {}
---@param title string
---@param run fun(target: string, dir: string): string, string, string?
local function table_of(title, run)
  out("\n## " .. title .. "\n")
  out("| document in | target | | path made | meant | found | question | lookups |")
  out("|---|---|---|---|---|---|---|---|")
  local n = 0
  for _, dir in ipairs(docs) do
    for _, t in ipairs(targets) do
      -- the project folder is the working directory, spelled as the document
      case = { asked = {}, dir = dir, cwd = (dir:gsub("[/\\]docs$", "")) }
      case.exists = meant(dir, t.means or t[2])
      local ok, made, found, question = pcall(run, t[2], dir)
      if not ok then made, found = "ERROR " .. tostring(made), "no" end
      if found ~= "yes" then n = n + 1 end
      out(("| %s | %s | %s | %s | %s | %s | %s | %s |"):format(
        dir, t[2], t[1], tostring(made), case.exists, found == "yes" and "yes" or "**" .. found .. "**",
        ok and question or "none",
        #case.asked == 0 and "none" or table.concat(case.asked, "<br>")
      ))
    end
  end
  wrong[#wrong + 1] = ("%s: %d of %d not found"):format(title, n, #docs * #targets)
end

table_of("handler/file.lua and handler/image.lua (util/path.lua), up to the opener", function(target)
  local function question()
    local text = #questions > 0 and table.concat(questions, ", ") or nobody and "nobody to ask" or "none"
    questions, nobody = {}, false
    return text
  end
  question()
  opened = nil
  file.open("[x](" .. target .. ")")
  local by_file, asked, question_file = opened, case.asked, question()
  opened, case.asked = nil, {}
  image.open("![x](" .. target .. ")")
  local by_image, asked_image, question_image = opened, case.asked, question()
  case.asked = {}
  local made, made_image = file.resolve(target), image.resolve(target)
  case.asked = asked
  -- after a yes the target is resolved again, and may be another path then
  if question_file ~= "none" then made = by_file or made end
  if question_image ~= "none" then made_image = by_image or made_image end
  if question_file ~= question_image then question_file = ("file: %s, image: %s"):format(question_file, question_image) end
  if made ~= made_image or by_file ~= by_image or not vim.deep_equal(asked, asked_image) then
    made = ("file: %s, image: %s"):format(tostring(made), tostring(made_image))
    for _, a in ipairs(asked_image) do asked[#asked + 1] = "image: " .. a end
  end
  return made, by_file ~= nil and by_image ~= nil and "yes" or "no", question_file
end)

table_of("candidate_bases, through resolve_traced (references, renames)", function(target, dir)
  local made, base = path.resolve_traced(target, dir)
  return ("%s (base: %s)"):format(tostring(made), tostring(base)), there(made) and "yes" or "no"
end)

if classify then
  table_of("hover/init.lua (hover.nvim's own classify; it leaves shares named in a document alone on purpose)", function(target, dir)
    local got = classify.classify(target, dir .. "/index.md")
    return ("%s [%s%s]"):format(tostring(got.path or got.url), got.type, got.refused and ", refused" or ""),
      got.refused and "refused" or got.path and there(got.path) and "yes" or "no"
  end)
else
  out("\nhover/init.lua:215 asks hover.nvim's classify, not util/path.lua: give a checkout as third argument to see it.")
end

out("")
for _, line in ipairs(wrong) do out(line) end
local other = {}
for name in pairs(fn_used) do
  if not stubs[name] then other[#other + 1] = name end
end
table.sort(other)
out("vim.fn functions that ran as they are: " .. (#other == 0 and "none" or table.concat(other, ", ")))
