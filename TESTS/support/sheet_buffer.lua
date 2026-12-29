-- What a sheet that types into Markdown buffers starts with: options without prompts, a clipboard that is a table and
-- never the machine's, a folder of its own as the working directory, the real setup, and a few readers.
--   dofile(vim.fn.getcwd() .. "/TESTS/support/sheet_buffer.lua")
vim.opt.shortmess:append("I")
vim.o.swapfile, vim.o.hidden, vim.o.cmdheight = false, true, 4
vim.g.mapleader, vim.g.maplocalleader = " ", ","

_G.clip = {}
local function put(lines) _G.clip = lines end
local function get() return { _G.clip, "v" } end
vim.g.clipboard = {
  name = "sheet",
  copy = { ["+"] = put, ["*"] = put },
  paste = { ["+"] = get, ["*"] = get },
}

_G.notes = {}
vim.notify = function(text) _G.notes[#_G.notes + 1] = tostring(text) end
---Whether a message with `part` in it was shown.
_G.said = function(part) return table.concat(_G.notes, "\n"):find(part, 1, true) ~= nil end

local tmp = vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h"))
_G.dir = vim.fs.normalize(tmp) .. "/sheet"
vim.fn.mkdir(_G.dir, "p")
vim.cmd.cd(vim.fn.fnameescape(_G.dir))
require("markdown").setup(_G.sheet_opts or {})

---Write `lines` to `name` below the folder and open it.
_G.doc = function(name, lines)
  vim.fn.writefile(lines, _G.dir .. "/" .. name)
  vim.cmd.edit(name)
end
---Whether the buffer holds exactly these lines.
_G.is = function(want) return vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), want) end
---The line of the cursor.
_G.row = function() return vim.api.nvim_win_get_cursor(0)[1] end
---The lines of a file of the folder, nil without it.
_G.file = function(name)
  local ok, lines = pcall(vim.fn.readfile, _G.dir .. "/" .. name)
  return ok and lines or nil
end
