local _state = {}

function _state.set(review, comments, discussions, files)
  if review ~= nil then _state.review = review end
  if comments ~= nil then _state.comments = comments end
  if discussions ~= nil then _state.discussions = discussions end
  if files ~= nil then _state.files = files end
end

function _state.get_review()
  return _state.review
end

function _state.get_comments()
  return _state.comments
end

function _state.get_discussions()
  return _state.discussions
end

function _state.get_files()
  return _state.files
end

-- Forget the active review entirely.
function _state.clear()
  _state.review, _state.comments, _state.discussions, _state.files, _state.hunk_starts =
    nil, nil, nil, nil, nil
end

function _state.set_hunk_starts(starts)
  _state.hunk_starts = starts
end

function _state.get_hunk_starts()
  return _state.hunk_starts or {}
end

return _state
