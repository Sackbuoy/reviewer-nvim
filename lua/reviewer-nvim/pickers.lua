local M = {}

local pickers = {}

pickers.telescope = function (items, on_select, display_fn)
  local telescope = require("telescope.pickers")
  local finders = require("telescope.finders")
  local conf = require("telescope.config").values
  local actions = require("telescope.actions")
  local state = require("telescope.actions.state")

  telescope.new({}, {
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

pickers["fzf-lua"] = function (items, on_select, display_fn)
  local fzf = require("fzf-lua")
  local labels = {}
  local index = {}
  for _, item in ipairs(items) do
    local label = display_fn(item)
    table.insert(labels, label)
    index[label] = item
  end
  fzf.fzf_exec(labels, {
    actions = {
      ["default"] = function (selected)
        on_select(index[selected[1]])
      end
    }
  })
end

pickers.native = function (items, on_select, display_fn)
  vim.ui.select(
    items,
    {
      prompt = "Select",
      format_item = display_fn
    },
    function (selected)
      if selected then on_select(selected) end
    end
  )
end

-- display_fn is optional; defaults to item.title (suitable for reviews)
function M.pick(items, on_select, display_fn)
  display_fn = display_fn or function (item) return item.title end
  local config = require("reviewer-nvim.config")
  local pick = pickers[config.options.picker]
  if not pick then
    error("unknown picker: " .. tostring(config.options.picker))
  end
  pick(items, require("reviewer-nvim.helpers").guard(on_select), display_fn)
end

return M
