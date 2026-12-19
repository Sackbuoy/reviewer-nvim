-- Tracks which files of the active review the user has marked as viewed.
--
-- With load(key, head, changed_since) the state is saved per review and
-- restored the next time it is loaded, even after restarting Neovim. Each
-- file remembers the commit it was viewed at; a file that has changed since
-- then comes back as unviewed (like GitHub's "Viewed" checkbox).
-- Without load() (or after reset()) the state is in memory only.
local M = {}

-- path -> commit sha when marked viewed ("" when unknown)
local viewed = {}
local current_key, current_head = nil, ""

-- Where saved state lives; tests point this elsewhere.
M.store_path = nil

local function store_file()
  return M.store_path or (vim.fn.stdpath("state") .. "/reviewer-nvim/viewed.json")
end

local function read_all()
  local f = io.open(store_file(), "r")
  if not f then return {} end
  local text = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, text)
  return (ok and type(data) == "table") and data or {}
end

local function write_all(all)
  local path = store_file()
  vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
  local f = io.open(path, "w")
  if not f then return end
  f:write(vim.json.encode(all))
  f:close()
end

local function save()
  if not current_key then return end
  local all = read_all()
  all[current_key] = next(viewed) and { files = viewed } or nil
  write_all(all)
end

-- Forget everything and stop saving (in-memory mode).
function M.reset()
  viewed = {}
  current_key, current_head = nil, ""
end

-- Restore the saved state of review `key` whose head commit is now `head`.
-- `changed_since(old_sha)` returns a set { [path] = true } of files that
-- changed between old_sha and head, or nil when that can't be determined
-- (files viewed at such a commit are then treated as not viewed).
function M.load(key, head, changed_since)
  viewed = {}
  current_key, current_head = key, head or ""
  local saved = (read_all()[key] or {}).files or {}
  local changes = {} -- old sha -> set of changed paths, or false if unknown
  for path, sha in pairs(saved) do
    local keep = sha == current_head or sha == "" or current_head == ""
    if not keep then
      if changes[sha] == nil then changes[sha] = changed_since(sha) or false end
      keep = changes[sha] ~= false and not changes[sha][path]
    end
    if keep then viewed[path] = current_head end
  end
  save()
end

function M.is_viewed(path)
  return viewed[path] ~= nil
end

function M.mark(path)
  viewed[path] = current_head
  save()
end

function M.unmark(path)
  viewed[path] = nil
  save()
end

-- Flip the viewed flag; returns the new value.
function M.toggle(path)
  if viewed[path] ~= nil then
    M.unmark(path)
    return false
  end
  M.mark(path)
  return true
end

-- Number of files in `files` ({ {path=...}, ... }) that are viewed.
function M.count(files)
  local n = 0
  for _, f in ipairs(files or {}) do
    if viewed[f.path] ~= nil then n = n + 1 end
  end
  return n
end

-- Index of the next file after `from_index` (wrapping) that is not viewed,
-- or nil when every file has been viewed. `from_index` may be 0.
function M.next_unviewed(files, from_index)
  local n = #(files or {})
  for step = 1, n do
    local i = ((from_index - 1 + step) % n) + 1
    if viewed[files[i].path] == nil then return i end
  end
  return nil
end

return M
