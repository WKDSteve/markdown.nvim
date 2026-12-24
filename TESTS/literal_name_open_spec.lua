-- TESTS/literal_name_open_spec.lua -- a file called `$NAME.pdf` is opened, not the one the value of the variable names.
-- No program is started: `vim.system` and the starter of lib.nvim are replaced.

return function(H)
  local platform = require("markdown.util.platform")
  local root = H.tmproot("literal_name_open")
  vim.env.MDLIT_OPEN = "val"
  local real_system, real_cmd = vim.system, vim.ui._get_open_cmd
  local real_os, real_default = platform.os, package.loaded["lib.nvim.cross.open_default"]
  local got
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
  local ok, err = pcall(function()
    local uri = vim.uri_from_fname(root)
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
  end)
  vim.system, vim.ui._get_open_cmd, platform.os = real_system, real_cmd, real_os
  package.loaded["lib.nvim.cross.open_default"] = real_default
  platform._reset()
  vim.env.MDLIT_OPEN = nil
  vim.fn.delete(root, "rf")
  if not ok then error(err, 0) end
end
