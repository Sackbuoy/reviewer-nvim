local M = {}

local overview_buffer = "reviewer://overview"

function M.open(review, comments)
  local bufnr = vim.fn.bufnr(overview_buffer)
  if bufnr ~= -1 then
    return
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, overview_buffer)

  local lines = {
    review.title,
    "",
    review.description,
    "",
    "Comments:",
    "-----------------------------------------------------------",
  }

  for _, c in ipairs(comments) do
    table.insert(lines, c.author..":")
    table.insert(lines, "  "..c.body)
    table.insert(lines, "")
  end

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_win_set_buf(0, buf)
end

return M
