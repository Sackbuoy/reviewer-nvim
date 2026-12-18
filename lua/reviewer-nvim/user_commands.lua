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

-- Window layout comes from command modifiers rather than separate commands:
-- :vertical / :horizontal open a split, :tab a new tab page.
local function layout(smods)
  if smods.tab and smods.tab >= 0 then return "tab" end
  if smods.vertical then return "vsplit" end
  if smods.horizontal then return "split" end
  return nil
end

-- :ReviewDiscussionOpen opens a popup; :vertical / :horizontal open a split.
vim.api.nvim_create_user_command("ReviewDiscussionOpen", function (opts)
  local line = vim.api.nvim_win_get_cursor(0)[1]
  local r = require("reviewer-nvim")
  local how = layout(opts.smods)
  if how == "vsplit" then
    r.open_discussion_vsplit(line)
  elseif how == "split" then
    r.open_discussion_split(line)
  else
    r.open_discussion(line)
  end
end, {}
)

-- :ReviewFileTarget opens in the current window; :vertical / :horizontal / :tab
-- open it in a split or tab.
vim.api.nvim_create_user_command("ReviewFileTarget", function (opts)
  local r = require("reviewer-nvim")
  local how = layout(opts.smods)
  if how == "tab" then
    r.open_target_file_tab()
  elseif how == "vsplit" then
    r.open_target_file_vsplit()
  elseif how == "split" then
    r.open_target_file_split()
  else
    r.open_file_on_target_branch()
  end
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
  next        = "ReviewChangeNext",
  prev        = "ReviewChangePrev",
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
  vim.cmd({ cmd = cmd, mods = opts.smods }) -- keep :vertical / :tab etc.
end, {
  nargs = "?",
  complete = function (arglead)
    return vim.tbl_filter(function (n) return vim.startswith(n, arglead) end, subcommand_names())
  end,
})
