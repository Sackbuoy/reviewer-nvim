local M = {}

local NS = vim.api.nvim_create_namespace("reviewer_nvim_diff")

function M.apply(bufnr, diff)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)

  for _, line in ipairs(diff.added_lines) do
    vim.api.nvim_buf_add_highlight(bufnr, NS, "DiffAdd", line - 1, 0, -1)
  end

  for _, line in ipairs(diff.deleted_at) do
    -- Clamp to line 0 for top-of-file deletions (line == 1 → row 0)
    local row = math.max(0, line - 1)
    vim.api.nvim_buf_set_extmark(bufnr, NS, row, 0, {
      sign_text = "▾",
      sign_hl_group = "DiffDelete",
    })
  end
end

function M.clear(bufnr)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
end

return M
