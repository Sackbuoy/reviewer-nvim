local M = {}

local reviewer_native = require('libreviewer_native')
local s = require("reviewer-nvim.state")
local desc = require("reviewer-nvim.ui.description")
local target_file = require("reviewer-nvim.ui.target_file")
local highlights = require("reviewer-nvim.ui.highlights")
local indicators = require("reviewer-nvim.ui.indicators")
local config = require("reviewer-nvim.config")

local function current_file()
  local path = vim.fn.expand("%:.")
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
  config.setup(opts)
end

-- Build the display lines for a discussion (shared between sizing and rendering)
local function discussion_lines(discussion)
  local lines = {}
  for _, c in ipairs(discussion.comments) do
    table.insert(lines, c.author .. ":")
    table.insert(lines, "| " .. c.body)
  end
  return lines
end

-- Wrap a single line at `width` columns, returning a list of sub-lines
local function wrap_line(line, width)
  if #line <= width then return { line } end
  local result = {}
  local i = 1
  while i <= #line do
    table.insert(result, line:sub(i, i + width - 1))
    i = i + width
  end
  return result
end

-- Given raw lines and config, return the wrapped lines + (width, height) for the window.
-- When wrap=false the window is just wide enough for the longest line (capped at max_width).
local function compute_size(raw_lines, popup_cfg)
  local max_w  = popup_cfg.max_width
  local max_h  = popup_cfg.max_height
  local do_wrap = popup_cfg.wrap

  -- Natural width = longest raw line, capped at max_width
  local natural_w = 1
  for _, l in ipairs(raw_lines) do
    if #l > natural_w then natural_w = #l end
  end
  local width = math.min(natural_w, max_w)

  local display_lines = {}
  for _, l in ipairs(raw_lines) do
    if do_wrap and #l > width then
      for _, sub in ipairs(wrap_line(l, width)) do
        table.insert(display_lines, sub)
      end
    else
      table.insert(display_lines, l)
    end
  end

  local height = math.min(#display_lines, max_h)
  return display_lines, width, height
end

local function open_discussion_impl(review, file, line)
  local buf = vim.api.nvim_create_buf(false, true) -- unlisted, scratch

  local discussions_map = review:get_discussions_map()
  local discussion = discussions_map[file .. ":" .. tostring(line)]
  if discussion == nil then
    vim.notify("reviewer: no discussion found for " .. file .. ":" .. tostring(line), vim.log.levels.WARN)
    return
  end

  local popup_cfg = config.options.popup
  local raw_lines = discussion_lines(discussion)
  local display_lines, width, height = compute_size(raw_lines, popup_cfg)

  local win_opts = {
    relative = "cursor",
    row = 1,
    col = 0,
    width = width,
    height = height,
    style = "minimal",
    border = "rounded",
    zindex = 50,
  }

  local win = vim.api.nvim_open_win(buf, true, win_opts)

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, display_lines)

  -- Wrap display if enabled (lets Neovim handle long remainder lines too)
  vim.wo[win].wrap = popup_cfg.wrap

  -- Close the float automatically when focus leaves it
  vim.api.nvim_create_autocmd("WinLeave", {
    buffer = buf,
    once = true,
    callback = function()
      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
    end,
  })
end

function M.open_discussion(line)
  with_review_and_file(function (review, file)
    open_discussion_impl(review, file, line)
  end)
end

function M.open_review_file(review, file)
  local diff = review:fetch_file_diff(file.path)
  vim.cmd("edit " .. file.path)
  local bufnr = vim.api.nvim_get_current_buf()
  highlights.apply(bufnr, diff)
  indicators.apply(bufnr, s.get_discussions() or {}, file.path)
end

function M.open_review_discussion(review, discussion)
  local diff = review:fetch_file_diff(discussion.path)
  vim.cmd("edit " .. discussion.path)
  local bufnr = vim.api.nvim_get_current_buf()
  vim.api.nvim_win_set_cursor(0, { discussion.line, 0 })
  highlights.apply(bufnr, diff)
  indicators.apply(bufnr, s.get_discussions() or {}, discussion.path)
