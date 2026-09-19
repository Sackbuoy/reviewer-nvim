vim.api.nvim_create_user_command("ReviewSelect", function ()
  require("reviewer-nvim").select_review()
end, {}
)

vim.api.nvim_create_user_command("ReviewFileSelect", function ()
  require("reviewer-nvim").select_review_file()
end, {}
)

vim.api.nvim_create_user_command("ReviewDiscussionSelect", function ()
  require("reviewer-nvim").select_review_discussion()
end, {}
)

vim.api.nvim_create_user_command("ReviewDescription", function ()
  vim.api.nvim_set_current_buf(vim.fn.bufnr(require("reviewer-nvim.ui.description").OVERVIEW_BUFFER))
end, {}
)

vim.api.nvim_create_user_command("ReviewShowCurrentLineDiscussion", function ()
  local file_path = vim.fn.expand("%:.")
  local line = vim.api.nvim_win_get_cursor(0)[1]
  require("reviewer-nvim").open_discussion(file_path, line)
end, {}
)

vim.api.nvim_create_user_command("ReviewShowTargetFile", function ()
  require("reviewer-nvim").open_file_on_target_branch()
end, {}
)

vim.api.nvim_create_user_command("ReviewShowTargetFileVsplit", function ()
  require("reviewer-nvim").open_target_file_vsplit()
end, {}
)

vim.api.nvim_create_user_command("ReviewShowTargetFileSplit", function ()
  require("reviewer-nvim").open_target_file_split()
end, {}
)

vim.api.nvim_create_user_command("ReviewShowTargetFileTab", function ()
  require("reviewer-nvim").open_target_file_tab()
end, {}
)
