local M = {}

local highlights = require("reviewer-nvim.ui.highlights")

local function buf_name(file_path)
  return "reviewer://target/" .. file_path
end

local function get_or_create_buf(review, file_path)
  local name = buf_name(file_path)

  local existing = vim.fn.bufnr(name)
  if existing ~= -1 and vim.api.nvim_buf_is_loaded(existing) then
    return existing
  end

  -- Buffer exists by name but was unloaded/deleted (e.g. via bd) — wipe it so the name is free
  if existing ~= -1 then
    vim.api.nvim_buf_delete(existing, { force = true })
  end

  -- The native call raises on failure (e.g. git error); surface it as a
  -- notification instead of a stack trace.
  local ok, content, err = pcall(function() return review:fetch_target_file_content(file_path) end)
  if not ok then err = content end
  local is_new = false
  if (err or type(content) ~= "string") and review.base_has_file then
    -- A file the review adds has no base version: that is not an error.
    local okh, has = pcall(function() return review:base_has_file(file_path) end)
    if okh and has == false then
      content, err, is_new = "", nil, true
    end
  end
  if err or type(content) ~= "string" then
    -- mlua raises error objects (userdata), not strings
    err = err and tostring(err) or "no content returned"
    vim.notify("reviewer: " .. err, vim.log.levels.ERROR)
    return nil
  end

  local lines = {}
  for line in (content .. "\n"):gmatch("([^\n]*)\n") do
    table.insert(lines, line)
  end

  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, name)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].filetype = vim.filetype.match({ filename = file_path }) or ""

  if is_new then
    vim.api.nvim_buf_set_extmark(buf, vim.api.nvim_create_namespace("reviewer_nvim_newfile"), 0, 0, {
      virt_lines = { { { M.NEW_FILE_BANNER, "DiagnosticInfo" } } },
      virt_lines_above = true,
    })
  end

  return buf
end

local function open_buf(buf, open_cmd)
  if open_cmd then
    vim.cmd(open_cmd)
  end
  vim.api.nvim_win_set_buf(0, buf)
end

-- Shared implementation: create/reuse the target buffer, apply diff highlights,
-- then open it with the given window command (nil = current window).
local function open_with_diff(review, file_path, open_cmd)
  local buf = get_or_create_buf(review, file_path)
  if not buf then return end
  local diff = review:fetch_file_diff(file_path)
  highlights.apply_target(buf, diff)
  open_buf(buf, open_cmd)
end

local DEL_NS = vim.api.nvim_create_namespace("reviewer_nvim_deleted")
M.NEW_FILE_BANNER = "✚ NEW FILE — it does not exist on the base branch, so there is no base version to show"
M.DELETED_BANNER = "✗ DELETED in this review — showing the file as it was on the base branch"
M.STALE_DELETED_BANNER = "✗ DELETED in this review — but the target branch already deleted it; this branch is behind and needs a rebase"

-- Open a file that the review deletes. The file no longer exists on the source
-- branch, so show its base-branch contents, every line marked as deleted, with
-- a banner above the first line. Uses the branch-to-branch diff so the result
-- does not depend on what is checked out. Returns the diff (or nil on failure).
function M.open_deleted(review, file_path)
  local buf = get_or_create_buf(review, file_path)
  if not buf then return nil end
  local ok, diff = pcall(function() return review:fetch_mr_file_diff(file_path) end)
  if not ok or type(diff) ~= "table" then
    diff = { deleted_lines = {}, old_changed_ranges = {}, hunk_starts = {}, hunk_contexts = {} }
  end
  highlights.apply_target(buf, diff)
  vim.api.nvim_buf_clear_namespace(buf, DEL_NS, 0, -1)
  local banner = M.DELETED_BANNER
  if review.target_has_file then
    local ok_t, has = pcall(function() return review:target_has_file(file_path) end)
    if ok_t and has == false then banner = M.STALE_DELETED_BANNER end
  end
  vim.api.nvim_buf_set_extmark(buf, DEL_NS, 0, 0, {
    virt_lines = { { { banner, "DiagnosticWarn" } } },
    virt_lines_above = true,
  })
  open_buf(buf, nil)
  return diff
end

function M.open(review, file_path)
  open_with_diff(review, file_path, nil)
end

function M.open_vsplit(review, file_path)
  open_with_diff(review, file_path, "vsplit")
end

function M.open_split(review, file_path)
  open_with_diff(review, file_path, "split")
end

function M.open_tab(review, file_path)
  open_with_diff(review, file_path, "tabnew")
end

return M
