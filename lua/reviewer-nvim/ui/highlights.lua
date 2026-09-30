local M = {}

local NS = vim.api.nvim_create_namespace("reviewer_nvim_diff")
local config = require("reviewer-nvim.config")

-- Apply diff highlights and deletion indicators to a buffer.
--
-- diff: table returned by review:fetch_file_diff(path)
--   diff.added_lines    – pure additions: full line DiffAdd highlight
--   diff.deleted_at     – deletion indicators: sign on the line before the gap
--   diff.changed_ranges – modifications: inline extmark over changed bytes only
function M.apply(bufnr, diff)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)

  local hl  = config.options.highlights
  local ind = config.options.indicators

  for _, line in ipairs(diff.added_lines) do
    vim.api.nvim_buf_add_highlight(bufnr, NS, hl.addition, line - 1, 0, -1)
  end

  for _, line in ipairs(diff.deleted_at) do
    -- del_indicator_line from Rust is the first new-file line AFTER the gap,
    -- so subtract 2 (not 1) to land on the line before the gap.
    -- Clamped to 0 for top-of-file deletions.
    local row = math.max(0, line - 2)
    vim.api.nvim_buf_set_extmark(bufnr, NS, row, 0, {
      sign_text     = ind.deletion_sign,
      sign_hl_group = ind.deletion_sign_hl,
    })
  end

  for _, change in ipairs(diff.changed_ranges) do
    -- Use set_extmark with end_col instead of add_highlight: extmarks are
    -- strictly column-bounded and won't bleed to the full line even if the
    -- highlight group has a line-level background (e.g. DiffText → DiffChange).
    vim.api.nvim_buf_set_extmark(bufnr, NS, change.line - 1, change.col_start, {
      end_col  = change.col_end,
      hl_group = hl.changed,
      priority = 200,
    })
  end
end

-- Apply target-branch (base file) highlights to a buffer.
--
-- diff.deleted_lines      – purely deleted lines: full-line DiffDelete (red)
-- diff.old_changed_ranges – modified lines: inline DiffText (yellow) over the
--                           byte range that changed, using old-file coordinates
function M.apply_target(bufnr, diff)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)

  local hl = config.options.highlights

  for _, line in ipairs(diff.deleted_lines) do
    vim.api.nvim_buf_add_highlight(bufnr, NS, hl.deletion, line - 1, 0, -1)
  end

  for _, change in ipairs(diff.old_changed_ranges) do
    vim.api.nvim_buf_set_extmark(bufnr, NS, change.line - 1, change.col_start, {
      end_col  = change.col_end,
      hl_group = hl.changed,
      priority = 200,
    })
  end
end

function M.clear(bufnr)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
end

return M
