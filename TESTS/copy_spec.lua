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

  -- plain and raw ---------------------------------------------------------------
  do
    local CLIPBOARD = "markdown.util.clipboard"
    local saved_clipboard = package.loaded[CLIPBOARD]
    local texts, accept = {}, true
    package.loaded[CLIPBOARD] = {
      copy = function(text)
        texts[#texts + 1] = text
        return accept
      end,
    }

    local function plain(lines) return table.concat(copy.plain_lines(lines), "|") end
    eq(
      plain({
        "See [the docs](https://example.com/a.htm#X) and [x](https://b.org).",
        "Same: [https://c.org](https://c.org), empty: [](https://d.org), auto: <https://e.org>.",
        "Image: ![shot](./img/a.png), path: [notes](./notes.md)",
        "```",
        "[kept](https://f.org) <https://g.org>",
        "```",
        "no link here",
      }),
      table.concat({
        "See the docs (https://example.com/a.htm#X) and x (https://b.org).",
        "Same: https://c.org, empty: https://d.org, auto: https://e.org.",
        "Image: shot (./img/a.png), path: notes (./notes.md)",
        "[kept](https://f.org) <https://g.org>",
        "no link here",
      }, "|"),
      "plain_lines: links written out, a code block without its fence lines and untouched"
    )
    eq(
      plain({ "[<https://h.org>](https://h.org)" }),
      "https://h.org",
      "plain_lines: an autolink as the text is the URL itself"
    )
    eq(
      plain({
        'See [Ticket 123] and [docs](https://x.org/a), [Foo](https://w.org/wiki/Foo_(bar)), [t](https://y.org "Title") `[c](https://z.org)`',
        "~~~",
        "![kept](a.png)",
        "~~~",
      }),
      table.concat({
        "See [Ticket 123] and docs (https://x.org/a), Foo (https://w.org/wiki/Foo_(bar)), t (https://y.org) [c](https://z.org)",
        "![kept](a.png)",
      }, "|"),
      "plain_lines: a bracket before a link, parentheses in a target, a title, a code span, a ~~~ fence"
    )
    eq(
      plain({
        "## **Setup** of `x` ##",
        "See [some](http://google.com) and **bold _it_**, *em*, __strong__, ~~gone~~.",
        "* item with *star* and snake_case_name, a * b * c",
        "- [ ] task \\*not em\\* [`code` text](https://a.org/x_y_z*q*)",
        "> quote | a | **b** |",
        "#hashtag stays",
      }),
      table.concat({
        "Setup of x",
        "See some (http://google.com) and bold it, em, strong, gone.",
        "* item with star and snake_case_name, a * b * c",
        "- [ ] task *not em* code text (https://a.org/x_y_z*q*)",
        "> quote | a | b |",
        "#hashtag stays",
      }, "|"),
      "plain_lines: headings, emphasis, code spans and escapes lose their marks; lists, boxes, quotes and URLs stay"
    )
    eq(
      plain({ "````md", "```", "**in**", "```", "````", "after" }),
      "```|**in**|```|after",
      "plain_lines: a fence closes only on a run as long as its own"
    )
    eq(
      plain({ "> * item *x*", "a * b *c* and _d_ __e__ *f *g*" }),
      "> * item x|a * b c and d e *f g",
      "plain_lines: a mark with a space inside it does not swallow the emphasis after it"
    )

    reset()
    buffer({ "See [the docs](https://example.com).", "", "- one" })
    copy.run({ "plain" })
    eq(texts[1], "See the docs (https://example.com).\n\n- one", "plain: the written-out text")
    eq(#calls, 0, "plain: not the HTML writer")
    ok(
      infos[1] and infos[1]:find("3 line(s) copied as plain text", 1, true),
      "plain: says what it copied"
    )

    reset()
    copy.run({ "raw" }, { range = 2, line1 = 1, line2 = 1 })
    eq(texts[2], "See [the docs](https://example.com).", "raw: the lines as they are")
    ok(infos[1] and infos[1]:find("copied as they are", 1, true), "raw: says what it copied")

    reset()
    accept = false
    copy.run({ "raw" })
    ok(
      warnings[1] and warnings[1]:find("no clipboard provider", 1, true),
      "raw: a failed write is reported"
    )
    eq(#infos, 0, "raw: no success message on failure")

    eq(table.concat(copy.complete(""), ","), "html,plain,raw", "complete: all three formats")
    package.loaded[CLIPBOARD] = saved_clipboard
  end

  package.loaded[CLIP] = saved_clip
end
