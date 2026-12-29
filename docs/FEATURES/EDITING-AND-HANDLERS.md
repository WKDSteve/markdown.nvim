# Editing and cursor-action handlers

Bold-toggling, body-text normalization, and the "what does the thing under my
cursor mean" dispatcher that opens anchors, images, URLs, and files.

## Body-text formatting

`:Markdown format` composes ops over a buffer, the file under the cursor, an
explicit path, or every `*.md` file below a directory: strip bold /
strikethrough / all-emphasis markers, collapse blank-line runs, trim trailing
whitespace, normalize bullet markers. A fenced code block, a leading YAML
front-matter block, and (inside a line) a code span / link target / raw HTML
tag are always left alone — the same protection `heading_format` gives
heading text, shared via `core/inline_segment.lua` and `core/emphasis.lua`.

- **Modules:** `core/body_format.lua`, `util/scope.lua`, `commands/format.lua`
- **Command:** `:Markdown format <op>... [scope=%|cfile|cwd|PATH] [dry-run]`
  (see [commands.md](../commands.md#markdown-format) for the op table and
  every scope value)
- Distinct from heading TEXT normalization (`:Markdown headings format`,
  below `heading_format`) and the GFM table formatter (`:Markdown table
  format`, [TABLES.md](TABLES.md)) — this one is body prose only.

## Bold wrap

Toggle `**bold**` on a visual selection.

Charwise (`v`) wraps exactly what is selected. Linewise (`V`) wraps the whole
line — every selected line, one span each — because that is what selecting a
line means. Indent, a blockquote's `>`, a list bullet or number, a task-list
checkbox, an ATX heading's hashes and trailing hard-break spaces stay outside
the wrap: `**- item**` is no longer a list item. A range where every non-blank
line is already bold unwraps instead.

- **Module:** `core/wrap.lua`
- **Keymap:** `**` (visual mode) — id `toggle_bold` (see
  [keymaps.md](../keymaps.md#bold-wrap--link-wrap))
- **Config:** `map_double_asterisk` (default `true`), `keep_inner_selection`
  (default `true` — after wrapping, keep only the inner text selected, not
  the `**` markers; charwise only, a linewise toggle re-selects its lines)

## Cursor action handler

Dispatches on whatever is under the cursor: heading/TOC/HTML anchors jump
in-buffer, images open (system viewer or in-Neovim preview), URLs open in
the browser, local files open via the system app (media/binary) or `:edit`
(text-like), and a `.pdf` link gets its own choice — system app vs.
pdfport.nvim, when installed (see
[INTEGRATIONS.md](INTEGRATIONS.md#pdfportnvim)). A linked file the system would
run instead of showing it is asked about first: the question shows the full path
and starts on "No".

On Windows a link can lead to another computer (`//server/share/x`), and one look
at such a path connects to it. Previews, the links check, `DD`, renames and
`:Markdown create fs` leave those links alone; a key that opens one asks first,
with the name of the computer, and starts on "No". The computer the document is
on and the one of the working directory are not asked about.

A `file:` address opens like the path it stands for, with the same questions. One
that names another computer has no path outside Windows: there a message says so
and nothing is opened. A target with any other scheme (`vscode://...`) is not
opened from here: it is never taken for a file, also where Windows would find one
behind a `..` in it.

On a line with several links the one under the cursor opens (with the
cursor elsewhere: the only link, or a picker). A parenthesis in prose is no
link: `(TCShell.exe in your Tosca folder)` never claims the line, and a bare
`(docs/notes.md)` opens only with the cursor inside it.

- **Module:** `handler/init.lua` (`handle_cursor_action`), delegating to
  `handler/url.lua`, `handler/file.lua`, `handler/image.lua`,
  `anchor/jump.lua`
- **Keymaps:** `<2-LeftMouse>`/`<C-LeftMouse>` (silent — a miss is a normal,
  frequent mouse-move outcome; double-click on a heading toggles its fold
  and on a checkbox steps it instead), `ma` (same, non-silent), `mi` (open image specifically), `mj`
  (jump to anchor specifically) — ids `cursor_action_2click`,
  `cursor_action_cclick`, `cursor_action`, `open_image`, `jump_anchor` (see
  [keymaps.md](../keymaps.md#cursor-action-handler))
- **Command:** `:OpenWithSystemApplication` (buffer-local; identical to `ma`
  — see [commands.md](../commands.md#buffer-local-commands-markdown-buffers-only))
- **Config:** `open.external_extensions` (which file extensions launch the
  system app instead of `:edit`); `image.preview` (`"ask"` default |
  `"preview"` | `"system"` — only meaningful with an in-Neovim image
  provider installed, see [INTEGRATIONS.md](INTEGRATIONS.md))

## Image paste / screenshot

Thin delegator to images.nvim's clipboard-image-to-file-and-link and
interactive-screenshot commands, exposed from `:Markdown <Tab>` for
discoverability rather than reimplemented.

- **Module:** `commands/image.lua`
- **Command:** `:Markdown image [paste|screenshot]` (default sub `paste`;
  see [commands.md](../commands.md#markdown-image))
- **Requires:** images.nvim (optional host, soft dependency — warns instead
  of erroring when absent). See
  [INTEGRATIONS.md](INTEGRATIONS.md#imagesnvim)

## Checkboxes

`- [ ] task` steps through open `[ ]`, done `[x]` and cancelled `[~]`, in every list
kind (`-`, `*`, `+`, `1.`, `1)`), indented, nested or quoted. Only the state
character is rewritten, so CRLF, the text and the cursor stay. A box in a fenced
code block is an example and is left alone; `[-]` (drawn as partial) starts the
cycle over.

- **Module:** `core/checkbox.lua` (`cycle`, `set`, `at`, `parse`)
- **Keymaps:** `<C-CR>`, `<S-CR>` (ids `checkbox_cycle_ctrl`, `checkbox_cycle_shift`;
  anywhere on the line, a line without a box does nothing), `<leader>mx`
  (`checkbox_cycle`, the fallback for a terminal without CSI-u / Kitty keys, where the
  other two arrive as `<CR>`), `<2-LeftMouse>` on the box itself
- **Menu:** Cycle Checkbox and the direct states, on a checkbox line only
  ([menu.md](../menu.md))
- **Config:** `checkbox.states` (default `{ " ", "x", "~" }`, one character each),
  `render.checkboxes.cancelled` (default `☒`), `menu.checkbox`
- **Browser preview:** mdview.nvim draws only `[ ]` and `[x]` as boxes (comrak's task
  list); `[~]` shows as literal text there

## No completion menu on a thematic break

Typing `---` to draw a horizontal rule used to leave the completion menu
open (blink.cmp does not count `-` as a keyword character, so the word sources
list everything), and the `<CR>` meant to end the line accepted the first item.
While the cursor line is nothing but a thematic break (`---`, `***`, `___`,
also spaced like `- - -`, up to three spaces of indent) the guard keeps the
menu shut: it closes an open blink.cmp, nvim-cmp or built-in popup menu and
sets `vim.b.completion = false` so blink opens no new one. As soon as the line
is something else, the cursor leaves it or Insert mode ends, the buffer gets
its previous `vim.b.completion` back.

- **Module:** `core/hr_completion_guard.lua`
- **Feature name:** `hr_completion_guard` (on by default; turn it off with
  `features = { disable = { "hr_completion_guard" } }`)
