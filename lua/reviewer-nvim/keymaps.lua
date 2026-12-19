-- Optional default keymaps. Nothing is mapped unless the user opts in via
-- setup({ keymaps = { ... } }), so this never collides with existing config.
local M = {}

-- action name -> ex command
M.actions = {
  select        = "ReviewSelect",
  description   = "ReviewDescription",
  files         = "ReviewFileSelect",
  discussions   = "ReviewDiscussionSelect",
  changes       = "ReviewChangeSelect",
  next          = "ReviewChangeNext",
  prev          = "ReviewChangePrev",
  next_file     = "ReviewFileNext",
  prev_file     = "ReviewFilePrev",
  next_discussion = "ReviewDiscussionNext",
  prev_discussion = "ReviewDiscussionPrev",
  next_unviewed = "ReviewFileNextUnviewed",
  toggle_viewed = "ReviewFileViewed",
  comment       = "ReviewComment",
  base_file     = "ReviewFileTarget",
  base_file_vsplit = "vertical ReviewFileTarget",
  submit        = "ReviewSubmit",
  approve       = "ReviewApprove",
  close         = "ReviewClose",
}

M.mapped = {}

-- Whether startup has finished (stubbed in tests).
function M._started() return vim.v.vim_did_enter == 1 end

local pending_group = vim.api.nvim_create_augroup("ReviewerNvimKeymaps", { clear = true })

-- `spec` is nil/false (no-op) or a table { action = "lhs" }.
--
-- Neovim expands <leader> when a mapping is created, so a setup() call that
-- runs before the config sets `mapleader` would bind everything to the
-- default "\" leader. During startup the mappings are therefore created
-- once startup has finished (VimEnter), when mapleader has its final value.
function M.apply(spec)
  vim.api.nvim_clear_autocmds({ group = pending_group })
  if not M._started() then
    vim.api.nvim_create_autocmd("VimEnter", {
      group = pending_group, once = true,
      callback = function () M.apply(spec) end,
    })
    return
  end
  for _, lhs in ipairs(M.mapped) do
    pcall(vim.keymap.del, "n", lhs)
  end
  M.mapped = {}
  if type(spec) ~= "table" then return end
  for action, lhs in pairs(spec) do
    local cmd = M.actions[action]
    if cmd and lhs and lhs ~= "" then
      vim.keymap.set("n", lhs, "<cmd>" .. cmd .. "<cr>", {
        silent = true, desc = "reviewer: " .. action:gsub("_", " "),
      })
      table.insert(M.mapped, lhs)
    elseif not cmd then
      vim.notify("reviewer: unknown keymap action '" .. tostring(action) .. "'", vim.log.levels.WARN)
    end
  end
end

return M
