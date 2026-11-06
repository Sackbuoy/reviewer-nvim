-- Tracks which files of the active review the user has marked as viewed.
-- State is in-memory and reset whenever a review is (re)loaded.
local M = {}

local viewed = {}

function M.reset()
  viewed = {}
end

function M.is_viewed(path)
  return viewed[path] == true
end

function M.mark(path)
  viewed[path] = true
end

function M.unmark(path)
  viewed[path] = nil
end

-- Flip the viewed flag; returns the new value.
function M.toggle(path)
  if viewed[path] then
    viewed[path] = nil
    return false
  end
  viewed[path] = true
  return true
end

-- Number of files in `files` ({ {path=...}, ... }) that are viewed.
function M.count(files)
  local n = 0
  for _, f in ipairs(files or {}) do
    if viewed[f.path] then n = n + 1 end
  end
  return n
end

-- Index of the next file after `from_index` (wrapping) that is not viewed,
-- or nil when every file has been viewed. `from_index` may be 0.
function M.next_unviewed(files, from_index)
  local n = #(files or {})
  for step = 1, n do
    local i = ((from_index - 1 + step) % n) + 1
    if not viewed[files[i].path] then return i end
  end
  return nil
end

return M
