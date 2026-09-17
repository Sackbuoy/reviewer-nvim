local M = {}

M.defaults = {
  enabled = true,
  picker = "native", -- or telescope or fzf-lua
  log_level = "info",
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  opts = opts or {}
  M.options = vim.tbl_deep_extend("force", M.defaults, opts)
  require("reviewer-nvim.user_commands")
end

return M
