local M = {}

M.defaults = {
  enabled = true,
  picker = "native", -- or telescope or fzf-lua
  log_level = "info",
  popup = {
    max_width  = 80,  -- max columns before wrapping
    max_height = 20, -- max rows before the window is capped
    wrap       = true      -- wrap long comment lines
  }
  -- TODO: configuration values
  -- diff colors/highlights
  -- discussion line indicators
  -- popup window colors
  -- auto show discussion on jump
  -- auto show target file content on jump
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  opts = opts or {}
  M.options = vim.tbl_deep_extend("force", M.defaults, opts)
  require("reviewer-nvim.user_commands")
end

return M
