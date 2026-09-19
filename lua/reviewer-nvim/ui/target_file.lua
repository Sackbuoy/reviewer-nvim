local M = {}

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

  local content, err = review:fetch_target_file_content(file_path)
  if err then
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

  return buf
end

local function open_buf(buf, open_cmd)
  if open_cmd then
    vim.cmd(open_cmd)
  end
  vim.api.nvim_win_set_buf(0, buf)
end

-- Open the target-branch version of file_path in the current window
function M.open(review, file_path)
  local buf = get_or_create_buf(review, file_path)
  if buf then open_buf(buf) end
end

-- Open in a vertical split
function M.open_vsplit(review, file_path)
  local buf = get_or_create_buf(review, file_path)
  if buf then open_buf(buf, "vsplit") end
end

-- Open in a horizontal split
function M.open_split(review, file_path)
  local buf = get_or_create_buf(review, file_path)
  if buf then open_buf(buf, "split") end
end

-- Open in a new tab
function M.open_tab(review, file_path)
  local buf = get_or_create_buf(review, file_path)
  if buf then open_buf(buf, "tabnew") end
end

return M
