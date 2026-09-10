local M = {}

local reviewer_native = require('libreviewer_native')
local s = require("reviewer-nvim.state")
local desc = require("reviewer-nvim.ui.description")
local helpers = require("reviewer-nvim.helpers")

function M.setup(opts)
  require("reviewer-nvim.config").setup(opts)
end

function M.select_review_file()
  local r = s.get_review()
  if r == nil then
    print("no active review")
    return
  end

  r:set_changed_files()
  s.set(r, nil, nil, r:get_changed_files())

  require("reviewer-nvim.pickers").pick(s.get_files(), function(selected)
    print("selected: " .. selected.path)
     local diff = r:fetch_file_diff(selected.path)
     vim.cmd("edit " .. selected.path)
     local bufnr = vim.api.nvim_get_current_buf()
     require("reviewer-nvim.ui.highlights").apply(bufnr, diff)
  end, function(f)
    local added = "0"
    local deleted = "0"
    if f.additions ~= nil then added = tostring(f.additions) end
    if f.deleted ~= nil then deleted = tostring(f.additions) end
    return "[+"..added.."/-"..deleted.."]".." "..f.path end)
end

-- return a list of reviews for the current repo
function M.list_reviews()
  local reviewer = helpers.reviewer()
  return reviewer:get_reviews()
end

-- Open configured picker to select a review
function M.select_review()
  local reviewer = helpers.reviewer()
  local reviews = reviewer:get_reviews()


   require("reviewer-nvim.pickers").pick(reviews, function(selected)
     print("selected: " .. selected.title)
     helpers.git_checkout(selected.source_branch)
     selected:set_comments()
     s.set(selected, selected:get_comments(), nil, selected:get_changed_files())
     desc.open(selected, s.get_comments())
   end)
end

function M.cli_test_func()
  for name, value in pairs(reviewer_native) do
      print("plugin funcs")
      print("plugin funcs: ", name..": "..type(value))
  end
  local reviewer = helpers.reviewer()
  local r = reviewer:get_reviews()[1]
  s.set(r, r.comments, r.discussions, r.files)

  print(r.title)
  print(r.description)
  print(r.comments)
  print(r.discussions)
  print("======================")
  r:set_changed_files()
  for _, f in pairs(r:get_changed_files()) do
    print(f.path)
  end
end

return M
