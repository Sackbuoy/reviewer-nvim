local M = {}

local pickers = {}

pickers.telescope = function(reviews, on_select)
  local telescope = require("telescope.pickers")
  local finders   = require("telescope.finders")
  local conf      = require("telescope.config").values
  local actions   = require("telescope.actions")
  local state     = require("telescope.actions.state")

  telescope.new({}, {
    finder = finders.new_table({
      results = reviews,
      entry_maker = function(review)
        return {
          value   = review,
          display = review.title,
          ordinal = review.title,
        }
      end,
    }),
    sorter = conf.generic_sorter({}),
    attach_mappings = function(buf, _)
      actions.select_default:replace(function()
        actions.close(buf)
        on_select(state.get_selected_entry().value)
      end)
      return true
    end,
  }):find()
end

pickers["fzf-lua"] = function(reviews, on_select)
  local fzf = require("fzf-lua")
  local items = {}
  local index = {}
  for _, review in ipairs(reviews) do
    table.insert(items, review.title)
    index[review.title] = review
  end
  fzf.fzf_exec(items, {
    actions = {
      ["default"] = function(selected)
        on_select(index[selected[1]])
      end,
    },
  })
end

pickers.native = function(reviews, on_select)
  vim.ui.select(reviews, {
    prompt = "Select review",
    format_item = function(review) return review.title end,
  }, function(selected)
    if selected then on_select(selected) end
  end)
end

function M.pick(reviews, on_select)
 local config = require("reviewer-nvim.config")
 local pick = pickers[config.options.picker]
 if not pick then
   error("unknown picker: " .. tostring(config.options.picker))
 end
 pick(reviews, on_select)
end

return M
