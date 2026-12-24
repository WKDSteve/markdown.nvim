-- TESTS/sheets/fixtures/windows_stand_in_argv.lua -- for a sheet with `fakes`, on Windows and WSL.
--
-- testing.nvim sends a start to a stand-in when the program is named by its bare name or as `<name>.exe`. A full path
-- (`%SystemRoot%\System32\rundll32.exe`, as lib.nvim's open_default starts it) means the real program to it. So this
-- wraps `vim.system`, `vim.fn.jobstart` and `vim.uv.spawn`: for the programs the sheet names, the folder and `.exe` are
-- cut off before the stand-in is looked up. One of them without a stand-in in the sheet's `fakes` is an error, never a
-- start of the real program.
--
-- A sheet loads it with `load(text, "=<name>")`, never `dofile`: a chunk without a file name is runtime to
-- `testing perf`'s trace, so the plugin's own line stays the caller of the start (a `dofile` from `TESTS/` would make
-- every start the sheet's).
local programs = ...

---@param program string
---@return string
local function bare(program) return (program:match("[^/\\]*$"):lower():gsub("%.exe$", "")) end

local wanted = {}
for _, name in ipairs(programs) do
  wanted[bare(name)] = true
end

local dir = vim.fs.normalize(assert(vim.env.TESTING_FAKES, "the sheet has no fakes"))
local stand_ins = vim.json.decode(table.concat(vim.fn.readfile(dir .. "/specs.json"), "\n"))

---The name of the stand-in for `program`, or `program` itself when the sheet does not name it.
---@param program any
---@return any
local function redirect(program)
  if type(program) ~= "string" or vim.fs.dirname(vim.fs.normalize(program)) == dir then
    return program
  end
  local name = bare(program)
  if not wanted[name] then return program end
  for _, stand_in in ipairs({ name, name .. ".exe" }) do
    if stand_ins[stand_in] then return stand_in end
  end
  error("not started, the sheet has no stand-in for it: " .. program, 0)
end

---@param cmd any
---@return any
local function argv(cmd)
  if type(cmd) ~= "table" then return cmd end
  local copy = vim.list_slice(cmd)
  copy[1] = redirect(cmd[1])
  return copy
end

local system = vim.system
vim.system = function(cmd, ...) return system(argv(cmd), ...) end

local jobstart = vim.fn.jobstart
vim.fn.jobstart = function(cmd, ...) return jobstart(argv(cmd), ...) end

local uv = vim.uv or vim.loop
local spawn = uv.spawn
uv.spawn = function(program, ...) return spawn(redirect(program), ...) end
