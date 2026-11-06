local M = {}

local reviewer_map = {}
local reviewer_native = require('libreviewer_native')

-- Returns the upstream (origin) URL of the git repo in the current
-- working directory, or nil + error message on failure.
function M.get_git_upstream_url()
  local git_remote = os.getenv("GIT_REMOTE")
  if git_remote == nil or git_remote == "" then
    git_remote = require("reviewer-nvim.config").options.remote or "origin"
  end
  local command = "git config --get remote." .. git_remote .. ".url 2>&1"
  local handle = io.popen(command)
  if not handle then
    return nil, "failed to invoke git"
  end

  local result = handle:read("*a")
  local ok, _, _ = handle:close()

  result = result:gsub("%s+$", "") -- trim trailing whitespace/newline

  if not ok or result == "" then
    return nil, "no upstream URL found (not a git repo, or no origin set): " .. result
  end

  return result
end

function M.git_checkout(branch)
  local result = vim.system({ "git", "checkout", branch }):wait()
  if result.code ~= 0 then
    vim.notify("git checkout failed: " .. result.stderr, vim.log.levels.ERROR)
  end
end

-- create reviewer or use cache if it already exists for the current upstream_url
function M.reviewer()
  local upstream_url, err = M.get_git_upstream_url()
  if not upstream_url then
    error("could not get upstream URL: " .. err)
  end

  local r
  if reviewer_map[upstream_url] then
    r = reviewer_map[upstream_url]
  else
    r = reviewer_native.new_reviewer(upstream_url)
    r:set_reviews() -- fetch from API on first use
    reviewer_map[upstream_url] = r
  end

  return r
end

return M
