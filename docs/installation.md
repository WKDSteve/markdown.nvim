# Installation

## Requirements

| Tool | Required | Purpose |
|------|----------|---------|
| Neovim | **>= 0.11** | core (`vim.system`, used unconditionally by the reverse-reference search behind `DD` once `rg` is on `$PATH`) |
| [lib.nvim](https://github.com/WKDSteve/lib.nvim) | **required** | the `:Markdown`/`:TableView*` command layer (`lib.nvim.bindings.usercmd.composer`), plus buffer debouncing |
| `rg` (ripgrep) | optional | speeds up the reverse file-reference search (`core.file_refs`); see [docs/install.json](install.json) |

No other external tools are required — every other integration below is a
plugin, not a CLI, and every one of them is optional:

| | Buys you |
| --- | --- |
| [hover.nvim](https://github.com/WKDSteve/hover.nvim) | The link and path preview float |
| [pdfport.nvim](https://github.com/WKDSteve/pdfport.nvim) | `.pdf` targets rendered in a buffer, and `:Markdown export pdf` |
| [images.nvim](https://github.com/WKDSteve/images.nvim), [snacks.nvim](https://github.com/folke/snacks.nvim), [image.nvim](https://github.com/3rd/image.nvim) | Image previews in a float, and `:Markdown image paste\|screenshot` |
| [mdview.nvim](https://github.com/WKDSteve/mdview.nvim) | The browser preview back end (in-buffer rendering is built in) |
| telescope.nvim, fzf-lua, snacks.picker | Picker backends for link selection |
| [ui.nvim](https://github.com/WKDSteve/ui.nvim) | `ui.kit.select` is the default picker backend and `ui.kit.confirm` backs the `DD` delete-linked-file confirm dialog — both fall back to `vim.ui.select`/a plain `dd` when absent |

`rg` is declared in [install.json](install.json) and read by lib.nvim's
[deps module](https://github.com/WKDSteve/lib.nvim/blob/main/lua/lib/nvim/deps/README.md).
`:Lib deps show markdown.nvim` says what is missing, `:Lib deps install
markdown.nvim` offers to install it and asks first. With
`vim.g.lib_nvim_deps_first_run = true` (opt-in) a popup also reports it once,
the first time `setup()` runs; `vim.g.lib_nvim_deps_disabled_plugins =
{ "markdown.nvim" }` then leaves this plugin out.

## Setup

The plugin is FileType-scoped, so `ft = { "markdown", "mdx", "md" }` is the
natural lazy trigger. The `:Markdown` command is registered with the first
Markdown buffer, so loading the plugin eagerly does not make it available
earlier.

### lazy.nvim

```lua
{
  "WKDSteve/markdown.nvim",
  dependencies = {
    "WKDSteve/lib.nvim",
    "WKDSteve/hover.nvim",
  },
  ft = { "markdown", "mdx", "md" },
  config = function()
    require("markdown").setup()
  end,
}
```

### packer.nvim

```lua
use({
  "WKDSteve/markdown.nvim",
  requires = { "WKDSteve/lib.nvim", "WKDSteve/hover.nvim" },
  ft = { "markdown", "mdx", "md" },
  config = function()
    require("markdown").setup()
  end,
})
```

### vim-plug

```vim
Plug 'WKDSteve/lib.nvim'
Plug 'WKDSteve/markdown.nvim', { 'for': ['markdown', 'mdx', 'md'] }
```

```lua
require("markdown").setup()
```
