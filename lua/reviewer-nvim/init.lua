local M = {}

local reviewer_native = require('libreviewer_native')
local s = require("reviewer-nvim.state")
local desc = require("reviewer-nvim.ui.description")
local target_file = require("reviewer-nvim.ui.target_file")

local function current_file()
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" or vim.startswith(path, "reviewer://") then
    vim.notify("reviewer: current buffer is not a file", vim.log.levels.WARN)
    return nil
  end
  return path
end

local function with_review_and_file(fn)
  local review = s.get_review()
  if not review then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  local path = current_file()
  if path then fn(review, path) end
end
local helpers = require("reviewer-nvim.helpers")

function M.setup(opts)
  require("reviewer-nvim.config").setup(opts)
end

function M.open_review_file(review, file)
  local diff = review:fetch_file_diff(file.path)
  vim.cmd("edit " .. file.path)
  local bufnr = vim.api.nvim_get_current_buf()
  require("reviewer-nvim.ui.highlights").apply(bufnr, diff)
end

function M.open_review_discussion(review, discussion)
  local diff = review:fetch_file_diff(discussion.path)
  vim.cmd("edit " .. discussion.path)
  local bufnr = vim.api.nvim_get_current_buf()
  vim.api.nvim_win_set_cursor(0, {discussion.line, 0})
  require("reviewer-nvim.ui.highlights").apply(bufnr, diff)
end

function M.open_review_description(review)
  print("selected: " .. review.title)
  helpers.git_checkout(review.source_branch)
  review:set_comments()
  s.set(review, review:get_comments(), nil, review:get_changed_files())
  desc.open(review, s.get_comments())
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
    M.open_review_file(r, selected)
  end, function(f)
    local added = "0"
    local deleted = "0"
    if f.additions ~= nil then added = tostring(f.additions) end
    if f.deleted ~= nil then deleted = tostring(f.additions) end
    return "[+"..added.."/-"..deleted.."]".." "..f.path end)
end

function M.select_review_discussion()
  local r = s.get_review()
  if r == nil then
    print("no active review")
    return
  end

  r:set_discussions()
  s.set(r, nil, r:get_discussions(), nil)

  require("reviewer-nvim.pickers").pick(s.get_discussions(), function(selected)
    print("selected: " .. selected.path)
      M.open_review_discussion(r, selected)
  end, function(d)
    return d.path..": "..d.comments[1].body end)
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
    M.open_review_description(selected)
  end)
end

function M.open_target_file()
  with_review_and_file(function(review, path)
    target_file.open(review, path)
  end)
end

function M.open_target_file_vsplit()
  with_review_and_file(function(review, path)
    target_file.open_vsplit(review, path)
  end)
end

function M.open_target_file_split()
  with_review_and_file(function(review, path)
    target_file.open_split(review, path)
  end)
end

function M.open_target_file_tab()
  with_review_and_file(function(review, path)
    target_file.open_tab(review, path)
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
