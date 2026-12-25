-- TESTS/picker_spec.lua — util/picker.lua backend selection + fallback.
---@diagnostic disable: missing-fields

return function(H)
  local eq, ok = H.eq, H.ok
  package.loaded["markdown.util.picker"] = nil
  local picker = require("markdown.util.picker")

  local items = { "one", "two", "three" }

  -- Stub vim.ui.select so the fallback path never blocks on real input.
  local orig_select = vim.ui.select
  local last_select_items = nil
  -- A test double over typed `vim.ui` surface: replacing the field is the
  -- point of the case, not a second definition of it.
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.ui.select = function(select_items, _opts, on_choice)
    last_select_items = select_items
    on_choice(select_items[1])
  end

  -- "select" backend goes straight to vim.ui.select.
  do
    local chosen = nil
    picker.select(items, { backend = "select" }, function(it) chosen = it end)
    eq(chosen, "one", "select backend picks first item via vim.ui.select")
  end

  -- Unknown backend falls back to vim.ui.select (with a warning, not asserted here).
  do
    local chosen = nil
    picker.select(items, { backend = "does_not_exist" }, function(it) chosen = it end)
    eq(chosen, "one", "unknown backend falls back to vim.ui.select")
  end

  -- telescope/fzf backends: plugins aren't installed in the test env, so both
  -- must fall back to vim.ui.select rather than erroring.
  for _, backend in ipairs({ "telescope", "fzf" }) do
    local chosen = nil
    picker.select(items, { backend = backend }, function(it) chosen = it end)
    eq(chosen, "one", backend .. " backend falls back to vim.ui.select when plugin missing")
  end

  -- Empty item list: no callback invocation, no error.
  do
    local called = false
    picker.select({}, { backend = "select" }, function() called = true end)
    ok(not called, "empty items never invoke on_choose")
  end

  ok(last_select_items ~= nil, "vim.ui.select was invoked at least once")

  -- ── telescope and fzf through lib.nvim.pick ────────────────────────────────
  local pick = require("lib.nvim.pick")
  local notify, notes = vim.notify, {}
  ---@diagnostic disable-next-line: duplicate-set-field
  vim.notify = function(msg) notes[#notes + 1] = tostring(msg) end
  local good, err = pcall(function()
    -- a lib.nvim without `pick.serves` would hand the name on without knowing it
    do
      local serves, plugin = pick.serves, package.loaded["fzf-lua"]
      pick.serves = nil
      package.loaded["fzf-lua"] = {}
      package.loaded["markdown.util.picker"] = nil
      local fresh = require("markdown.util.picker")
      local chosen = {}
      for _ = 1, 2 do
        fresh.select(items, { backend = "fzf" }, function(it) chosen[#chosen + 1] = it end)
      end
      eq(#chosen, 2, "old lib.nvim: vim.ui.select answers")
      eq(#notes, 1, "old lib.nvim: one message, however often a list opens")
      ok(
        notes[1]:find("lib.nvim.pick.serves, update lib.nvim", 1, true),
        "old lib.nvim: what is missing"
      )
      pick.serves, package.loaded["fzf-lua"] = serves, plugin
      package.loaded["markdown.util.picker"] = picker
    end

    if type(pick.serves) ~= "function" then
      print("n/a  the telescope and fzf backends: this lib.nvim has no pick.serves")
      return
    end

    for backend, engine in pairs({ telescope = "telescope", fzf = "fzf-lua" }) do
      local fake = pick.testing.fake()
      local fine, why = pcall(function()
        fake:engines({ telescope = true, ["fzf-lua"] = true })
        notes, last_select_items = {}, nil
        local links =
          { { n = 1, text = "same" }, { n = 2, text = "same" }, { n = 3, text = "other" } }
        local chosen = {}
        local function open(tag)
          picker.select(links, {
            backend = backend,
            prompt = "Links",
            format = function(it) return it.text end,
          }, function(it) chosen[#chosen + 1] = tag .. it.n end)
        end
        open("a")
        local opts = fake.calls[1].opts
        eq(fake.calls[1].op, "list", backend .. ": a list of lib.nvim.pick")
        eq(opts.engine, engine, backend .. ": on this engine")
        eq(opts.title, "Links", backend .. ": titled")
        eq(opts.marks, false, backend .. ": one item, no marks")
        eq(opts.format(links[3])[1][1], "other", backend .. ": a row shows the label")
        eq(opts.text, nil, backend .. ": ... and is matched by it")
        fake:pick(links[2])
        eq(table.concat(chosen, " "), "a2", backend .. ": of two equal labels the chosen one")

        chosen = {}
        open("a")
        fake:cancel()
        eq(#chosen, 0, backend .. ": a dismissed list chooses nothing")

        -- two lists at once: each answers for itself
        open("a")
        local first = fake.calls[#fake.calls].opts
        open("b")
        local second = fake.calls[#fake.calls].opts
        first.on_select(links[1], { items = { links[1] } })
        second.on_select(links[3], { items = { links[3] } })
        eq(table.concat(chosen, " "), "a1 b3", backend .. ": two open lists do not mix")

        eq(#notes, 0, backend .. ": nothing to say")
        eq(last_select_items, nil, backend .. ": vim.ui.select is not asked")

        -- the other engine does not stand in
        fake:engines({
          telescope = backend ~= "telescope" or "not installed",
          ["fzf-lua"] = backend ~= "fzf" or "not installed",
        })
        local calls = #fake.calls
        chosen = {}
        open("c")
        eq(#fake.calls, calls, backend .. ", not installed: the other one does not stand in")
        eq(table.concat(chosen, " "), "c1", backend .. ", not installed: vim.ui.select answers")
        eq(
          (notes[1] or ""):match("picker backend .*"),
          ('picker backend "%s" not available, falling back to vim.ui.select'):format(backend),
          backend .. ", not installed: said"
        )
      end)
      fake:restore()
      if not fine then error(why, 0) end
    end

    -- it is there and fails while it opens: said, and nothing else opens over it
    pick.register("markdown-broken", {
      serves = function() return true end,
      list = function() error("no window", 0) end,
    })
    notes, last_select_items = {}, nil
    local chosen = false
    local fine, why = pcall(
      picker.select,
      items,
      { backend = "telescope" },
      function() chosen = true end
    )
    pick.unregister("markdown-broken")
    if not fine then error(why, 0) end
    ok(
      (notes[1] or ""):find("the picker did not open: ", 1, true)
        and notes[1]:find("no window", 1, true),
      "a failure is reported with its reason: " .. tostring(notes[1])
    )
    eq(last_select_items, nil, "a failure: nothing else opens")
    ok(not chosen, "a failure: nothing is chosen")
  end)

  vim.notify = notify
  vim.ui.select = orig_select
  if not good then error(err, 0) end
end
