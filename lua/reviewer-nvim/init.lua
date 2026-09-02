local M = {}

local reviewer_native = require('libreviewer_native')

local reviewer_map = { }

-- Returns the upstream (origin) URL of the git repo in the current
-- working directory, or nil + error message on failure.
local function get_git_upstream_url()
  local handle = io.popen("git config --get remote.origin.url 2>&1")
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

local function reviewer()
  local upstream_url, err = get_git_upstream_url()
  if not upstream_url then
     error("could not get upstream URL: " .. err)
   end

  local r
  if reviewer_map[upstream_url] then
    r = reviewer_map[upstream_url]
  else
    r = reviewer_native.new_reviewer(upstream_url)
    reviewer_map[upstream_url] = r
  end

  -- for _, review in ipairs(r:get_reviews()) do
  --   print(review.title)
  -- end

  return r
end

function M.list_reviews()
  return reviewer():get_reviews()
end

return M
