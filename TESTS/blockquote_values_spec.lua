-- TESTS/blockquote_values_spec.lua -- blockquote_hl color and style values: a wrong type or an unknown color is
-- reported and replaced by the default (`nvim_set_hl` would raise out of setup()), `text_bg = false` draws no
-- background, and every value Neovim takes as a color stays accepted.
---@diagnostic disable: missing-fields

return function(H)
  local eq = H.eq
  local config = require("markdown.config")
  local DEFAULTS = require("markdown.config.DEFAULTS")
  local bq = require("markdown.hl_options.hl_groups.blockquote")

  local function hl(name) return vim.api.nvim_get_hl(0, { name = name, link = true }) end
  local function marker() return hl("MarkdownBlockquoteMarker") end
  local function text() return hl("MarkdownBlockquoteText") end

  local function apply(opts)
    config.setup({ blockquote_hl = opts })
    bq.apply(config.get())
  end

  local failures = {}
  local function case(name, fn)
    local good, err = pcall(fn)
    if not good then failures[#failures + 1] = name .. ": " .. tostring(err) end
  end

  apply({})
  local default_marker, default_text = marker(), text()

  local function reported(key, value)
    case(("%s = %s"):format(key, vim.inspect(value)), function()
      apply({ [key] = value })
      eq(#config.issues(), 1, "is reported")
      eq(config.get().blockquote_hl[key], DEFAULTS.blockquote_hl[key], "falls back to the default")
      eq(vim.inspect(marker()), vim.inspect(default_marker), "marker highlight as by default")
      eq(vim.inspect(text()), vim.inspect(default_text), "text highlight as by default")
    end)
  end

  reported("marker_fg", true)
  reported("marker_fg", "nocolor")
  reported("text_fg", {})
  reported("text_fg", "#abc")
  reported("text_bg", 1.5)
  reported("text_bg", "dim")
  reported("marker_fg", 0x1000000)
  reported("text_fg", -5)
  reported("text_bg", 2 ^ 40)
  reported("text_bold", "yes")
  reported("text_bold", 2)
  reported("text_italic", {})
  reported("link", "no group")
  reported("link", "")
  reported("link", ("x"):rep(201))

  for _, value in ipairs({ 5, "on" }) do
    case("blockquote_hl = " .. vim.inspect(value), function()
      apply(value)
      eq(#config.issues(), 1, "is reported")
      eq(vim.inspect(marker()), vim.inspect(default_marker), "marker highlight as by default")
      eq(vim.inspect(text()), vim.inspect(default_text), "text highlight as by default")
    end)
  end

  local function accepted(name, opts, check)
    case(name, function()
      apply(opts)
      eq(table.concat(config.issues(), "; "), "", "no issue")
      check()
    end)
  end

  accepted("blockquote_hl = true", true, function()
    eq(vim.inspect(marker()), vim.inspect(default_marker), "marker highlight as by default")
    eq(vim.inspect(text()), vim.inspect(default_text), "text highlight as by default")
  end)
  accepted("1 and 0 as booleans", {
    marker_bold = 1,
    marker_italic = 0,
    text_bold = 0,
    text_italic = 1,
  }, function()
    eq(marker().bold, true, "marker_bold = 1")
    eq(marker().italic, nil, "marker_italic = 0")
    eq(text().bold, nil, "text_bold = 0")
    eq(text().italic, true, "text_italic = 1")
    eq(config.get().blockquote_hl.text_bold, false, "0 is stored as false")
  end)
  accepted("text_bg default", {}, function()
    eq(config.get().blockquote_hl.text_bg, "dimm", "dimm stays the default")
    eq(text().bg, 0x151e11, "dimmed marker_fg")
  end)
  accepted("text_bg = false", { text_bg = false }, function()
    eq(text().bg, nil, "no background")
    eq(text().fg, 0x7ee787, "the text color stays")
  end)
  accepted(
    "color names",
    { marker_fg = "Red", text_fg = "NvimDarkGreen", text_bg = "Blue" },
    function()
      eq(marker().fg, 0xff0000, "marker_fg")
      eq(text().fg, vim.api.nvim_get_color_by_name("NvimDarkGreen"), "text_fg")
      eq(text().bg, 0x0000ff, "text_bg")
    end
  )
  accepted("NONE", { marker_fg = "NONE", text_fg = "NONE", text_bg = "NONE" }, function()
    eq(marker().fg, nil, "marker_fg")
    eq(text().fg, nil, "text_fg")
    eq(text().bg, nil, "text_bg")
  end)
  accepted(
    "dimm of a color name",
    { marker_fg = "Red" },
    function() eq(text().bg, 0x330000, "20% of red") end
  )
  accepted("RGB numbers", { marker_fg = 0xff0000, text_fg = 0x00ff00 }, function()
    eq(marker().fg, 0xff0000, "marker_fg")
    eq(text().fg, 0x00ff00, "text_fg")
    eq(text().bg, 0x330000, "dimmed from a number")
  end)

  accepted("fg as a number", { marker_fg = false, fg = 0xff0000 }, function()
    eq(marker().fg, 0xff0000, "fg")
    eq(text().bg, 0x330000, "dimmed from fg")
  end)

  -- "fg"/"bg" are the colors of `Normal`: nvim_set_hl raises on them while `Normal` has none
  local normal = vim.api.nvim_get_hl(0, { name = "Normal" })
  local NAMES = { marker_fg = "fg", text_fg = "Foreground", text_bg = "bg" }
  vim.api.nvim_set_hl(0, "Normal", { fg = 0x111213, bg = 0x212223 })
  accepted("colors of Normal", NAMES, function()
    eq(marker().fg, 0x111213, "marker_fg")
    eq(text().fg, 0x111213, "text_fg")
    eq(text().bg, 0x212223, "text_bg")
  end)
  vim.api.nvim_set_hl(0, "Normal", {})
  case("Normal loses its colors after setup()", function()
    bq.apply(config.get()) -- what the ColorScheme autocmd does
    eq(marker().fg, nil, "marker_fg")
    eq(text().fg, nil, "text_fg")
    eq(text().bg, nil, "text_bg")
  end)
  accepted("colors of a Normal without colors", NAMES, function()
    eq(marker().fg, nil, "marker_fg")
    eq(text().bg, nil, "text_bg")
  end)
  vim.api.nvim_set_hl(0, "Normal", normal)

  apply({})
  eq(table.concat(failures, "\n"), "", "blockquote_hl values")
end
