local M = {}

local reviewer_map = {}

-- Error message without the Lua source location or mlua's "runtime error: "
-- prefix, and without a traceback: what a user needs to see.
function M.clean_error(err)
  local msg = tostring(err)
  msg = msg:gsub("\nstack traceback:.*$", "")
  for _ = 1, 3 do
    msg = msg:gsub("^runtime error: ", "")
    msg = msg:gsub("^Vim:Lua :command callback: ", "")
    msg = msg:gsub("^[^\n]-%.lua:%d+: ", "")
  end
  return msg
end

-- Report an error from a user action as a single notification.
function M.report_error(err)
  vim.notify("reviewer: " .. M.clean_error(err), vim.log.levels.ERROR)
end

-- Wrap `fn` so errors become a notification instead of a stack trace.
function M.guard(fn)
  return function (...)
    local ok, err = pcall(fn, ...)
    if not ok then M.report_error(err) end
  end
end

-- Show a transient status message right away (before a blocking call), so
-- Neovim doesn't look frozen. Not kept in :messages. progress(nil) clears it.
function M.progress(msg)
  vim.api.nvim_echo({ { msg and ("reviewer: " .. msg) or "" } }, false, {})
  vim.cmd("redraw")
end

-- Name of the currently checked-out branch, or nil (detached HEAD, not a repo).
function M.current_branch()
  local out = vim.fn.systemlist({ "git", "rev-parse", "--abbrev-ref", "HEAD" })
  if vim.v.shell_error ~= 0 or not out[1] or out[1] == "HEAD" then return nil end
  return out[1]
end

local function remote_name()
  local git_remote = os.getenv("GIT_REMOTE")
  if git_remote == nil or git_remote == "" then
    git_remote = require("reviewer-nvim.config").options.remote or "origin"
  end
  return git_remote
end

-- Returns the upstream (origin) URL of the git repo in the current
-- working directory, or nil + error message on failure.
function M.get_git_upstream_url()
  local git_remote = remote_name()
  local command = "git config --get remote." .. git_remote .. ".url 2>&1"
  local handle = io.popen(command)
  if not handle then
    return nil, "failed to invoke git"
  end

  local result = handle:read("*a")
  local ok, _, _ = handle:close()

  result = result:gsub("%s+$", "") -- trim trailing whitespace/newline

  if not ok or result == "" then
    return nil, string.format(
      "no git remote '%s' here. Open Neovim inside the repository, or set remote = \"...\" in setup() (or $GIT_REMOTE)",
      git_remote)
  end

  return result
end

-- The compiled Rust library, loaded on first use so setup() and
-- :checkhealth work even before it has been built.
function M.native()
  local ok, mod = pcall(require, "libreviewer_native")
  if not ok then
    error("the native library isn't built: run ./build.sh in the plugin's directory "
      .. "(lazy.nvim: build = \"./build.sh\"), then restart Neovim. See :checkhealth reviewer-nvim", 0)
  end
  return mod
end

-- Reviewer for the current repo's remote (cached per URL). The review list is
-- not fetched here: callers call r:set_reviews() when they need fresh data.
function M.reviewer()
  local upstream_url, err = M.get_git_upstream_url()
  if not upstream_url then
    error(err, 0)
  end

  local r = reviewer_map[upstream_url]
  if not r then
    r = M.native().new_reviewer(upstream_url)
    reviewer_map[upstream_url] = r
  end
  return r
end

return M
