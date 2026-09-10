local M = {}

local overview_buffer = "reviewer://overview"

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

function M.open(review, comments)
  local bufnr = vim.fn.bufnr(overview_buffer)
  if bufnr ~= -1 then
    return
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, overview_buffer)

  local lines = { review.title, "" }

  append(lines, review.description)
  table.insert(lines, "")
  table.insert(lines, "Comments:")
  table.insert(lines, "-----------------------------------------------------------")

  for _, c in ipairs(comments) do
    table.insert(lines, c.author .. ":")
    append(lines, "| "..c.body)
    table.insert(lines, "")
  end

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_win_set_buf(0, buf)
end

return M
