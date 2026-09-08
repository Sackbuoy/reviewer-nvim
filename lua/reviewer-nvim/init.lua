local M = {}

local reviewer_native = require('libreviewer_native')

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
  local reviews = reviewer:get_reviews()

   require("reviewer-nvim.pickers").pick(reviews, function(selected)
     print("selected: " .. selected.title)
     vim.notify("selected: " .. selected.title)
     -- TODO: add reviewer:start_review(selected) call
   end)
end

function M.cli_test_func()
  for name, value in pairs(reviewer_native) do
      print("plugin funcs")
      print(name, type(value))
  end
  local reviewer = require('reviewer-nvim.helpers').reviewer()
  local selected_review = reviewer:get_reviews()[1]
  print("files")
  local files = reviewer:get_files_for_review(selected_review.review_id)
  for _, f in ipairs(files) do
    print(f.path)
    print(f.additions)
    print(f.deletions)
    print(f.change_type)
  end
end

return M
