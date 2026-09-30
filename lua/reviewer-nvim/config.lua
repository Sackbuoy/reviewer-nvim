local M = {}

M.defaults = {
  enabled   = true,
  picker    = "native", -- "telescope" | "fzf-lua" | "native"
  log_level = "info",
  debug     = false,

  -- Behaviour
  default_split        = "edit",  -- "edit" | "split" | "vsplit" | "tab"
  checkout_on_load     = true,    -- git checkout source branch when a review is loaded
  auto_show_discussion = false,   -- open discussion popup when jumping to a discussion line

  -- Discussion popup window
  popup = {
    max_width  = 80,
    max_height = 20,
    wrap       = true,
    border     = "rounded", -- "none" | "single" | "double" | "rounded" | "solid" | "shadow"
  },

  -- Diff highlight groups
  highlights = {
    addition = "DiffAdd",    -- full-line highlight for added lines
    deletion = "DiffDelete", -- full-line highlight for deleted lines (target-branch view)
    changed  = "DiffText",   -- inline highlight for changed byte ranges
  },

  -- Sign-column / virtual-text indicators
  indicators = {
    show             = true,
    discussion_sign  = "💬",          -- sign column glyph for discussion anchor lines
    discussion_hl    = "DiagnosticInfo",
    deletion_sign    = "▾",           -- sign column glyph for deleted-line positions
    deletion_sign_hl = "DiffDelete",
  },
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  opts = opts or {}
  M.options = vim.tbl_deep_extend("force", M.defaults, opts)
  require("reviewer-nvim.user_commands")
end

return M
