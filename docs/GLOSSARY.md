# Glossary

The words this repository uses, explained as far as they matter here. It is not
a manual: each entry says what the term means in markdown.nvim and where to read
more. How to use the commands is in [commands.md](commands.md).

- [Documents and headings](#documents-and-headings)
- [Links](#links)
- [Tables](#tables)
- [Display and configuration](#display-and-configuration)
- [Family libraries](#family-libraries)

## Documents and headings

| Term | Meaning here | More |
| --- | --- | --- |
| **Fenced-block scope** | A code block tagged `markdown`, `md`, `mdx` or similar is a document of its own: with the cursor inside, TOC, navigation and level shift act on the block; outside, they skip fenced blocks. | [fenced-scope.md](fenced-scope.md) |
| **Scope** (`%`, `cfile`, `cwd`, `PATH`) | The argument that says what a command works on: this buffer, the file under the cursor, every `*.md` below the directory, or a given path. Not the fenced-block scope. | [commands.md](commands.md#markdown-format) |
| **TOC** | The generated table of contents. Running the command again updates it. | [HEADINGS.md](FEATURES/HEADINGS.md#table-of-contents) |
| **Headline spacing** | A blank line, `---`, blank line between H2 and deeper sections that have content. | [HEADINGS.md](FEATURES/HEADINGS.md#headline-spacing) |
| **Heading format** | Normalizes a heading's text (emphasis markers, spaces, capitals), not its level. | [HEADINGS.md](FEATURES/HEADINGS.md#heading-text-formatting) |
| **Checkbox state** | The character in `[ ]`. Stepping goes through open, done (`x`) and cancelled (`~`) by default. | [EDITING-AND-HANDLERS.md](FEATURES/EDITING-AND-HANDLERS.md#checkboxes) |

## Links

| Term | Meaning here | More |
| --- | --- | --- |
| **Cursor action** | One key or double-click that does what the thing under the cursor calls for: jump to an anchor, open an image, URL, file or PDF. | [EDITING-AND-HANDLERS.md](FEATURES/EDITING-AND-HANDLERS.md#cursor-action-handler) |
| **Anchor** / **slug** | The `#name` of a heading, derived from its text the way GitHub does it. TOC, reference sync and link check share one rule. | [LINKS-AND-REFERENCES.md](FEATURES/LINKS-AND-REFERENCES.md#anchor-jump-and-slug) |
| **Reference sync** (`refs`) | Renaming a heading updates the `#anchor` links and the TOC that point to it. By default on save. | [LINKS-AND-REFERENCES.md](FEATURES/LINKS-AND-REFERENCES.md#reference-sync-refs) |
| **Link check** | `:Markdown links check`: diagnostics for dead relative links and duplicate heading anchors. | [LINKS-AND-REFERENCES.md](FEATURES/LINKS-AND-REFERENCES.md#link-diagnostics) |
| **Link sanitize** | Rewrites link targets to forward slashes and a `./` prefix. It runs on every save unless `links.sanitize_on_save = false`. | [LINKS-AND-REFERENCES.md](FEATURES/LINKS-AND-REFERENCES.md#link-sanitize) |
| **Delete linked file** (`DD`) | Deletes the line and, after asking, the file its first link points to. The dialog counts other links to that file. | [LINKS-AND-REFERENCES.md](FEATURES/LINKS-AND-REFERENCES.md#delete-a-link-and-the-file-behind-it) |
| **Picker backend** | What shows a list to choose from (`links.picker`): ui.nvim's chooser (`hover_select`, the default), `vim.ui.select`, Telescope or fzf-lua. | [links-picker.md](templates/links-picker.md) |
| **Hover preview** | The float showing what a link or path points at. The float belongs to hover.nvim; markdown.nvim supplies links and `#heading` sections. | [hover.md](hover.md) |

## Tables

| Term | Meaning here | More |
| --- | --- | --- |
| **GFM table** | A pipe table with a delimiter row (GitHub Flavored Markdown). The format everything here reads by default. | [TABLES.md](FEATURES/TABLES.md#table_fmt--gfm-formatter) |
| **Table mode** / **tableize** | Table mode aligns the table as you type; tableize turns delimited text into a table. | [TABLES.md](FEATURES/TABLES.md#table_mode--live-auto-format) |
| **TableView** | A floating preview of a table where you can also resize columns, reorder rows and write back. | [TABLES.md](FEATURES/TABLES.md#tableview--floating-browser--export) |
| **Wrap** / **continuation row** | With a maximum width, a long cell flows into further table rows that belong to the same record. This changes the file. | [table-wrap.md](table-wrap.md) |
| **Grid** (`table render`) | Draws tables as boxes fitted to the window. Display only. | [table-wrap.md](table-wrap.md#virtual-grid-rendering) |
| **Truncate** | Shows over-wide cells cut with `…`, the full text in a popup. Display only. | [TABLES.md](FEATURES/TABLES.md#table_truncate--table_popup--one-row-per-record-full-text-on-demand) |
| **Table format** / **convert** | A notation a table is read and written in (GFM, org, box, CSV, LaTeX and more). `convert` reports what the target cannot keep. | [TABLES.md](FEATURES/TABLES.md#tables--formats-beyond-gfm-one-registry) |

## Display and configuration

| Term | Meaning here | More |
| --- | --- | --- |
| **Native rendering** | `:Markdown render` draws headings, bullets, code blocks, callouts and tables in the buffer. The text is not changed. | [INTEGRATIONS.md](FEATURES/INTEGRATIONS.md#native-rendering-formerly-render-markdownnvim) |
| **Feature** | A part of the plugin that can be switched off through `features` in `setup()`. | [configuration.md](configuration.md#feature-gating) |

## Family libraries

| Term | Meaning here | More |
| --- | --- | --- |
| **lib.nvim** | Shared base of the plugins of this family: command layer, notifications, file writes, progress. | [lib.nvim](https://github.com/WKDSteve/lib.nvim) |
| **ui.nvim** | Optional here: it draws the default picker and the confirmation dialogs, and its right-click menu shows this plugin's entries. | [ui.nvim](https://github.com/WKDSteve/ui.nvim) |
| **testing.nvim** | Test runner of this family; runs the specs headless. | [testing.nvim](https://github.com/WKDSteve/testing.nvim) |
