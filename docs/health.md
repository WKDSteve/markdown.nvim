# Health

```vim
:checkhealth markdown
```

Reports the Neovim version, the link opener chain with the last open attempts (what was started, how it ended), config
sanity, the optional host plugins (`:Markdown preview` / `mdview`, the picker backends),
required `lib.nvim` (the `:Markdown`/`:TableView*` command layer) plus its
optional `which-key` integration and picker-backend choice, whether
`nvim-web-devicons` is there for the language icons of rendered code blocks, and the
`fenced_scope` state (enabled ops + which fence-detection backend is active).
It also reports the checkbox states, `links.sanitize_on_save`, native rendering,
the optional companions (pdfport.nvim, images.nvim) and the declared external
tools.

With mdview.nvim installed it also adds an info line (never a warning) when mdview's
`browser.focus` is not `"nvim"` or `browser.behavior` is not `"reuse"`, the two
settings that keep a screen-shared preview from stealing keyboard focus. The
`focus` hint is skipped when `browser.open_mode` is `"isolated"`, where that
option has no effect.
