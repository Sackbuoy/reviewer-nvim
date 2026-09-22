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
  local file = vim.fn.expand("%:.")
  local line = vim.api.nvim_win_get_cursor(0)[1]
  require("reviewer-nvim").open_discussion(line)
end, {}
)

vim.api.nvim_create_user_command("ReviewShowCurrentLineDiscussionSplit", function ()
  local line = vim.api.nvim_win_get_cursor(0)[1]
  require("reviewer-nvim").open_discussion_split(line)
end, {}
)

vim.api.nvim_create_user_command("ReviewShowCurrentLineDiscussionVsplit", function ()
  local line = vim.api.nvim_win_get_cursor(0)[1]
  require("reviewer-nvim").open_discussion_vsplit(line)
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

vim.api.nvim_create_user_command("ReviewNextFile", function ()
  require("reviewer-nvim").next_file()
end, {}
)

vim.api.nvim_create_user_command("ReviewPrevFile", function ()
  require("reviewer-nvim").prev_file()
end, {}
)

vim.api.nvim_create_user_command("ReviewNextDiscussion", function ()
  require("reviewer-nvim").next_discussion()
end, {}
)

vim.api.nvim_create_user_command("ReviewPrevDiscussion", function ()
  require("reviewer-nvim").prev_discussion()
end, {}
)
