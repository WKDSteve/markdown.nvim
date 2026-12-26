-- TESTS/table_render_incremental_spec.lua -- the table render reads only what a change can have touched: after any edit
-- the buffer must look as after a render of the whole of it, also below a code block that starts far above.

return function(H)
  local ok, eq = H.ok, H.eq
  local render = require("markdown.core.table_render")
  local api = vim.api
  local ns = api.nvim_create_namespace("markdown_table_render")

  local had = api.nvim_get_current_buf()
  local buf = api.nvim_create_buf(true, false)
  api.nvim_set_current_buf(buf)

  local POOL = {
    "some text",
    "",
    "| a | b |",
    "|---|---|",
    "| 1 | a longer cell |",
    "| `x` | y |",
    "  | indented | row |",
    "```",
    "~~~",
    "```lua",
    "- | a list | item |",
    "# Head",
  }

  local function picture()
    local out = {}
    for _, m in ipairs(api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })) do
      local d = m[4]
      if d.virt_lines or d.conceal_lines then
        local text = {}
        for _, line in ipairs(d.virt_lines or {}) do
          for _, chunk in ipairs(line) do
            text[#text + 1] = chunk[1]
          end
          text[#text + 1] = "/"
        end
        out[#out + 1] = ("%d %s %s %s"):format(
          m[2],
          tostring(d.conceal_lines),
          tostring(d.virt_lines_above),
          table.concat(text)
        )
      end
    end
    table.sort(out)
    return table.concat(out, "\n")
  end

  local start = { "```", "| not | a table |", "|---|---|" }
  for i = 4, 60 do
    start[i] = "code " .. i
  end
  vim.list_extend(start, { "```", "", "| a | b |", "|---|---|", "| 1 | 2 |", "", "text" })
  api.nvim_buf_set_lines(buf, 0, -1, false, start)
  render.enable(buf)
  ok(picture() ~= "", "the table below the code block is drawn")

  local seed = 7
  local function random(n)
    seed = (seed * 1103515245 + 12345) % 2147483648
    return math.floor(seed / 65536) % n
  end

  local wrong
  for step = 1, 600 do
    local n = api.nvim_buf_line_count(buf)
    local at = random(n + 1)
    local drop = random(4) == 0 and random(4) or random(2)
    local add = {}
    for i = 1, random(3) do
      -- fence lines now and then only, or most of the buffer would be one code block
      local pick = POOL[random(#POOL) + 1]
      if pick:match("^[`~]") and random(3) > 0 then pick = "| z |" end
      add[i] = pick
    end
    api.nvim_buf_set_lines(buf, at, math.min(at + drop, n), false, add)
    if random(3) == 0 then
      api.nvim_win_set_cursor(0, { random(api.nvim_buf_line_count(buf)) + 1, 0 })
    end
    -- sometimes two changes before the next render
    if random(4) ~= 0 then
      render.render(buf)
      local partly = picture()
      render.render(buf, true)
      if partly ~= picture() then
        wrong = ("step %d, lines:\n%s\n-- partly:\n%s\n-- whole:\n%s"):format(
          step,
          table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n"),
          partly,
          picture()
        )
        break
      end
    end
  end
  eq(wrong, nil, "a partial render draws what a whole one draws")

  -- and it does not read the whole buffer for a change in the text
  api.nvim_buf_set_lines(buf, 0, -1, false, start)
  render.render(buf, true)
  local get, most = api.nvim_buf_get_lines, 0
  api.nvim_buf_get_lines = function(b, first, last, strict)
    local out = get(b, first, last, strict)
    most = math.max(most, #out)
    return out
  end
  api.nvim_buf_set_lines(buf, -1, -1, false, { "more text" })
  local done, err = pcall(render.render, buf)
  api.nvim_buf_get_lines = get
  assert(done, err)
  ok(most < 10, "lines read for a change in the text: " .. most)

  -- unloading ends the attach: after the reload the render must follow the changes again
  local file = vim.fn.tempname() .. ".md"
  vim.fn.writefile(start, file)
  vim.cmd.edit(vim.fn.fnameescape(file))
  local loaded = api.nvim_get_current_buf()
  render.enable(loaded)
  api.nvim_set_current_buf(had)
  vim.cmd("bunload! " .. loaded)
  api.nvim_set_current_buf(loaded)
  render.render(loaded, true)
  most = 0
  api.nvim_buf_get_lines = function(b, first, last, strict)
    local out = get(b, first, last, strict)
    most = math.max(most, #out)
    return out
  end
  api.nvim_buf_set_lines(loaded, -1, -1, false, { "more text" })
  done, err = pcall(render.render, loaded)
  api.nvim_buf_get_lines = get
  assert(done, err)
  ok(most < 10, "lines read after a reload: " .. most)
  render.disable(loaded)
  api.nvim_set_current_buf(had)
  api.nvim_buf_delete(loaded, { force = true })
  vim.fn.delete(file)

  render.disable(buf)
  api.nvim_set_current_buf(had)
  api.nvim_buf_delete(buf, { force = true })
end
