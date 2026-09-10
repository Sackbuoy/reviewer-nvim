local M = {}

local reviewer_native = require('libreviewer_native')
local s = require("reviewer-nvim.state")
local desc = require("reviewer-nvim.ui.description")

function M.setup(opts)
  require("reviewer-nvim.config").setup(opts)
end


function mytestfunc()
  -- option 1: this call populates all of the member data
  local reviewer = reviewer_native.new_reviewer()

  -- option 2: this initializes a mostly empty object
  local reviewer = reviewer_native.new_reviewer()
  local review = reviewer:get_reviews()[1]
  local comments = reviewer:fetch_comments(review)
  reviewer:set_comments(comments)

  reviewer:set_reviews()
  reviewer:set_comments()

  -- ...
  reviewer:get_reviews()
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
     selected:set_comments()
     s.set(selected, selected.get_comments, nil, nil)
     desc.open(selected, selected:get_comments())
   end)
end

function M.cli_test_func()
  for name, value in pairs(reviewer_native) do
      print("plugin funcs")
      print("plugin funcs: ", name..": "..type(value))
  end
  local reviewer = require('reviewer-nvim.helpers').reviewer()
  local r = reviewer:get_reviews()[1]
  s.set(r, r.comments, r.discussions, r.files)

  print(r.title)
  print(r.description)
  print(r.comments)
  print(r.discussions)
end

return M
