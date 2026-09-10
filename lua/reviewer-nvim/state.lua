local M = {}

function M.set(review, comments, discussions, files)
  if review ~= nil then M.review = review end
  if comments ~= nil then M.comments = comments end
  if discussions ~= nil then M.discussions = discussions end
  if files ~= nil then M.files = files end
end

function M.get_review()
  return M.review
end

function M.get_comments()
  return M.comments
end

function M.get_discussions()
  return M.discussions
end

function M.get_files()
  return M.files
end

return M
