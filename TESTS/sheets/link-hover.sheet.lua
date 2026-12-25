-- Feature markdown.hover (TESTS/sheets/features.lua) with the real hover.nvim: the float shows the target of the link
-- under the cursor, on `:Hover show` or, for a picture, when the cursor rests -- the section of another file or of this
-- one, a missing file with its path, a folder with its folders first, a picture (its size: nothing can draw here), the
-- picture of a <figure> from its caption, and a web page. The page is served by this editor on 127.0.0.1; no other host
-- is asked.
return {
  id = "markdown.link-hover",
  feature = "markdown.hover",
  title = "markdown.nvim: the hover shows what a link points at",
  engine = "rpc",
  sizes = { { rows = 40, cols = 120 } },
  requires = {
    {
      lua = [[pcall(require, "hover")]],
      reason = "hover.nvim not found by TESTS/minimal_init.lua",
    },
    { lua = [[vim.fn.executable("curl") == 1]], reason = "curl is not installed" },
  },
  steps = {
    {
      lua = [[vim.opt.shortmess:append("I")
      vim.o.swapfile, vim.o.hidden, vim.o.updatetime = false, true, 50
      vim.o.cmdheight = 6 -- room for the message with the long temp paths, no hit-enter prompt
      _G.dir = vim.fs.normalize(vim.fn.tempname())
      vim.fn.mkdir(_G.dir .. "/folder/zz-sub", "p")
      local function write(name, lines) vim.fn.writefile(lines, _G.dir .. "/" .. name) end
      write("other.md", { "# Other", "intro", "", "## Setup", "how to set up", "", "### Deeper", "details", "", "## Usage", "how to use" })
      write("folder/aa-file.txt", { "x" })
      -- the first bytes of a PNG of 400 x 100 pixels
      local fd = assert(io.open(_G.dir .. "/wide.png", "wb"))
      fd:write("\137PNG\r\n\26\n\0\0\0\13IHDR\0\0\1\144\0\0\0\100\8\6\0\0\0\0\0\0\0")
      fd:close()

      -- a web server of this editor; `_G.asked` counts its requests
      _G.asked = 0
      local server = assert(vim.uv.new_tcp())
      server:bind("127.0.0.1", 0)
      server:listen(8, function()
        local client = assert(vim.uv.new_tcp())
        server:accept(client)
        client:read_start(function(_, data)
          if not data then return end
          _G.asked = _G.asked + 1
          local body = "<html><head><title>The local page</title></head><body>x</body></html>"
          client:write("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nConnection: close\r\nContent-Length: "
            .. #body .. "\r\n\r\n" .. body, function() client:close() end)
        end)
      end)
      _G.port = server:getsockname().port

      write("doc.md", {
        "# Doc",
        "",
        "See [setup](other.md#setup) and [below](#second-part).",
        "A [gone](missing/file.md) one, a [folder](folder), a [picture](wide.png).",
        ("The [page](http://127.0.0.1:%d/page?q=a%%20b)."):format(_G.port),
        "",
        "<figure>",
        '  <img src="wide.png">',
        "  <figcaption>A wide picture</figcaption>",
        "</figure>",
        "",
        "## Second part",
        "the text of the second part",
        "## Third part",
        "not this",
      })

      ---The title and the text of the hover float, "" without one.
      _G.hover = function()
        for _, w in ipairs(vim.api.nvim_list_wins()) do
          local c = vim.api.nvim_win_get_config(w)
          if c.relative ~= "" then
            local title = ""
            for _, chunk in ipairs(type(c.title) == "table" and c.title or {}) do title = title .. chunk[1] end
            return title .. "\n" .. table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false), "\n")
          end
        end
        return ""
      end
      _G.shows = function(part) return _G.hover():find(part, 1, true) ~= nil end
      ---Put the cursor on `text`, as moving there does.
      _G.on = function(text)
        for i, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
          local at = line:find(text, 1, true)
          if at then
            vim.api.nvim_win_set_cursor(0, { i, at })
            return
          end
        end
        error("not in the text: " .. text)
      end]],
      note = "a document with one link of each kind, and a web server on this machine",
    },
    {
      lua = [[require("markdown").setup({ hover = { delay_ms = 50, url = { fetch = true } } })
      vim.cmd.edit(_G.dir .. "/doc.md")]],
      note = "the real setup, with hover.url.fetch = true",
    },

    { lua = [[_G.on("[setup]")]], note = "rest on the link to a section of another file" },
    { input = "l", note = "the cursor moves on the link and rests" },
    {
      steady = 600,
      note = "a text target does not open by itself (auto_hover: pictures and PDFs do)",
    },
    { expect = [[_G.hover() == ""]], note = "no float" },
    { keys = ":Hover show<CR>", note = "ask for it" },
    {
      wait = [[_G.shows("## Setup") and _G.shows("how to set up")]],
      timeout = 5000,
      note = "that section is shown",
    },
    { expect = [[_G.shows("### Deeper")]], note = "with the part below it" },
    {
      expect = [[not _G.shows("## Usage") and not _G.shows("intro")]],
      note = "and nothing before or behind it",
    },

    { lua = [[_G.on("[below]")]], note = "the link to a heading of this file" },
    { keys = ":Hover show<CR>" },
    {
      wait = [[_G.shows("## Second part") and _G.shows("the text of the second part")]],
      timeout = 5000,
      note = "its section is shown",
    },
    { expect = [[not _G.shows("not this") and not _G.shows("## Setup")]], note = "and only that" },

    { lua = [[_G.on("[gone]")]], note = "a link to a file that does not exist" },
    { keys = ":Hover show<CR>" },
    { wait = [[_G.shows("broken link")]], timeout = 5000, note = "it is called broken" },
    { expect = [[_G.shows("missing/file.md")]], note = "with the path that was tried" },

    { lua = [[_G.on("[folder]")]], note = "a folder" },
    { keys = ":Hover show<CR>" },
    {
      wait = [[_G.shows("zz-sub/") and _G.shows("aa-file.txt")]],
      timeout = 5000,
      note = "its entries",
    },
    {
      expect = [[_G.hover():find("zz-sub/", 1, true) < _G.hover():find("aa-file.txt", 1, true)]],
      note = "folders first",
    },

    { lua = [[_G.on("[picture]")]], note = "a picture" },
    { input = "l" },
    {
      wait = [[_G.shows("wide.png") and _G.shows("400 × 100 px")]],
      timeout = 5000,
      note = "its name and size",
    },
    { lua = [[_G.on("# Doc")]], note = "away from every link" },
    { input = "l" },
    { wait = [[_G.hover() == ""]], timeout = 5000, note = "the float closes" },
    { lua = [[_G.on("A wide picture")]], note = "the caption of a figure" },
    { input = "l" },
    {
      wait = [[_G.shows("wide.png") and _G.shows("400 × 100 px")]],
      timeout = 5000,
      note = "shows the picture of the figure",
    },

    { lua = [[_G.on("[page]")]], note = "a web link" },
    { keys = ":Hover show<CR>" },
    {
      wait = [[_G.shows("The local page")]],
      timeout = 15000,
      note = "the title of the page is there",
    },
    { expect = [[_G.shows("200")]], note = "with the status the server gave" },
    { expect = [[_G.asked == 1]], note = "after one request to the server" },
    { keys = ":Hover links web fetch off<CR>", note = "no fetching any more" },
    { lua = [[_G.on("# Doc")]], note = "away from the link" },
    { input = "l" },
    { wait = [[_G.hover() == ""]], timeout = 5000, note = "the float closes" },
    { lua = [[_G.on("[page]")]], note = "the web link again" },
    { keys = ":Hover show<CR>" },
    {
      wait = [[_G.shows("127.0.0.1") and _G.shows("/page")]],
      timeout = 5000,
      note = "host and path",
    },
    { expect = [[_G.shows("a b")]], note = "and the query, decoded" },
    { steady = 600, note = "time for a request that must not come" },
    {
      expect = [[_G.asked == 1 and not _G.shows("The local page")]],
      note = "the server was not asked again",
    },
  },
  judge = { "the float stands at the link and reads well" },
  manual = {
    "with images.nvim in a terminal that draws pictures: the picture itself is shown, shaped to its size",
  },
}
