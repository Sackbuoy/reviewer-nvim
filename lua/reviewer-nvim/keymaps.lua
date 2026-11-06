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
  next          = "ReviewNext",
  prev          = "ReviewPrev",
  next_file     = "ReviewFileNext",
  prev_file     = "ReviewFilePrev",
  next_change   = "ReviewChangeNext",
  prev_change   = "ReviewChangePrev",
  next_discussion = "ReviewDiscussionNext",
  prev_discussion = "ReviewDiscussionPrev",
  next_unviewed = "ReviewFileNextUnviewed",
  toggle_viewed = "ReviewFileViewed",
  comment       = "ReviewComment",
  discussion    = "ReviewDiscussionOpen",
  base_file     = "ReviewFileTarget",
  base_file_vsplit = "ReviewFileTargetVsplit",
  submit        = "ReviewSubmit",
  approve       = "ReviewApprove",
}

M.mapped = {}

-- `spec` is nil/false (no-op) or a table { action = "lhs" }.
function M.apply(spec)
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
