local M = {}

local reviewer_native = require('libreviewer_native')
local helpers = require('helpers')

function M.list_reviews()
  local upstream_url = helpers.get_git_upstream_url()
  reviewer_native.list_reviews(upstream_url)
end

return M
