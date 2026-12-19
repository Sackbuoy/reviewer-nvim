local M = {}

local s = require("reviewer-nvim.state")
local desc = require("reviewer-nvim.ui.description")
local target_file = require("reviewer-nvim.ui.target_file")
local highlights = require("reviewer-nvim.ui.highlights")
local indicators = require("reviewer-nvim.ui.indicators")
local config = require("reviewer-nvim.config")
local popup = require("reviewer-nvim.ui.popup")
local viewed = require("reviewer-nvim.viewed")
local viewed_marker = require("reviewer-nvim.ui.viewed_marker")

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

-- Navigation cursors; reset whenever a new review is loaded and kept in sync
-- with whatever file/discussion the user actually opened (by any route).
local nav = { file = 0, discussion = 0 }

-- Branch checked out before the first review was loaded (nil if the plugin
-- never switched branches). :ReviewClose returns to it.
local return_branch = nil

function M.setup(opts)
  config.setup(opts)
  require("reviewer-nvim.keymaps").apply(config.options.keymaps)
end

-- Move the cursor to `line`, clamped to the buffer (a pure deletion at the end
-- of a file reports a line past the last one).
local function goto_line(line)
  local last = vim.api.nvim_buf_line_count(0)
  vim.api.nvim_win_set_cursor(0, { math.max(1, math.min(line, last)), 0 })
end

-- Index of `path` in the review's file list, or nil.
local function file_index(path)
  for i, f in ipairs(s.get_files() or {}) do
    if f.path == path then return i end
  end
  return nil
end

local root_cache = {} -- dir -> git toplevel (or false); avoids a spawn per BufEnter

-- Path of `bufnr` as the review lists it (repo-root relative), or nil for
-- non-file buffers. Tries cwd-relative first, then repo-root-relative so it
-- also works when nvim's cwd is a subdirectory of the repo.
local function buf_path(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" or vim.startswith(name, "reviewer://") then return nil end
  local rel = vim.fn.fnamemodify(name, ":.")
  if file_index(rel) then return rel end
  local dir = vim.fn.fnamemodify(name, ":h")
  local root = root_cache[dir]
  if root == nil then
    local out = vim.fn.systemlist({ "git", "-C", dir, "rev-parse", "--show-toplevel" })
    root = vim.v.shell_error == 0 and out[1] or false
    root_cache[dir] = root
  end
  if root and vim.startswith(name, root .. "/") then
    local from_root = name:sub(#root + 2)
    if file_index(from_root) then return from_root end
  end
  return rel
end

local function refresh_viewed_marker(bufnr, path)
  viewed_marker.apply(bufnr, viewed.is_viewed(path), path)
end

-- Apply diff highlights, discussion indicators and hunk positions to `bufnr`
-- if it holds a file that belongs to the active review. Runs for every buffer
-- entry, so jumping via LSP, quickfix, :edit, etc. is decorated too.
-- Returns true when the buffer was decorated.
function M.decorate_buffer(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local review = s.get_review()
  if not review or not vim.api.nvim_buf_is_valid(bufnr) then return false end
  local path = buf_path(bufnr)
  if not path or not file_index(path) then
    if path then viewed_marker.clear(bufnr) end -- stale marker from a previous review
    return false
  end
  local ok, diff = pcall(function() return review:fetch_file_diff(path) end)
  if not ok or type(diff) ~= "table" then return false end
  highlights.apply(bufnr, diff)
  indicators.apply(bufnr, s.get_discussions() or {}, path)
  s.set_hunk_starts(diff.hunk_starts or {})
  refresh_viewed_marker(bufnr, path)
  return true
end

local function setup_autocmds()
  local group = vim.api.nvim_create_augroup("ReviewerNvimDecorate", { clear = true })
  vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost" }, {
    group = group,
    callback = function(args) M.decorate_buffer(args.buf) end,
  })
end

-- Look up a discussion by file+line.
-- Prefers state-backed discussions so optimistic mutations to .comments are
-- reflected on re-open. Falls back to review:get_discussions_map() for cases
-- where the discussions list hasn't been populated yet (e.g. tests).
local function find_discussion(file, line)
  for _, d in ipairs(s.get_discussions() or {}) do
    if d.path == file and d.line == line then
      return d
    end
  end
  local review = s.get_review()
  if review then
    local d = review:get_discussions_map()[file .. ":" .. tostring(line)]
    if d then return d end
  end
  return nil -- no thread yet: the caller offers to start one
end

-- Maps bufnr -> { discussion, win, review, file, line } for open discussion buffers.
local _reply_state = {}

-- discussion may be nil (no existing discussion → create new one on submit)
local function open_discussion_impl(review, file, line, discussion, opts)
  local raw_lines
  if discussion then
    raw_lines = popup.discussion_lines(discussion)
  else
    raw_lines = { "No discussion on this line.", "Press <CR> to write a comment, <C-s> to submit." }
  end
  local buf = vim.api.nvim_create_buf(false, true) -- unlisted, scratch
  local popup_cfg = config.options.popup
  local display_lines, width, height = popup.compute_size(raw_lines, popup_cfg)

  local win_opts = {
    relative = "cursor",
    row = 1,
    col = 0,
    width = width,
    height = height,
    style = "minimal",
    border = popup_cfg.border,
    zindex = 50
  }

  local win = vim.api.nvim_open_win(buf, true, win_opts)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, display_lines)
  vim.wo[win].wrap = popup_cfg.wrap

  _reply_state[buf] = { discussion = discussion, win = win, review = review, file = file, line = line }
  M._attach_reply_keymaps(buf)
  if opts and opts.reply then M.start_reply() end

  -- q to dismiss explicitly
  vim.keymap.set("n", "q", function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
    _reply_state[buf] = nil
  end, { buffer = buf, noremap = true, silent = true })

  -- also close automatically when focus leaves
  vim.api.nvim_create_autocmd("WinLeave", {
    buffer = buf,
    once = true,
    callback = function()
      if vim.api.nvim_win_is_valid(win) then
        vim.api.nvim_win_close(win, true)
      end
      _reply_state[buf] = nil
    end
  })

  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function() _reply_state[buf] = nil end
  })
