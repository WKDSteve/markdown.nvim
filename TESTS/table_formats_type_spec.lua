-- TESTS/table_formats_type_spec.lua — the `Mkdn.TableFormat` alias and docs/configuration.md name
-- exactly the embedded formats the table registry knows.

return function(H)
  local eq = H.eq
  local registry = require("markdown.tables.registry")

  local types = vim.api.nvim_get_runtime_file("lua/markdown/@types/init.lua", false)[1]
  H.ok(types ~= nil, "@types/init.lua on the runtimepath")
  local root = vim.fn.fnamemodify(types, ":h:h:h:h")

  ---@param text string
  ---@return string
  local function quoted(text)
    local out = {}
    for name in text:gmatch('"([%w_]+)"') do
      out[#out + 1] = name
    end
    table.sort(out)
    return table.concat(out, ",")
  end

  local names = registry.embedded()
  table.sort(names)
  local expected = table.concat(names, ",")

  local alias
  for _, line in ipairs(vim.fn.readfile(types)) do
    alias = alias or line:match("^%-%-%-@alias Mkdn%.TableFormat (.+)$")
  end
  H.ok(alias ~= nil, "Mkdn.TableFormat alias declared")
  eq(quoted(alias or ""), expected, "alias lists every embedded format of the registry")

  local docs = vim.fn.readfile(root .. "/docs/configuration.md")
  local listed
  for i, line in ipairs(docs) do
    if line:match("^%s*%-%- formats = ") then listed = docs[i + 1] end
  end
  H.ok(listed ~= nil, "docs/configuration.md documents table.formats")
  eq(quoted(listed or ""), expected, "docs/configuration.md lists every embedded format")
end
