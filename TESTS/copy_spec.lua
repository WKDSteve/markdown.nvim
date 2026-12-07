-- Test code: when something here comes back nil, this file must crash and name it.
---@diagnostic disable: need-check-nil
-- TESTS/copy_spec.lua -- `:Markdown copy html` (markdown.commands.copy).
--
-- The clipboard writer of lib.nvim is replaced by a stub that records what it is handed and answers at once; the
-- conversion (`lib.lua.markdown_html`) is the real one. No clipboard is touched.

return function(H)
  local eq, ok = H.eq, H.ok

  local CLIP = "lib.nvim.cross.copy_html_to_clipboard"
  local MD = "lib.lua.markdown_html"

  local calls, infos, warnings = {}, {}, {}
  local answer = { true, nil }
  local saved_clip = package.loaded[CLIP]
  package.loaded[CLIP] = function(html, text, on_done)
    calls[#calls + 1] = { html = html, text = text }
    on_done(answer[1], answer[2])
  end
  package.loaded["markdown.util.notify"] = {
    create = function()
      return {
        info = function(msg) infos[#infos + 1] = msg end,
        warn = function(msg) warnings[#warnings + 1] = msg end,
        error = function() end,
        debug = function() end,
      }
    end,
  }
  package.loaded["markdown.commands.copy"] = nil
  local copy = require("markdown.commands.copy")

  local function reset()
    calls, infos, warnings = {}, {}, {}
    answer = { true, nil }
  end

  local function buffer(lines)
    H.scratch("markdown")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  end

  -- the whole buffer ----------------------------------------------------------
  reset()
  buffer({ "See [the docs](https://example.com).", "", "- one", "- two" })
  copy.run({ "html" })
  eq(#calls, 1, "buffer: one copy")
  eq(
    calls[1].html,
    '<p>See <a href="https://example.com">the docs</a>.</p>\n<ul><li>one</li><li>two</li></ul>',
    "buffer: the HTML of lib.lua.markdown_html"
  )
  eq(
    calls[1].text,
    "See [the docs](https://example.com).\n\n- one\n- two",
    "buffer: the Markdown as the plain text"
  )
  ok(
    infos[1] and infos[1]:find("4 line(s) copied as rich text", 1, true),
    "buffer: says what it copied"
  )

  -- no format: html -----------------------------------------------------------
  reset()
  copy.run({})
  eq(#calls, 1, "default: html without a format")

  -- a range -------------------------------------------------------------------
  reset()
  copy.run({ "html" }, { range = 2, line1 = 3, line2 = 4 })
  eq(calls[1].text, "- one\n- two", "range: only its lines")
  eq(calls[1].html, "<ul><li>one</li><li>two</li></ul>", "range: their HTML")

  -- empty lines ---------------------------------------------------------------
  reset()
  buffer({ "", "  " })
  copy.run({ "html" })
  eq(#calls, 0, "empty: nothing copied")
  ok(warnings[1] and warnings[1]:find("nothing to copy", 1, true), "empty: and says so")

  -- unknown format ------------------------------------------------------------
  reset()
  buffer({ "x" })
  copy.run({ "rtf" })
  eq(#calls, 0, "unknown format: nothing copied")
  ok(warnings[1] and warnings[1]:find("unknown format 'rtf'", 1, true), "unknown format: named")

  -- the writer fails ----------------------------------------------------------
  reset()
  answer = { false, "no HTML clipboard on macOS yet: pbcopy writes plain text only" }
  copy.run({ "html" })
  ok(
    warnings[1] and warnings[1]:find("macOS", 1, true),
    "failure: the writer's reason reaches the user"
  )
  eq(#infos, 0, "failure: no success message")

  -- an older lib.nvim without the modules -------------------------------------
  do
    reset()
    local saved_md, saved_pre = package.loaded[MD], package.preload[MD]
    package.loaded[MD] = nil
    package.preload[MD] = function() error("module '" .. MD .. "' not found") end
    copy.run({ "html" })
    package.preload[MD] = saved_pre
    package.loaded[MD] = saved_md
    eq(#calls, 0, "old lib.nvim: nothing copied")
    ok(
      warnings[1] and warnings[1]:find("newer lib.nvim", 1, true),
      "old lib.nvim: says what is missing"
    )
  end

  -- through the :Markdown dispatcher ------------------------------------------
  do
    reset()
    buffer({ "**bold**" })
    local commands = require("markdown.commands")
    ok(vim.tbl_contains(commands.names(), "copy"), "dispatcher: knows copy")
    ok(commands.enabled("copy"), "dispatcher: copy is enabled by default")
    commands.execute({ "copy", "html" }, {})
    eq(calls[1] and calls[1].html, "<p><strong>bold</strong></p>", "dispatcher: runs copy html")
    eq(copy.complete("h")[1], "html", "complete: html")
  end

  package.loaded[CLIP] = saved_clip
end
