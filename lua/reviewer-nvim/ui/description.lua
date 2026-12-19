local M = {}

M.OVERVIEW_BUFFER = "reviewer://overview"

local NS = vim.api.nvim_create_namespace("reviewer_nvim_overview")

local SEP        = string.rep("\u{2500}", 60)  -- ─── comment separators
local HEADER_SEP = string.rep("\u{2550}", 60)  -- ═══ header / body divider

-- Populated by open(); each entry: { sep_line = n, discussion_id = string|nil }
-- A "> " line belongs to the discussion whose separator most recently precedes it.
-- discussion_id is nil for the trailing separator (= new top-level comment).
M.separator_contexts = {}

local function split_lines(str)
  local result = {}
  for line in (str .. "\n"):gmatch("([^\n]*)\n") do
    table.insert(result, line)
  end
  return result
end

local function append(lines, str)
  for _, line in ipairs(split_lines(str)) do
    table.insert(lines, line)
  end
end

-- Map an approval status string to a (display_text, highlight_group) pair.
local function status_display(status)
  if status == "APPROVED" then
    return "✓ Approved", "DiagnosticOk"
  elseif status == "CHANGES_REQUESTED" then
    return "✗ Changes requested", "DiagnosticError"
  elseif status == "REVIEW_REQUIRED" then
    return "○ Review required", "DiagnosticWarn"
  else
    -- UNAPPROVED, empty string, unknown GitHub values, etc.
    return "○ Awaiting approval", "DiagnosticWarn"
  end
end

function M.open(review, comments)
  -- Reuse the overview buffer if it exists so loading a different review
  -- replaces the content instead of silently showing the previous review.
  local buf = vim.fn.bufnr(M.OVERVIEW_BUFFER)
  if buf ~= -1 and not vim.api.nvim_buf_is_loaded(buf) then
    vim.api.nvim_buf_delete(buf, { force = true })
    buf = -1
  end
  if buf == -1 then
    buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_name(buf, M.OVERVIEW_BUFFER)
  else
    vim.api.nvim_buf_clear_namespace(buf, -1, 0, -1)
  end

  local lines    = {}
  -- { line = 0-indexed row, group = hl group, col_start, col_end (-1 = EOL) }
  local hl_specs = {}

  -- ── Header ──────────────────────────────────────────────────────────────

  -- Line 0: review title
  table.insert(lines, review.title)
  table.insert(hl_specs, { line = 0, group = "Title", col_start = 0, col_end = -1 })

  -- Line 1: #id · author · source → target
  local meta_parts = {}
  if review.review_id then
    table.insert(meta_parts, "#" .. tostring(review.review_id))
  end
  if review.author and review.author ~= "" then
    table.insert(meta_parts, review.author)
  end
  if review.source_branch and review.target_branch then
    table.insert(meta_parts, review.source_branch .. " → " .. review.target_branch)
  elseif review.source_branch then
    table.insert(meta_parts, review.source_branch)
  end
  table.insert(lines, table.concat(meta_parts, "  ·  "))
  table.insert(hl_specs, { line = 1, group = "Comment", col_start = 0, col_end = -1 })

  -- Line 2: approval status (fetched live; silently omitted on error)
  local ok, raw_status = pcall(function() return review:fetch_approval_status() end)
  if ok and raw_status ~= nil then
    local status_text, status_hl = status_display(raw_status)
    table.insert(lines, status_text)
    table.insert(hl_specs, { line = 2, group = status_hl, col_start = 0, col_end = -1 })
  end

  -- Divider + blank line between header and description body
  table.insert(lines, HEADER_SEP)
  table.insert(lines, "")

  -- ── Description ─────────────────────────────────────────────────────────
  append(lines, review.description)
  table.insert(lines, "")
  table.insert(lines, "Comments:")

  -- ── Comments ────────────────────────────────────────────────────────────
  M.separator_contexts = {}

  for _, c in ipairs(comments) do
    table.insert(lines, SEP)
    table.insert(M.separator_contexts, {
      sep_line      = #lines,
      discussion_id = c.discussion_id,
    })
    table.insert(lines, c.author .. ":")
    for _, part in ipairs(split_lines(c.body)) do
      table.insert(lines, "| " .. part)
    end
  end

  -- Trailing separator: a "> " here becomes a new top-level comment.
  table.insert(lines, SEP)
  table.insert(M.separator_contexts, { sep_line = #lines, discussion_id = nil })

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = true

  for _, hl in ipairs(hl_specs) do
    if hl.col_end == -1 then
      vim.api.nvim_buf_set_extmark(buf, NS, hl.line, hl.col_start,
        { end_row = hl.line + 1, end_col = 0, hl_group = hl.group, strict = false })
    else
      vim.api.nvim_buf_set_extmark(buf, NS, hl.line, hl.col_start,
        { end_col = hl.col_end, hl_group = hl.group })
    end
  end

  vim.api.nvim_win_set_buf(0, buf)
end

return M
