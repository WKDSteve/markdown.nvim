-- Live check: the cell popup at the window edge
-- (task markdown.nvim/tabellen-kuerzung-und-zellen-popup-im-echten-fenster-pruefen, point 2).
-- Automated: in a small screen the popup for a cell at the right and bottom edge opens fully inside
-- the screen and closes on the next cursor move.
return {
  id = "table.popup-edge",
  feature = "markdown.table-truncate",
  title = "markdown.nvim: table cell popup at the window edge",
  task = "markdown.nvim/tabellen-kuerzung-und-zellen-popup-im-echten-fenster-pruefen",
  engine = "rpc",
  sizes = { { rows = 12, cols = 40 } },
  steps = {
    {
      lua = [[dofile(vim.fn.getcwd() .. "/TESTS/support/nvim011.lua")]],
      note = "Neovim 0.11 highlights Markdown with treesitter too, as 0.12 does by itself",
    },
    { lua = 'vim.opt.shortmess:append("I")' },
    {
      lua = [[local ok, cma = pcall(require, "color_my_ascii")
      if ok and cma.ensure_setup then cma.ensure_setup() end]],
      note = "color_my_ascii keeps a 30 s cleanup timer for ever: set it up",
    },
    { rebaseline = true, note = "take that timer into the settle baseline" },
    { lua = 'require("markdown.config").setup({})' },
    {
      lua = [[local lines = {}
      for i = 1, 6 do lines[#lines + 1] = "filler " .. i end
      vim.list_extend(lines, {
        "| k | value                              |",
        "| - | ---------------------------------- |",
        "| x | the full text of the last cell here |",
      })
      vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
      vim.bo.filetype = "markdown"
      vim.api.nvim_create_autocmd("CursorMoved", { once = true, callback = function() _G.moved = true end })
      vim.cmd("normal! G$2h") -- inside the last cell (the closing pipe belongs to no cell)]],
      note = "a table whose last cell sits at the right and bottom edge",
    },
    {
      wait = [[_G.moved == true]],
      note = "that move is reported: a CursorMoved still to come would close the popup",
    },
    {
      lua = 'require("markdown.core.table_popup").show(0, { force = true })',
      note = "open the popup",
    },
    {
      wait = [[(function()
        for _, w in ipairs(vim.api.nvim_list_wins()) do
          if vim.api.nvim_win_get_config(w).relative ~= "" then return true end
        end
        return false
      end)()]],
      note = "a popup is open",
    },
    {
      expect = [[(function()
        for _, w in ipairs(vim.api.nvim_list_wins()) do
          local cfg = vim.api.nvim_win_get_config(w)
          if cfg.relative ~= "" then
            -- the size without the border: add it; the command line is not part of the editor area
            local b = (cfg.border ~= nil and cfg.border ~= "none" and #cfg.border > 0) and 2 or 0
            local pos = vim.api.nvim_win_get_position(w)
            local h = vim.api.nvim_win_get_height(w) + b
            local wd = vim.api.nvim_win_get_width(w) + b
            if pos[1] < 0 or pos[2] < 0 or pos[1] + h > vim.o.lines - vim.o.cmdheight or pos[2] + wd > vim.o.columns then
              return false
            end
          end
        end
        return true
      end)()]],
      note = "every float lies fully inside the screen",
    },
    { settle = 2000 },
    { screen = "edge" },
    { keys = "h", note = "the next cursor move" },
    {
      wait = [[#vim.tbl_filter(function(w) return vim.api.nvim_win_get_config(w).relative ~= "" end, vim.api.nvim_list_wins()) == 0]],
      note = "the popup is closed",
    },
  },
  judge = {
    "The popup at the edge is readable and not cut off",
  },
}