end

function M.open_discussion(line, opts)
  with_review_and_file(function (review, file)
    local discussion = find_discussion(file, line)  -- nil → new discussion popup
    open_discussion_impl(review, file, line, discussion, opts)
  end)
end

local function open_discussion_in_split(review, file, line, discussion, split_cmd, opts)
  local raw_lines
  if discussion then
    raw_lines = popup.discussion_lines(discussion)
  else
    raw_lines = { "No discussion on this line.", "Press <CR> to write a comment, <C-s> to submit." }
  end
  local display_lines = popup.compute_size(raw_lines, config.options.popup)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, display_lines)
  vim.cmd(split_cmd)
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)

  _reply_state[buf] = { discussion = discussion, win = win, review = review, file = file, line = line }
  M._attach_reply_keymaps(buf)
  if opts and opts.reply then M.start_reply() end

  vim.keymap.set("n", "q", function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
    _reply_state[buf] = nil
  end, { buffer = buf, noremap = true, silent = true })

  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function() _reply_state[buf] = nil end
  })
end

function M.open_discussion_split(line, opts)
  with_review_and_file(function (review, file)
    open_discussion_in_split(review, file, line, find_discussion(file, line), "split", opts)
  end)
end

function M.open_discussion_vsplit(line, opts)
  with_review_and_file(function (review, file)
    open_discussion_in_split(review, file, line, find_discussion(file, line), "vsplit", opts)
  end)
end

function M.open_review_file(review, file)
  if file.change_type == "DELETED" then
    -- Nothing to edit on the source branch: show the base version, flagged.
    if not target_file.open_deleted(review, file.path) then return end -- error already reported
    s.set_hunk_starts({ 1 })
    nav.file = file_index(file.path) or nav.file
    if config.options.mark_viewed_on_open then viewed.mark(file.path) end
    refresh_viewed_marker(vim.api.nvim_get_current_buf(), file.path)
    return
  end
  vim.cmd("edit " .. file.path)
  local bufnr = vim.api.nvim_get_current_buf()
  local diff = review:fetch_file_diff(file.path)
  highlights.apply(bufnr, diff)
  indicators.apply(bufnr, s.get_discussions() or {}, file.path)
  s.set_hunk_starts(diff.hunk_starts or {})
  nav.file = file_index(file.path) or nav.file
  if config.options.mark_viewed_on_open then viewed.mark(file.path) end
  refresh_viewed_marker(bufnr, file.path)
