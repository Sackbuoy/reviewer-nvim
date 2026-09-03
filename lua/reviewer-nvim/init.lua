local M = {}

function M.setup(opts)
  require("reviewer-nvim.config").setup(opts)
end

-- return a list of reviews for the current repo
function M.list_reviews()
  local reviewer = require('reviewer-nvim.helpers').reviewer()
  return reviewer:get_reviews()
end

-- Open configured picker to select a review
function M.select_review()
  local reviewer = require('reviewer-nvim.helpers').reviewer()
  local reviews = reviewer.get_reviews()

   require("reviewer-nvim.pickers").pick(reviews, function(selected)
     print("selected: " .. selected.title)
     vim.notify("selected: " .. selected.title)
     -- TODO: add reviewer:start_review(selected) call
   end)

end

return M
