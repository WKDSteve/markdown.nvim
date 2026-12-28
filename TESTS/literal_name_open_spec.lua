-- TESTS/literal_name_open_spec.lua -- a file called `$NAME.pdf` is opened, not the one the value of the variable names.
-- No program is started: `vim.system` and the starter of lib.nvim are replaced.

return function(H)
  local platform = require("markdown.util.platform")
  local root = H.tmproot("literal_name_open")
  vim.env.MDLIT_OPEN = "val"
  local real_system, real_cmd = vim.system, vim.ui._get_open_cmd
  local real_os, real_default = platform.os, package.loaded["lib.nvim.cross.open_default"]
  local got
  -- Neovim 0.13 has `vim.uri` and reports a call of `vim.uri_from_fname` as deprecated.
  -- It loads the module on the first access, so `rawget` would miss it.
  local real_from_fname, real_uri = vim.uri_from_fname, vim.uri
  local old_calls = 0
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.system = function(argv)
    got = argv[#argv]
    return {}
  end
  vim.ui._get_open_cmd = function() return { "opener" } end
  platform.os = function() return "unix" end
  package.loaded["lib.nvim.cross.open_default"] = function(target)
    got = require("lib.nvim.cross.fs.expand_path")(target)
    return true
  end
  local uri = require("lib.nvim.uri").from_fname(root)
  vim.uri = real_uri or { from_fname = real_from_fname }
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.uri_from_fname = function(...)
    old_calls = old_calls + 1
    return real_from_fname(...)
  end
  local ok, err = pcall(function()
    for i, name in ipairs({ "vim.ui.open", "lib.nvim" }) do
      platform._reset()
      for _ = 1, i do
        platform.open(root .. "/$MDLIT_OPEN ü.pdf")
      end
      H.eq(got, uri .. "/%24MDLIT_OPEN%20%c3%bc.pdf", name .. ": the literal name")
      platform._reset()
      for _ = 1, i do
        platform.open(root .. "/plain.pdf")
      end
      H.eq(got, root .. "/plain.pdf", name .. ": other paths as before")
      platform._reset()
      for _ = 1, i do
        platform.open("https://x.example/$MDLIT_OPEN")
      end
      H.ok(not got:find("%24", 1, true), name .. ": an URL is not touched")
    end
    H.eq(old_calls, 0, "the deprecated function is not called")
  end)
  vim.system, vim.ui._get_open_cmd, platform.os = real_system, real_cmd, real_os
  package.loaded["lib.nvim.cross.open_default"] = real_default
  vim.uri, vim.uri_from_fname = real_uri, real_from_fname
  platform._reset()
  vim.env.MDLIT_OPEN = nil
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
