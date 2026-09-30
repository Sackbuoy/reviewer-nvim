local M = {}

local NS     = vim.api.nvim_create_namespace("reviewer_nvim_discussions")
local HL     = require("reviewer-nvim.config").HL
local config = require("reviewer-nvim.config")

-- Apply discussion indicators to a buffer for a given file path.
--
-- discussions : list of discussion objects (from state.get_discussions())
-- file_path   : only discussions whose .path matches this are rendered
--
-- Each discussion gets:
--   • a sign-column glyph (💬) on the anchor line (.line)
--   • end-of-line virtual text showing the comment count
function M.apply(bufnr, discussions, file_path)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)

  local ind = config.options.indicators
  if not ind.show then return end

  local line_count = vim.api.nvim_buf_line_count(bufnr)

  for _, d in ipairs(discussions) do
    if d.path == file_path then
      -- d.line is 1-indexed; extmarks use 0-indexed rows
      local row = d.line - 1
      if row >= 0 and row < line_count then
        local n = #d.comments
        local label = n == 1 and "1 comment" or (n .. " comments")
        vim.api.nvim_buf_set_extmark(bufnr, NS, row, 0, {
          sign_text     = ind.discussion_sign,
          sign_hl_group = HL.discussion,
          virt_text     = { { "  " .. label, HL.discussion } },
          virt_text_pos = "eol",
          priority      = 150,
        })
      end
    end
  end
end

function M.clear(bufnr)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
end

return M
