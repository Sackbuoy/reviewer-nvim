-- Shows whether the file in a buffer has been viewed, as end-of-line virtual
-- text on the first line, so the state is visible without any statusline setup.
local M = {}

local NS = vim.api.nvim_create_namespace("reviewer_nvim_viewed")

function M.apply(bufnr, is_viewed)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
  if vim.api.nvim_buf_line_count(bufnr) == 0 then return end
  local text, group
  if is_viewed then
    text, group = "  ✓ viewed", "DiagnosticOk"
  else
    text, group = "  ○ not viewed", "DiagnosticWarn"
  end
  vim.api.nvim_buf_set_extmark(bufnr, NS, 0, 0, {
    virt_text = { { text, group } },
    virt_text_pos = "eol",
    priority = 100,
  })
end

function M.clear(bufnr)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
end

return M