end

function M.open_review_description(review)
  print("selected: " .. review.title)
  helpers.git_checkout(review.source_branch)
  desc.open(review, s.get_comments())
end

function M.select_review_file()
  local r = s.get_review()
  if r == nil then
    print("no active review")
    return
  end

  require("reviewer-nvim.pickers").pick(
    s.get_files(),
    function (selected)
      print("selected: " .. selected.path)
      M.open_review_file(r, selected)
    end,
    function (f)
      local added = "0"
      local deleted = "0"
      if f.additions ~= nil then added = tostring(f.additions) end
      if f.deleted ~= nil then deleted = tostring(f.deletions) end
      return "[+" .. added .. "/-" .. deleted .. "]" .. " " .. f.path
    end
  )
end

function M.select_review_discussion()
  local r = s.get_review()
  if r == nil then
    print("no active review")
    return
  end

  r:set_discussions()
  s.set(r, nil, r:get_discussions(), nil)

  require("reviewer-nvim.pickers").pick(
    s.get_discussions(),
    function (selected)
      print("selected: " .. selected.path)
      M.open_review_discussion(r, selected)
    end,
    function (d)
      return d.path .. ": " .. d.comments[1].body
    end
  )
end

-- return a list of reviews for the current repo
function M.list_reviews()
  local reviewer = helpers.reviewer()
  return reviewer:get_reviews()
end

-- Navigation cursors; reset whenever a new review is loaded
local nav = { file = 0, discussion = 0 }

-- HERE: modularizing
function M.load_review(review)
  review:set_comments()
  review:set_discussions()
  review:set_changed_files()
  s.set(review, review:get_comments(), review:get_discussions(), review:get_changed_files())
  nav.file = 0
  nav.discussion = 0
end

local function nav_file(delta)
  local r = s.get_review()
  if not r then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  local files = s.get_files()
  if not files or #files == 0 then
    vim.notify("reviewer: no files in review", vim.log.levels.WARN)
    return
  end
  nav.file = ((nav.file - 1 + delta) % #files) + 1
  M.open_review_file(r, files[nav.file])
end

local function nav_discussion(delta)
  local r = s.get_review()
  if not r then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  local discussions = s.get_discussions()
  if not discussions or #discussions == 0 then
    vim.notify("reviewer: no discussions in review", vim.log.levels.WARN)
    return
  end
  nav.discussion = ((nav.discussion - 1 + delta) % #discussions) + 1
  M.open_review_discussion(r, discussions[nav.discussion])
end

function M.next_file()       nav_file(1)        end
function M.prev_file()       nav_file(-1)       end
function M.next_discussion() nav_discussion(1)  end
function M.prev_discussion() nav_discussion(-1) end

-- Open configured picker to select a review
function M.select_review()
  local reviewer = helpers.reviewer()
  local reviews = reviewer:get_reviews()

  require("reviewer-nvim.pickers").pick(reviews, function (selected)
    M.load_review(selected)
    M.open_review_description(selected)
  end)
end

function M.open_file_on_target_branch()
  with_review_and_file(function (review, path)
    target_file.open(review, path)
  end)
end

function M.open_target_file_vsplit()
  with_review_and_file(function (review, path)
    target_file.open_vsplit(review, path)
  end)
end

function M.open_target_file_split()
  with_review_and_file(function (review, path)
    target_file.open_split(review, path)
  end)
end

function M.open_target_file_tab()
  with_review_and_file(function (review, path)
    target_file.open_tab(review, path)
  end)
end

if config.options.debug == true then
  function M.cli_test_func()
    for name, value in pairs(reviewer_native) do
      print("plugin funcs")
      print("plugin funcs: ", name .. ": " .. type(value))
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
end

return M
