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

vim.api.nvim_create_user_command("ReviewDiscussionOpen", function ()
  local line = vim.api.nvim_win_get_cursor(0)[1]
  require("reviewer-nvim").open_discussion(line)
end, {}
)

vim.api.nvim_create_user_command("ReviewDiscussionOpenSplit", function ()
  local line = vim.api.nvim_win_get_cursor(0)[1]
  require("reviewer-nvim").open_discussion_split(line)
end, {}
)

vim.api.nvim_create_user_command("ReviewDiscussionOpenVsplit", function ()
  local line = vim.api.nvim_win_get_cursor(0)[1]
  require("reviewer-nvim").open_discussion_vsplit(line)
end, {}
)

vim.api.nvim_create_user_command("ReviewFileTarget", function ()
  require("reviewer-nvim").open_file_on_target_branch()
end, {}
)

vim.api.nvim_create_user_command("ReviewFileTargetVsplit", function ()
  require("reviewer-nvim").open_target_file_vsplit()
end, {}
)

vim.api.nvim_create_user_command("ReviewFileTargetSplit", function ()
  require("reviewer-nvim").open_target_file_split()
end, {}
)

vim.api.nvim_create_user_command("ReviewFileTargetTab", function ()
  require("reviewer-nvim").open_target_file_tab()
end, {}
)

vim.api.nvim_create_user_command("ReviewFileNext", function ()
  require("reviewer-nvim").next_file()
end, {}
)

vim.api.nvim_create_user_command("ReviewFilePrev", function ()
  require("reviewer-nvim").prev_file()
end, {}
)

vim.api.nvim_create_user_command("ReviewDiscussionNext", function ()
  require("reviewer-nvim").next_discussion()
end, {}
)

vim.api.nvim_create_user_command("ReviewDiscussionPrev", function ()
  require("reviewer-nvim").prev_discussion()
end, {}
)

vim.api.nvim_create_user_command("ReviewSubmit", function ()
  require("reviewer-nvim").submit()
end, {}
)

vim.api.nvim_create_user_command("ReviewApprove", function ()
  require("reviewer-nvim").approve()
end, {}
)

vim.api.nvim_create_user_command("ReviewChangeSelect", function ()
  require("reviewer-nvim").select_review_change()
end, {}
)

vim.api.nvim_create_user_command("ReviewChangeNext", function ()
  require("reviewer-nvim").next_change()
end, {}
)

vim.api.nvim_create_user_command("ReviewChangePrev", function ()
  require("reviewer-nvim").prev_change()
end, {}
)

vim.api.nvim_create_user_command("ReviewNext", function ()
  require("reviewer-nvim").next()
end, {}
)

vim.api.nvim_create_user_command("ReviewPrev", function ()
  require("reviewer-nvim").prev()
end, {}
)

vim.api.nvim_create_user_command("ReviewFileViewed", function ()
  require("reviewer-nvim").toggle_viewed()
end, {}
)

vim.api.nvim_create_user_command("ReviewFileNextUnviewed", function ()
  require("reviewer-nvim").next_unviewed_file()
end, {}
)

vim.api.nvim_create_user_command("ReviewComment", function ()
  require("reviewer-nvim").comment()
end, {}
)

-- :Review <subcommand> — one entry point with completion, so the whole plugin
-- is discoverable from a single command (and from a single keymap prefix).
local SUBCOMMANDS = {
  select      = "ReviewSelect",
  description = "ReviewDescription",
  files       = "ReviewFileSelect",
  changes     = "ReviewChangeSelect",
  discussions = "ReviewDiscussionSelect",
  next        = "ReviewNext",
  prev        = "ReviewPrev",
  comment     = "ReviewComment",
  discussion  = "ReviewDiscussionOpen",
  viewed      = "ReviewFileViewed",
  unviewed    = "ReviewFileNextUnviewed",
  base        = "ReviewFileTarget",
  submit      = "ReviewSubmit",
  approve     = "ReviewApprove",
}

local function subcommand_names()
  local names = vim.tbl_keys(SUBCOMMANDS)
  table.sort(names)
  return names
end

vim.api.nvim_create_user_command("Review", function (opts)
  local sub = opts.fargs[1]
  if not sub then
    vim.notify("reviewer: usage :Review <" .. table.concat(subcommand_names(), "|") .. ">", vim.log.levels.INFO)
    return
  end
  local cmd = SUBCOMMANDS[sub]
  if not cmd then
    vim.notify("reviewer: unknown subcommand '" .. sub .. "'", vim.log.levels.ERROR)
    return
  end
  vim.cmd(cmd)
end, {
  nargs = "?",
  complete = function (arglead)
    return vim.tbl_filter(function (n) return vim.startswith(n, arglead) end, subcommand_names())
  end,
})
