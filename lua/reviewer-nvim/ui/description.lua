local M = {}

M.OVERVIEW_BUFFER = "reviewer://overview"

local SEP = string.rep("\u{2500}", 60)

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

function M.open(review, comments)
  local bufnr = vim.fn.bufnr(M.OVERVIEW_BUFFER)
  if bufnr ~= -1 then
    return
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, M.OVERVIEW_BUFFER)

  local lines = { review.title, "" }
  append(lines, review.description)
  table.insert(lines, "")
  table.insert(lines, "Comments:")

  M.separator_contexts = {}

  for _, c in ipairs(comments) do
    table.insert(lines, SEP)
    -- Record: a "> " placed after this separator belongs to this comment's discussion.
    table.insert(M.separator_contexts, {
      sep_line     = #lines,
      discussion_id = c.discussion_id,  -- nil for GitHub; string for GitLab
    })
    table.insert(lines, c.author .. ":")
    for _, part in ipairs(split_lines(c.body)) do
      table.insert(lines, "| " .. part)
    end
  end

  -- Trailing separator: "> " here means a brand-new top-level comment.
  table.insert(lines, SEP)
  table.insert(M.separator_contexts, { sep_line = #lines, discussion_id = nil })

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = true
  vim.api.nvim_win_set_buf(0, buf)
end

return M
