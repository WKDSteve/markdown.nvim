-- TESTS/protect_h1_spec.lua -- `protect_h1`, the picker values health accepts, and the filetypes the heading and
-- fold commands work in.

return function(H)
  local eq, ok = H.eq, H.ok
  local config = require("markdown.config")
  local headings = require("markdown.core.headings")

  local function shifted(ft, line, delta)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype = ft
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { line })
    headings.shift_range(1, 1, delta)
    local out = vim.api.nvim_buf_get_lines(buf, 0, -1, false)[1]
    vim.api.nvim_buf_delete(buf, { force = true })
    return out
  end

  config.setup({ protect_h1 = true })
  eq(shifted("markdown", "# Title", -1), "# Title", "protected: an H1 does not become text")
  eq(shifted("markdown", "## Part", -1), "## Part", "protected: an H2 does not become an H1")
  eq(shifted("markdown", "Plain", 1), "## Plain", "protected: a plain line does not become an H1")
  eq(shifted("markdown", "# Title", 1), "## Title", "protected: an H1 goes deeper as before")

  config.setup({ protect_h1 = false })
  eq(shifted("markdown", "# Title", -1), "Title", "unprotected: an H1 becomes text")
  eq(shifted("markdown", "Plain", 1), "# Plain", "unprotected: a plain line becomes an H1")

  for _, ft in ipairs({ "md", "mdx", "markdown.mdx" }) do
    eq(shifted(ft, "## Part", 1), "### Part", "heading shift in " .. ft)
  end
  eq(shifted("text", "## Part", 1), "## Part", "not in another filetype")

  -- the fold commands: the outline toggle sets the fold level of the window
  local fold = require("markdown.core.fold_levels")
  for ft, level in pairs({ md = 2, mdx = 2, markdown = 2, text = 99 }) do
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype = ft
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "# A", "", "## B", "", "text" })
    vim.wo.foldlevel = 99
    fold.fold_h2_plus()
    eq(vim.wo.foldlevel, level, "outline fold in " .. ft)
    vim.api.nvim_buf_delete(buf, { force = true })
  end

  -- every picker value the types name is one health is quiet about
  local health = require("markdown.health")
  for _, picker in ipairs({ "hover_select", "select", "telescope", "fzf", "nonsense" }) do
    config.setup({ links = { picker = picker } })
    local warned = false
    local orig = vim.health
    ---@diagnostic disable-next-line: assign-type-mismatch
    vim.health = {
      start = function() end,
      ok = function() end,
      info = function() end,
      error = function() end,
      warn = function(msg) warned = warned or tostring(msg):find("links.picker", 1, true) ~= nil end,
    }
    local ran, err = pcall(health.check)
    vim.health = orig
    ok(ran, tostring(err))
    eq(warned, picker == "nonsense", "health and links.picker = " .. picker)
  end
  config.setup({})
end