end

function M.select_review_change()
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

  local changes = {}
  for _, file_obj in ipairs(files) do
    local ok, diff = pcall(function() return r:fetch_mr_file_diff(file_obj.path) end)
    if ok and diff.hunk_starts then
      for i, hunk_line in ipairs(diff.hunk_starts) do
        table.insert(changes, {
          file    = file_obj,
          line    = hunk_line,
          context = diff.hunk_contexts and diff.hunk_contexts[i] or "",
        })
      end
    end
  end

  if #changes == 0 then
    vim.notify("reviewer: no changes found", vim.log.levels.WARN)
    return
  end

  require("reviewer-nvim.pickers").pick(
    changes,
    function(selected)
      M.open_review_file(r, selected.file)
      goto_line(selected.line)
      vim.cmd("normal! zz")
    end,
    function(c)
      local label = c.file.path .. ":" .. tostring(c.line)
      if c.context ~= "" then
        label = label .. "  @ " .. c.context
      end
      return label
    end,
    "Changes"
  )
end

function M.open_review_discussion(review, discussion)
  local diff = review:fetch_file_diff(discussion.path)
  vim.cmd("edit " .. discussion.path)
  for i, d in ipairs(s.get_discussions() or {}) do
    if d == discussion then nav.discussion = i end
  end
  nav.file = file_index(discussion.path) or nav.file
  if config.options.mark_viewed_on_open then viewed.mark(discussion.path) end
  local bufnr = vim.api.nvim_get_current_buf()
  goto_line(discussion.line)
  highlights.apply(bufnr, diff)
  indicators.apply(bufnr, s.get_discussions() or {}, discussion.path)
  if config.options.auto_show_discussion then
    open_discussion_impl(review, discussion.path, discussion.line, discussion)
  end
end

function M.open_review_description(review)
  desc.open(review, s.get_comments())
  local ob = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
  if ob ~= -1 then M._attach_reply_keymaps(ob) end
end

function M.select_review_file()
  local r = s.get_review()
  if r == nil then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end

  require("reviewer-nvim.pickers").pick(
    s.get_files(),
    function (selected) M.open_review_file(r, selected) end,
    M.file_label,
    "Changed files"
  )
end

-- Picker label for a discussion:
-- "path:12  alice: first line of the first comment  (+2 replies)".
function M.discussion_label(d)
  local first = (d.comments or {})[1] or {}
  local body = (first.body or ""):match("^%s*([^\n]*)") or ""
  local label = string.format("%s:%s  %s: %s", d.path or "?", tostring(d.line or "?"), first.author or "?", body)
  local replies = #(d.comments or {}) - 1
  if replies > 0 then
    label = label .. string.format("  (+%d %s)", replies, replies == 1 and "reply" or "replies")
  end
  return label
end

-- Picker/list label for a changed file: "✓ [+12/-3] path".
function M.file_label(f)
  local mark = viewed.is_viewed(f.path) and "✓ " or "  "
  local deleted = f.change_type == "DELETED" and "[deleted] " or ""
  return mark .. deleted .. "[+" .. tostring(f.additions or 0) .. "/-" .. tostring(f.deletions or 0) .. "] " .. f.path
end

function M.select_review_discussion()
  local r = s.get_review()
  if r == nil then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end

  r:set_discussions()
  s.set(r, nil, r:get_discussions(), nil)
  if #(s.get_discussions() or {}) == 0 then
    vim.notify("reviewer: no discussions on this review yet", vim.log.levels.INFO)
    return
  end

  require("reviewer-nvim.pickers").pick(
    s.get_discussions(),
    function (selected) M.open_review_discussion(r, selected) end,
    M.discussion_label,
    "Discussions"
  )
end

-- return a list of open reviews for the current repo (fetched fresh)
function M.list_reviews()
  local reviewer = helpers.reviewer()
  reviewer:set_reviews()
  return reviewer:get_reviews()
end

