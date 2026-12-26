# Quickstart

Open a Markdown file and give it a table of contents:

```vim
:Markdown toc
```

Then the rest of the everyday set:

```vim
:Markdown links show     " scan, list and open the links in a picker
:Markdown create fs      " create the files the local links point at
:Markdown refs           " sync #anchor links with renamed headings
:Markdown table format   " format and align the table under the cursor
:Markdown scope          " treat the fenced block under the cursor as its own document
:Markdown export pdf     " the buffer to PDF, via pdfport.nvim
```

Rest the cursor on a link to a picture or a PDF and a small float previews it.
For anything else (another file's section, a directory listing, an in-page
anchor, a missing target) ask with `:Hover show`; web links stay quiet until
switched on. A path written as plain text works the same way, in any filetype:
`./assets/diagram.png` in a code comment, or a truncated `...nvim/init.lua:42`
out of a log. That float is
[hover.nvim](https://github.com/WKDSteve/hover.nvim); the detail is
[hover.md](hover.md).

Verify your setup any time with:

```vim
:checkhealth markdown
```

See [what-you-get.md](what-you-get.md) for the rest of the surface at a
glance, or [commands.md](commands.md) for the full reference.
