-- TESTS/config_known_keys_spec.lua -- every option the code reads is accepted by setup(): an accepted key that is
-- missing from the allow-list (config NESTED_OPTS) is warned about and dropped, so it can never take effect.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  local config = require("markdown.config")
  local DEFAULTS = require("markdown.config.DEFAULTS")

  local function setup(opts)
    config.setup(opts)
    eq(table.concat(config.issues(), "; "), "", "setup() warns about a known key")
    return config.get()
  end

  -- every nested DEFAULTS key, all at once. The open tables (user-chosen keys, not validated by name) get an entry
  -- of the user's own too, which must pass and survive.
  local all = vim.deepcopy(DEFAULTS)
  all.keymaps["some.binding"] = false
  all.table.wrap_profiles.mine = { max = 30, anything = true }
  all.render.code.icon_map.lua = "L"
  all.hover.some_future_key = true -- handed to hover.nvim as it is
  local cfg = setup(all)
  eq(cfg.keymaps["some.binding"], false, "keymaps: binding ids are open")
  eq(cfg.table.wrap_profiles.mine.max, 30, "wrap_profiles: profile names are open")
  eq(cfg.render.code.icon_map.lua, "L", "icon_map: languages are open")
  eq(cfg.hover.some_future_key, true, "hover: passed through")

  -- keys the code reads that DEFAULTS does not name
  local max =
    setup({ table = { wrap = { max = 40 } }, render = { inline = { math_blocks = false } } })
  eq(max.render.inline.math_blocks, false, "render.inline.math_blocks")

  local ns = vim.api.nvim_create_namespace("markdown_render")
  local render = require("markdown.core.render")
  local function ordered_marks(opts)
    setup(opts)
    local buf = H.scratch("markdown")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "1. item", "text" })
    vim.api.nvim_win_set_cursor(0, { 2, 0 }) -- the cursor row shows its raw text
    render.enable(buf)
    render.refresh(buf)
    local n = 0
    for _, m in ipairs(vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
      if m[4].hl_group == "MarkdownRenderOrdered" then n = n + 1 end
    end
    render.disable(buf)
    vim.api.nvim_buf_delete(buf, { force = true })
    return n
  end
  eq(ordered_marks({}), 1, "render.ordered: on by default")
  eq(
    ordered_marks({ render = { ordered = { enabled = false } } }),
    0,
    "render.ordered.enabled = false"
  )

  local bq = require("markdown.hl_options.hl_groups.blockquote")
  local function hl(name) return vim.api.nvim_get_hl(0, { name = name, link = true }) end
  bq.apply(setup({
    blockquote_hl = {
      marker_fg = false,
      fg = "#123456",
      marker_bold = true,
      marker_italic = true,
    },
  }))
  local marker = hl("MarkdownBlockquoteMarker")
  eq(marker.fg, 0x123456, "blockquote_hl.fg")
  eq(marker.bold, true, "blockquote_hl.marker_bold")
  eq(marker.italic, true, "blockquote_hl.marker_italic")
  bq.apply(setup({ blockquote_hl = { link = "Comment" } }))
  eq(hl("MarkdownBlockquoteMarker").link, "Comment", "blockquote_hl.link (marker)")
  eq(hl("MarkdownBlockquoteText").link, "Comment", "blockquote_hl.link (text)")
  -- a wrong type or an unknown color is reported and dropped: `nvim_set_hl` would raise out of setup()
  for key, wrong in pairs({ link = true, fg = 0x123456, marker_bold = "yes", marker_italic = {} }) do
    config.setup({ blockquote_hl = { marker_fg = false, [key] = wrong } })
    eq(#config.issues(), 1, "blockquote_hl." .. key .. ": wrong type is reported")
    eq(config.get().blockquote_hl[key], nil, "blockquote_hl." .. key .. ": and dropped")
    bq.apply(config.get())
  end
  config.setup({ blockquote_hl = { marker_fg = false, fg = "nocolor" } })
  eq(#config.issues(), 1, "blockquote_hl.fg: an unknown color name is reported")
  bq.apply(config.get())
  bq.apply(setup({ blockquote_hl = { marker_fg = false, fg = "Red", link = false } }))
  eq(
    hl("MarkdownBlockquoteMarker").fg,
    0xff0000,
    "blockquote_hl.fg: a color name; link = false is unset"
  )
  bq.apply(setup({}))

  local fix = setup({ fenced_fix = { enable_ts = false, enable_legacy = false } }).fenced_fix
  eq(fix.enable_ts, false, "fenced_fix.enable_ts")
  eq(fix.enable_legacy, false, "fenced_fix.enable_legacy")

  -- a key nothing reads is still warned about and dropped
  config.setup({ render = { ordered = { colour = "red" } } })
  eq(#config.issues(), 1, "unknown key below render.ordered is reported")
  eq(config.get().render.ordered.colour, nil, "and dropped")
  ok(config.get().render.ordered.enabled, "the default stays")

  config.setup({})
end