-- Check out the review's source branch with gh/glab (fetches it first, handles
-- forks). Skipped when already on that branch, so reviewing your own branch
-- never touches local commits. Returns true on success; on failure reports
-- the error and returns false.
function M.checkout_review(review)
  local current = helpers.current_branch()
  if current == review.source_branch then return true end
  helpers.progress(string.format("checking out %s for #%s…", review.source_branch, tostring(review.review_id)))
  local ok, err = pcall(function() review:checkout() end)
  helpers.progress(nil)
  if not ok then
    vim.notify(string.format(
      "reviewer: could not check out %s, so review #%s was not loaded:\n%s",
      review.source_branch, tostring(review.review_id), helpers.clean_error(err)), vim.log.levels.ERROR)
    return false
  end
  vim.cmd("checktime") -- reload open buffers that changed with the branch
  -- Keep the branch the user was on before the *first* review, so switching
  -- between reviews and then closing goes back to where they started.
  return_branch = return_branch or current
  return true
end

-- Forget the review, remove every decoration, close the plugin's buffers
-- and (with return_to_branch) check out the branch you were on before.
function M.close_review()
  local review = s.get_review()
  if not review then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  pcall(vim.api.nvim_del_augroup_by_name, "ReviewerNvimDecorate")
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) then
      if vim.startswith(vim.api.nvim_buf_get_name(buf), "reviewer://") or _reply_state[buf] then
        _reply_state[buf] = nil
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      elseif vim.api.nvim_buf_is_loaded(buf) then
        highlights.clear(buf)
        indicators.clear(buf)
      end
    end
  end
  viewed_marker.clear_all()
  viewed.reset()
  s.clear()
  nav.file, nav.discussion = 0, 0

  local msg = string.format("reviewer: closed #%s", tostring(review.review_id or "?"))
  local back = return_branch
  return_branch = nil
  if back and config.options.return_to_branch and helpers.current_branch() ~= back then
    local res = vim.system({ "git", "checkout", back }, { text = true }):wait()
    if res.code ~= 0 then
      vim.notify(string.format("%s, but could not switch back to %s:\n%s",
        msg, back, vim.trim(res.stderr or "")), vim.log.levels.WARN)
      return
    end
    vim.cmd("checktime")
    msg = msg .. ", back on " .. back
  end
  vim.notify(msg, vim.log.levels.INFO)
end

-- Restore the review's saved viewed files (persist_viewed), or start empty.
function M._restore_viewed(review)
  local key = config.options.persist_viewed and review.get_url and review:get_url()
  if not key or key == "" then
    viewed.reset()
    return
  end
  local head = review.head_sha or ""
  viewed.load(key, head, function (old)
    local res = vim.system({ "git", "diff", "--name-only", old, head }, { text = true }):wait()
    if res.code ~= 0 then return nil end
    local set = {}
    for path in (res.stdout or ""):gmatch("[^\n]+") do set[path] = true end
    return set
  end)
end

function M.load_review(review)
  helpers.progress(string.format("loading #%s %s…", tostring(review.review_id or "?"), review.title or ""))
  -- Best-effort: make sure the diff base reflects the current target branch.
  if review.refresh_base then pcall(function() review:refresh_base() end) end
  local ok, err = pcall(function()
    review:set_comments()
    review:set_discussions()
    review:set_changed_files()
  end)
  helpers.progress(nil)
  if not ok then error(err, 0) end
  s.set(review, review:get_comments(), review:get_discussions(), review:get_changed_files())
  nav.file = 0
  nav.discussion = 0
  M._restore_viewed(review)
  viewed_marker.clear_all()
  setup_autocmds()
end

-- Next position in a list of `n` items from `cur` (0 = nothing opened yet:
-- next starts at the first, prev at the last). nil past either end, so
-- navigation stops there instead of wrapping around.
local function step(cur, delta, n)
  if cur == 0 then return delta > 0 and 1 or n end
  local target = cur + delta
  if target < 1 or target > n then return nil end
  return target
end

