local M = {}

-- Plugin-owned highlight group names. Fixed constants — the user configures
-- what they look like, not what they're called.
M.HL = {
  addition       = "ReviewerNvimAddition",
  deletion       = "ReviewerNvimDeletion",
  changed        = "ReviewerNvimChanged",
  deletion_sign  = "ReviewerNvimDeletionSign",
  discussion     = "ReviewerNvimDiscussion",
  viewed         = "ReviewerNvimViewed",
  not_viewed     = "ReviewerNvimNotViewed",
}

M.defaults = {
  picker    = "native", -- "telescope" | "fzf-lua" | "native"
  debug     = false,
  remote    = "origin", -- git remote used to find the forge; $GIT_REMOTE overrides

  -- Behaviour
  checkout_on_load     = true,    -- check out the source branch (gh pr checkout / glab mr checkout) on load
  confirm_approve      = true,    -- ask before :ReviewApprove approves
  return_to_branch     = true,    -- :ReviewClose checks out the branch you were on before the review
  auto_show_discussion = false,   -- open discussion popup when jumping to a discussion line

  -- :ReviewChangeNext / :ReviewChangePrev past the last/first change of a file:
  --   false — stay in the file and say so (use :ReviewFileNext/Prev to move on)
  --   true  — continue into the next/previous file
  cross_file_navigation = false,

  mark_viewed_on_open  = false,   -- true: opening a file through the plugin marks it viewed
  persist_viewed       = true,    -- remember viewed files per review across restarts
  -- Where to show whether the current file is viewed:
  --   "winbar" — pinned bar at the top of the window, always visible
  --   "eol"    — virtual text at the end of the file's first line
  --   false    — nowhere (use require("reviewer-nvim").statusline() instead)
  viewed_indicator     = "winbar",

  -- Optional global keymaps, e.g. { next = "]r", toggle_viewed = "<leader>rv" }.
  -- See lua/reviewer-nvim/keymaps.lua for the list of actions. Off by default.
  keymaps = nil,

  -- Discussion popup window
  popup = {
    max_width  = 80,
    max_height = 20,
    wrap       = true,
    border     = "rounded", -- "none" | "single" | "double" | "rounded" | "solid" | "shadow"
  },

  -- Diff highlights. Each value is passed directly to vim.api.nvim_set_hl, so
  -- it can be { link = "GroupName" } or { fg = "#rrggbb", bg = "#rrggbb", ... }.
  -- A bare string is treated as a shorthand for { link = string }.
  highlights = {
    addition = { link = "DiffAdd" },    -- full-line highlight for added lines
    deletion = { link = "DiffDelete" }, -- full-line highlight for deleted lines (target-branch view)
    changed  = { link = "DiffText" },   -- inline highlight for changed byte ranges
    viewed     = { link = "DiagnosticOk" },   -- "✓ viewed" indicator
    not_viewed = { link = "DiagnosticWarn" }, -- "○ not viewed" indicator
  },

  -- Sign-column / virtual-text indicators
  indicators = {
    show            = true,
    discussion_sign = "💬",                    -- sign column glyph for discussion anchor lines
    discussion_hl   = { link = "DiagnosticInfo" },
    deletion_sign   = "▾",                     -- sign column glyph for deleted-line positions
    deletion_sign_hl = { link = "DiffDelete" },
  },
}

M.options = vim.deepcopy(M.defaults)

-- Normalise a highlight spec: bare strings become { link = string }.
local function norm(v)
  return type(v) == "string" and { link = v } or v
end

-- Define all plugin-owned highlight groups from current options.
-- Called from setup() and may be re-called after a ColorScheme change.
function M.apply_highlights()
  local hl  = M.options.highlights
  local ind = M.options.indicators
  vim.api.nvim_set_hl(0, M.HL.addition,      norm(hl.addition))
  vim.api.nvim_set_hl(0, M.HL.deletion,       norm(hl.deletion))
  vim.api.nvim_set_hl(0, M.HL.changed,        norm(hl.changed))
  vim.api.nvim_set_hl(0, M.HL.viewed,         norm(hl.viewed))
  vim.api.nvim_set_hl(0, M.HL.not_viewed,     norm(hl.not_viewed))
  vim.api.nvim_set_hl(0, M.HL.deletion_sign,  norm(ind.deletion_sign_hl))
  vim.api.nvim_set_hl(0, M.HL.discussion,     norm(ind.discussion_hl))
end

function M.setup(opts)
  opts = opts or {}
  M.options = vim.tbl_deep_extend("force", M.defaults, opts)

  -- Highlight specs must be replaced wholesale, not deep-merged.
  -- Deep-merging { link = "DiffAdd" } with { bg = "#hex" } produces
  -- { link = "DiffAdd", bg = "#hex" }, and nvim_set_hl ignores all attrs
  -- when `link` is present — so the custom colour would be silently lost.
  if opts.highlights then
    for k, v in pairs(opts.highlights) do
      M.options.highlights[k] = v
    end
  end
  if opts.indicators then
    for _, k in ipairs({ "discussion_hl", "deletion_sign_hl" }) do
      if opts.indicators[k] ~= nil then
        M.options.indicators[k] = opts.indicators[k]
      end
    end
  end

  M.apply_highlights()
  -- Re-apply after colorscheme changes (many schemes clear all highlights)
  vim.api.nvim_create_autocmd("ColorScheme", {
    group    = vim.api.nvim_create_augroup("ReviewerNvimHL", { clear = true }),
    callback = M.apply_highlights,
  })
  require("reviewer-nvim.user_commands")
end

return M
