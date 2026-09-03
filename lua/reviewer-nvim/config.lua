local M = {}

M.defaults = {
  enabled = true,
  picker = "telescope",
  log_level = "info",
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  opts = opts or {}
  M.options = vim.tbl_deep_extend("force", M.defaults, opts)
end

return M