local function nav_end_message(what, delta, n)
  vim.notify(string.format("reviewer: that was the %s %s (%d of %d)",
    delta > 0 and "last" or "first", what, delta > 0 and n or 1, n), vim.log.levels.INFO)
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
  local target = step(nav.file, delta, #files)
  if not target then return nav_end_message("file", delta, #files) end
  nav.file = target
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
  local target = step(nav.discussion, delta, #discussions)
  if not target then return nav_end_message("discussion", delta, #discussions) end
  nav.discussion = target
  M.open_review_discussion(r, discussions[nav.discussion])
end

function M.next_file()
  nav_file(1)
end
function M.prev_file()
  nav_file(-1)
end
function M.next_discussion()
  nav_discussion(1)
end
function M.prev_discussion()
  nav_discussion(-1)
end

-- Current file's index in the review file list (nil when not a review file).
local function current_file_index()
  local path = buf_path(vim.api.nvim_get_current_buf())
  return path and file_index(path) or nil
end

-- Open the first change of files[idx] and put the cursor on it.
local function open_file_at_first_change(review, idx)
  local files = s.get_files()
  M.open_review_file(review, files[idx])
  local hunks = s.get_hunk_starts()
  if #hunks > 0 then
    goto_line(hunks[1])
    vim.cmd("normal! zz")
  end
end

-- Next change in this file. At the last one it stops with a message, or, with
-- cross_file_navigation = true, continues into the first change of the next
-- file (stopping, without wrapping, at the end of the review). Outside a review
-- file it opens the next file in the review.
function M.next_change()
  local review = s.get_review()
  if not review then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  local files = s.get_files() or {}
  local idx = current_file_index()
  if idx then
    local cur = vim.api.nvim_win_get_cursor(0)[1]
    for _, h in ipairs(s.get_hunk_starts()) do
      if h > cur then
        goto_line(h)
        vim.cmd("normal! zz")
        return
      end
    end
    if not config.options.cross_file_navigation then
      local msg = #s.get_hunk_starts() == 0 and "no changes in this file"
        or "reached the last change in this file"
      vim.notify("reviewer: " .. msg .. " (:ReviewFileNext for the next file)", vim.log.levels.INFO)
      return
    end
  end
  local start = idx or nav.file
  if start >= #files then
    vim.notify("reviewer: end of review", vim.log.levels.INFO)
    return
  end
  open_file_at_first_change(review, start + 1)
end

-- Mirror of next_change(): previous change, else the last change of the previous file.
function M.prev_change()
  local review = s.get_review()
  if not review then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  local idx = current_file_index()
  if idx then
    local cur = vim.api.nvim_win_get_cursor(0)[1]
    local hunks = s.get_hunk_starts()
    for i = #hunks, 1, -1 do
      if hunks[i] < cur then
        goto_line(hunks[i])
        vim.cmd("normal! zz")
        return
      end
    end
    if not config.options.cross_file_navigation then
      local msg = #hunks == 0 and "no changes in this file"
        or "reached the first change in this file"
      vim.notify("reviewer: " .. msg .. " (:ReviewFilePrev for the previous file)", vim.log.levels.INFO)
      return
    end
  end
  local start = idx or nav.file
  if start <= 1 then
    vim.notify("reviewer: start of review", vim.log.levels.INFO)
    return
  end
  M.open_review_file(review, s.get_files()[start - 1])
  local hunks = s.get_hunk_starts()
  if #hunks > 0 then
    goto_line(hunks[#hunks])
    vim.cmd("normal! zz")
  end
end

-- Toggle the viewed flag on the current file (or `path` if given).
function M.toggle_viewed(path)
  if not s.get_review() then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  if not path then
    local name = vim.api.nvim_buf_get_name(0)
    path = name:match("^reviewer://target/(.+)$") or buf_path(vim.api.nvim_get_current_buf())
  end
  if not path or not file_index(path) then
    vim.notify("reviewer: current buffer is not a file in this review", vim.log.levels.WARN)
    return
  end
  local now = viewed.toggle(path)
  refresh_viewed_marker(vim.api.nvim_get_current_buf(), path)
  local files = s.get_files()
  vim.notify(string.format("reviewer: %s %s (%d/%d viewed)",
    path, now and "marked viewed" or "marked unviewed", viewed.count(files), #files))
end

-- Jump to the next file that has not been viewed yet.
function M.next_unviewed_file()
  local review = s.get_review()
  if not review then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  local files = s.get_files() or {}
  local idx = viewed.next_unviewed(files, current_file_index() or nav.file)
  if not idx then
    vim.notify("reviewer: all files viewed ✓", vim.log.levels.INFO)
    return
  end
  open_file_at_first_change(review, idx)
end

-- Short status string for statuslines: "#42 3/10 viewed 💬 4". Empty when no review.
function M.statusline()
  local review = s.get_review()
  if not review then return "" end
  local files = s.get_files() or {}
  local parts = { "#" .. tostring(review.review_id or "?") }
  table.insert(parts, string.format("%d/%d viewed", viewed.count(files), #files))
  local cur = buf_path(vim.api.nvim_get_current_buf())
  if cur and file_index(cur) then
    table.insert(parts, viewed.is_viewed(cur) and "✓" or "○")
  end
  local nd = #(s.get_discussions() or {})
  if nd > 0 then table.insert(parts, "💬 " .. nd) end
  return table.concat(parts, " ")
end

-- Open the discussion on the cursor line (or a new one) and start typing a
-- reply. `layout` "split" / "vsplit" opens it in a split instead of a popup.
function M.comment(layout)
  local line = vim.api.nvim_win_get_cursor(0)[1]
  if layout == "vsplit" then
    M.open_discussion_vsplit(line, { reply = true })
  elseif layout == "split" then
    M.open_discussion_split(line, { reply = true })
  else
    M.open_discussion(line, { reply = true })
  end
end

-- Add an empty "> " reply line at the end of the current reviewer buffer and
-- enter insert mode on it.
function M.start_reply()
  local buf = vim.api.nvim_get_current_buf()
  local last = vim.api.nvim_buf_line_count(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, last - 1, last, false)
  local at = last
  if lines[1] and lines[1] ~= "" and not vim.startswith(lines[1], "> ") then
    vim.api.nvim_buf_set_lines(buf, last, last, false, { "> " })
    at = last + 1
  elseif lines[1] == "" then
    vim.api.nvim_buf_set_lines(buf, last - 1, last, false, { "> " })
  end
  vim.api.nvim_win_set_cursor(0, { at, 2 })
  vim.cmd("startinsert!")
end

-- Buffer-local keys for buffers where replies are typed.
function M._attach_reply_keymaps(buf)
  local o = { buffer = buf, silent = true }
  vim.keymap.set("n", "<CR>", M.start_reply, vim.tbl_extend("force", o, { desc = "reviewer: reply" }))
  vim.keymap.set({ "n", "i" }, "<C-s>", function()
    vim.cmd("stopinsert")
    M.submit()
  end, vim.tbl_extend("force", o, { desc = "reviewer: submit" }))
end

function M.submit()
  local bufnr = vim.api.nvim_get_current_buf()
  local review = s.get_review()
  if not review then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end

  -- Collect all lines starting with "> "
  local all_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local reply_lines = {}
  local reply_indices = {} -- 0-indexed row numbers
  for i, line in ipairs(all_lines) do
    if vim.startswith(line, "> ") and vim.trim(line:sub(3)) ~= "" then
      table.insert(reply_lines, line:sub(3))
      table.insert(reply_indices, i - 1)
    end
  end

  if #reply_lines == 0 then
    vim.notify("reviewer: nothing to submit (write your text on a line starting with '> ')", vim.log.levels.WARN)
    return
  end

  local body = table.concat(reply_lines, "\n")

  local reply_entry = _reply_state[bufnr]
  if reply_entry then
    local author = vim.fn.systemlist("git config user.name")[1] or "You"

    if reply_entry.discussion then
      -- Reply to an existing discussion
      local ok, err = pcall(function()
        review:reply_to_discussion(reply_entry.discussion.discussion_id, body)
      end)
      if not ok then
        vim.notify("reviewer: failed to submit reply: " .. tostring(err), vim.log.levels.ERROR)
        return
      end
      table.insert(reply_entry.discussion.comments, { author = author, body = body })
      local file_buf = vim.fn.bufnr(reply_entry.file)
      if file_buf ~= -1 then
        indicators.apply(file_buf, s.get_discussions() or {}, reply_entry.file)
      end
      vim.notify("reviewer: reply submitted", vim.log.levels.INFO)
    else
      -- No existing discussion: create a new one on this line
      local ok, new_id = pcall(function()
        return review:create_discussion(reply_entry.file, reply_entry.line, body)
      end)
      if not ok then
        vim.notify("reviewer: failed to create discussion: " .. tostring(new_id), vim.log.levels.ERROR)
        return
      end
      local new_disc = {
        path          = reply_entry.file,
        line          = reply_entry.line,
        discussion_id = new_id,
        comments      = { { author = author, body = body } },
      }
      local discussions = s.get_discussions()
      if discussions then table.insert(discussions, new_disc) end
      local file_buf = vim.fn.bufnr(reply_entry.file)
      if file_buf ~= -1 and discussions then
        indicators.apply(file_buf, discussions, reply_entry.file)
      end
      vim.notify("reviewer: discussion created", vim.log.levels.INFO)
    end

    local win = reply_entry.win
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
    _reply_state[bufnr] = nil

  elseif vim.fn.bufnr(desc.OVERVIEW_BUFFER) == bufnr then
    -- Determine target by finding which separator context immediately precedes
    -- the first "> " line. discussion_id is set on GitLab comments; nil means
    -- the trailing "new comment" zone (or GitHub which has no thread replies).
    local target_discussion_id = nil
    if #reply_indices > 0 then
      local first_row = reply_indices[1] + 1  -- 0-indexed → 1-indexed
      for _, ctx in ipairs(desc.separator_contexts) do
        if ctx.sep_line <= first_row then
          target_discussion_id = ctx.discussion_id
        end
      end
    end

    local ok, err
    if target_discussion_id then
      ok, err = pcall(function() review:reply_to_discussion(target_discussion_id, body) end)
    else
      ok, err = pcall(function() review:add_comment(body) end)
    end
    if not ok then
      vim.notify("reviewer: failed to submit: " .. tostring(err), vim.log.levels.ERROR)
      return
    end

    -- Remove the "> " lines (reverse order to keep indices valid)
    for i = #reply_indices, 1, -1 do
      vim.api.nvim_buf_set_lines(bufnr, reply_indices[i], reply_indices[i] + 1, false, {})
    end
    -- Optimistically append the new comment / reply
    local author = vim.fn.systemlist("git config user.name")[1] or "You"
    local new_lines = { "", author .. ":" }
    for _, l in ipairs(reply_lines) do
      table.insert(new_lines, "| " .. l)
    end
    local line_count = vim.api.nvim_buf_line_count(bufnr)
    vim.api.nvim_buf_set_lines(bufnr, line_count, -1, false, new_lines)
    vim.notify("reviewer: comment submitted", vim.log.levels.INFO)

  else
    vim.notify("reviewer: not in a reviewer buffer", vim.log.levels.WARN)
  end
end

function M.approve()
  local review = s.get_review()
  if not review then
    vim.notify("reviewer: no active review", vim.log.levels.WARN)
    return
  end
  if config.options.confirm_approve then
    local prompt = string.format("Approve #%s \"%s\"?", tostring(review.review_id), review.title or "")
    if vim.fn.confirm(prompt, "&Approve\n&Cancel", 2) ~= 1 then
      vim.notify("reviewer: not approved", vim.log.levels.INFO)
      return
    end
  end
  local ok, err = pcall(function()
    review:approve()
  end)
  if not ok then
    vim.notify("reviewer: " .. helpers.clean_error(err), vim.log.levels.ERROR)
    return
  end
  vim.notify("reviewer: approved ✓", vim.log.levels.INFO)
end

-- Open configured picker to select a review
function M.select_review()
  helpers.progress("fetching open reviews…")
  local ok, reviews = pcall(M.list_reviews)
  helpers.progress(nil)
  if not ok then error(reviews, 0) end
  if #reviews == 0 then
    vim.notify("reviewer: no open reviews for this repository", vim.log.levels.INFO)
    return
  end

  require("reviewer-nvim.pickers").pick(
    reviews,
    function(selected)
      if config.options.checkout_on_load and not M.checkout_review(selected) then return end
      M.load_review(selected)
      M.open_review_description(selected)
    end,
    function(r)
      local id     = r.review_id and ("#" .. tostring(r.review_id)) or ""
      local author = (r.author and r.author ~= "") and ("  " .. r.author) or ""
      local ok, st = pcall(function() return r:get_state() end)
      local state  = (ok and st and st ~= "") and ("  [" .. st .. "]") or ""
      return id .. author .. "  " .. r.title .. state
    end,
    "Reviews"
  )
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
    for name, value in pairs(helpers.native()) do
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
