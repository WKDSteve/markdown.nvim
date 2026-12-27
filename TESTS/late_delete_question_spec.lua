-- TESTS/late_delete_question_spec.lua -- the question of `DD` comes after a search for other links. When it comes late
-- (the reader went elsewhere, or it took a while) it is asked in a way that takes no typed-ahead answer: the `y` of a
-- `yy` deleted the file.

return function(H)
  local eq, ok = H.eq, H.ok
  local api = vim.api
  local root = H.tmproot("late_delete_question")
  local file_refs = require("markdown.core.file_refs")
  local link_delete = require("markdown.core.link_delete")
  local real_find, real_confirm = file_refs.find_references_async, package.loaded["ui.kit.confirm"]
  local real_prompt_ms = link_delete.PROMPT_MS

  local how, answer_search
  local function record(name)
    return function(opts)
      how = name
      if name == "ask" then
        eq(opts.keep_on_focus_lost, false, "leaving the question still answers no")
      end
    end
  end

  local good, err = pcall(function()
    vim.fn.writefile({ "x" }, root .. "/target.md")
    ---@diagnostic disable-next-line: duplicate-set-field
    file_refs.find_references_async = function(_, _, callback)
      answer_search = function() callback({}, true) end
    end
    package.loaded["ui.kit.confirm"] = { open = record("open"), ask = record("ask") }

    ---Press `DD`, do `meanwhile`, let the search answer.
    ---@param meanwhile fun()|nil
    ---@return string
    local function press(meanwhile)
      vim.cmd("silent! only")
      local buf = api.nvim_create_buf(true, false)
      api.nvim_buf_set_name(buf, root .. "/doc" .. buf .. ".md")
      api.nvim_buf_set_lines(buf, 0, -1, false, { "see [T](target.md)", "text" })
      api.nvim_set_current_buf(buf)
      how = nil
      link_delete.run(buf)
      if meanwhile then meanwhile() end
      answer_search()
      return how
    end

    link_delete.PROMPT_MS = 60 * 60 * 1000
    eq(press(), "open", "an answer right after the key is asked for at once")
    eq(press(function() vim.cmd("enew") end), "ask", "another buffer by then")
    eq(press(function() vim.cmd("split") end), "ask", "another window by then")
    eq(press(function() api.nvim_win_set_cursor(0, { 2, 0 }) end), "ask", "the cursor moved on")
    eq(
      press(function() api.nvim_buf_set_lines(0, -1, -1, false, { "more" }) end),
      "ask",
      "the text was edited"
    )

    link_delete.PROMPT_MS = 0
    eq(press(), "ask", "a search that took a while")
    ok(vim.uv.fs_stat(root .. "/target.md") ~= nil, "nothing was deleted without an answer")
  end)

  file_refs.find_references_async, package.loaded["ui.kit.confirm"] = real_find, real_confirm
  link_delete.PROMPT_MS = real_prompt_ms
  vim.cmd("silent! only")
  if not good then error(err, 0) end
end
