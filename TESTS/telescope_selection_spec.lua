-- TESTS/telescope_selection_spec.lua — the telescope backend of markdown.util.picker.
-- <CR> before the Telescope list is there: nothing is selected yet. telescope's get_selected_entry() is one global for
-- all pickers and still names the entry of the last one; taking that acted on something this picker never offered.

return function(H)
  local selected ---@type table|nil what is selected in this picker
  local press_enter
  local real = {}
  for name, mod in pairs({
    ["telescope"] = {
      register_extension = function(ext) return ext end,
    },
    ["telescope.pickers"] = {
      new = function(_, opts)
        return {
          find = function()
            opts.attach_mappings(1, function() end)
          end,
        }
      end,
    },
    ["telescope.finders"] = { new_table = function() end },
    ["telescope.config"] = { values = { generic_sorter = function() end } },
    ["telescope.previewers"] = { new_buffer_previewer = function() end },
    ["telescope.actions"] = {
      close = function() end,
      select_default = {
        replace = function(_, fn) press_enter = fn end,
      },
    },
    ["telescope.actions.state"] = {
      -- one global for all pickers: the entry of the last one
      get_selected_entry = function() return { value = "last picker" } end,
      get_current_picker = function()
        return {
          get_selection = function() return selected end,
        }
      end,
    },
  }) do
    real[name] = package.loaded[name] or false
    package.loaded[name] = mod
  end

  local chosen = {}
  require("markdown.util.picker").select(
    { "one", "two" },
    { backend = "telescope" },
    function(item) chosen[#chosen + 1] = item end
  )
  press_enter()
  H.eq(#chosen, 0, "an early <CR> chooses nothing")
  selected = { value = "two" }
  press_enter()
  H.eq(chosen[1], "two", "with the list there it is the selected entry")

  for name, mod in pairs(real) do
    package.loaded[name] = mod or nil
  end
end
