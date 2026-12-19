-- Every command reports failures as a single notification, not a stack trace.
local function command(name, fn, opts)
  vim.api.nvim_create_user_command(name, require("reviewer-nvim.helpers").guard(fn), opts or {})
end

command("ReviewSelect", function ()
  require("reviewer-nvim").select_review()
end, {}
)

command("ReviewFileSelect", function ()
  require("reviewer-nvim").select_review_file()
end, {}
)

command("ReviewDiscussionSelect", function ()
  require("reviewer-nvim").select_review_discussion()
end, {}
)

command("ReviewDescription", function ()
  local buf = vim.fn.bufnr(require("reviewer-nvim.ui.description").OVERVIEW_BUFFER)
  if buf == -1 then
    vim.notify("reviewer: no active review (:ReviewSelect to pick one)", vim.log.levels.WARN)
    return
  end
  vim.api.nvim_set_current_buf(buf)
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

-- :ReviewFileTarget opens in the current window; :vertical / :horizontal / :tab
-- open it in a split or tab.
command("ReviewFileTarget", function (opts)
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

command("ReviewFileNext", function ()
  require("reviewer-nvim").next_file()
end, {}
)

command("ReviewFilePrev", function ()
  require("reviewer-nvim").prev_file()
end, {}
)

command("ReviewDiscussionNext", function ()
  require("reviewer-nvim").next_discussion()
end, {}
)

command("ReviewDiscussionPrev", function ()
  require("reviewer-nvim").prev_discussion()
end, {}
)

command("ReviewSubmit", function ()
  require("reviewer-nvim").submit()
end, {}
)

command("ReviewClose", function ()
  require("reviewer-nvim").close_review()
end, {}
)

command("ReviewApprove", function ()
  require("reviewer-nvim").approve()
end, {}
)

command("ReviewChangeSelect", function ()
  require("reviewer-nvim").select_review_change()
end, {}
)

command("ReviewChangeNext", function ()
  require("reviewer-nvim").next_change()
end, {}
)

command("ReviewChangePrev", function ()
  require("reviewer-nvim").prev_change()
end, {}
)

command("ReviewFileViewed", function ()
  require("reviewer-nvim").toggle_viewed()
end, {}
)

command("ReviewFileNextUnviewed", function ()
  require("reviewer-nvim").next_unviewed_file()
end, {}
)

-- :ReviewComment opens the thread on the cursor line (or starts one) in a
-- popup, ready to type; :vertical / :horizontal open it in a split instead.
command("ReviewComment", function (opts)
  local how = layout(opts.smods)
  require("reviewer-nvim").comment(how ~= "tab" and how or nil)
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
  viewed      = "ReviewFileViewed",
  unviewed    = "ReviewFileNextUnviewed",
  base        = "ReviewFileTarget",
  submit      = "ReviewSubmit",
  approve     = "ReviewApprove",
  close       = "ReviewClose",
}

local function subcommand_names()
  local names = vim.tbl_keys(SUBCOMMANDS)
  table.sort(names)
  return names
end

command("Review", function (opts)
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
