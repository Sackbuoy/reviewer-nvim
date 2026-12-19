local M = {}

local pickers = {}

pickers.telescope = function (items, on_select, display_fn, prompt)
  local telescope = require("telescope.pickers")
  local finders = require("telescope.finders")
  local conf = require("telescope.config").values
  local actions = require("telescope.actions")
  local state = require("telescope.actions.state")

  telescope.new({}, {
    prompt_title = prompt,
    finder = finders.new_table({
      results = items,
      entry_maker = function (item)
        local label = display_fn(item)
        return { value = item, display = label, ordinal = label }
      end
    }),
    sorter = conf.generic_sorter({}),
    attach_mappings = function (buf, _)
      actions.select_default:replace(function ()
        actions.close(buf)
        on_select(state.get_selected_entry().value)
      end)
      return true
    end
  }):find()
end

-- Each entry is "<index>\t<label>" with only the label shown, so two items
-- with the same label (two "nit" comments in one file) stay distinct.
pickers["fzf-lua"] = function (items, on_select, display_fn, prompt)
  local fzf = require("fzf-lua")
  local entries = {}
  for i, item in ipairs(items) do
    table.insert(entries, i .. "\t" .. display_fn(item):gsub("[\t\n]", " "))
  end
  fzf.fzf_exec(entries, {
    prompt = prompt .. "> ",
    fzf_opts = { ["--delimiter"] = "\t", ["--with-nth"] = "2.." },
    actions = {
      ["default"] = function (selected)
        local i = selected and selected[1] and tonumber(selected[1]:match("^(%d+)\t"))
        if i and items[i] then on_select(items[i]) end
      end
    }
  })
end

pickers.native = function (items, on_select, display_fn, prompt)
  vim.ui.select(
    items,
    {
      prompt = prompt,
      format_item = display_fn
    },
    function (selected)
      if selected then on_select(selected) end
    end
  )
end

-- display_fn is optional; defaults to item.title (suitable for reviews).
-- prompt names what is being picked ("Changed files", ...).
function M.pick(items, on_select, display_fn, prompt)
  display_fn = display_fn or function (item) return item.title end
  prompt = prompt or "Select"
  local config = require("reviewer-nvim.config")
  local pick = pickers[config.options.picker]
  if not pick then
    error("unknown picker: " .. tostring(config.options.picker))
  end
  pick(items, require("reviewer-nvim.helpers").guard(on_select), display_fn, prompt)
end

return M
