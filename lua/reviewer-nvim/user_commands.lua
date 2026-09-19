vim.api.nvim_create_user_command("ReviewSelect", function()
  require("reviewer-nvim").select_review()
end, {})

vim.api.nvim_create_user_command("ReviewFileSelect", function()
  require("reviewer-nvim").select_review_file()
end, {})

vim.api.nvim_create_user_command("ReviewDiscussionSelect", function()
  require("reviewer-nvim").select_review_discussion()
end, {})

vim.api.nvim_create_user_command("ReviewDescription", function()
  vim.api.nvim_set_current_buf(vim.fn.bufnr(require("reviewer-nvim.ui.description").OVERVIEW_BUFFER))
end, {})

vim.api.nvim_create_user_command("ReviewShowCurrentLineDiscussion", function()
  require("reviewer-nvim").open_discussion_for_current_line()
end, {})

vim.api.nvim_create_user_command("ReviewShowTargetFile", function()
  require("reviewer-nvim").open_target_file()
end, {})
