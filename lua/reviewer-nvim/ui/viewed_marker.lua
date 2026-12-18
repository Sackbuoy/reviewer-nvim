-- Shows whether the file in a buffer has been viewed.
--
-- Two styles, picked by config.options.viewed_indicator:
--   "winbar" (default) — a bar pinned to the top of every window showing a
--                        review file, so the state is visible wherever the
--                        cursor is. Restores the window's own winbar after.
--   "eol"              — virtual text at the end of the file's first line.
--   false / "none"     — no indicator (statusline() still reports it).
local config = require("reviewer-nvim.config")

local M = {}

local NS = vim.api.nvim_create_namespace("reviewer_nvim_viewed")
local BUF_VAR = "reviewer_viewed_path" -- review path of the file a buffer shows
local WIN_PREV = "reviewer_winbar_prev" -- winbar a window had before we took it over

M.WINBAR = "%{%v:lua.require'reviewer-nvim.ui.viewed_marker'.winbar()%}"

local function mode()
  local m = config.options.viewed_indicator
  if m == nil or m == true then return "winbar" end
  if m == false then return "none" end
  return m
end

local function get_local_winbar(win)
  return vim.api.nvim_get_option_value("winbar", { scope = "local", win = win })
end

local function set_local_winbar(win, value)
  vim.api.nvim_set_option_value("winbar", value, { scope = "local", win = win })
end

local function attach(win)
  if get_local_winbar(win) == M.WINBAR then return end
  vim.w[win][WIN_PREV] = get_local_winbar(win)
  set_local_winbar(win, M.WINBAR)
end

local function detach(win)
  if get_local_winbar(win) ~= M.WINBAR then return end
  -- A window split off ours inherits the winbar without the saved value; ""
  -- falls back to the global winbar.
  set_local_winbar(win, vim.w[win][WIN_PREV] or "")
  vim.w[win][WIN_PREV] = nil
end

-- Make `win`'s winbar match the buffer it currently shows.
function M.sync(win)
  if not vim.api.nvim_win_is_valid(win) then return end
  -- Floating windows (popups, pickers) never get a viewed bar.
  if vim.api.nvim_win_get_config(win).relative ~= "" then return end
  local buf = vim.api.nvim_win_get_buf(win)
  if mode() == "winbar" and vim.b[buf][BUF_VAR] then
    attach(win)
  else
    detach(win)
  end
end

local function sync_buf_windows(bufnr)
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do M.sync(win) end
  pcall(vim.cmd, "redrawstatus!")
end

local autocmds_ready = false
local function ensure_autocmds()
  if autocmds_ready then return end
  autocmds_ready = true
  vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter", "BufEnter" }, {
    group = vim.api.nvim_create_augroup("ReviewerNvimViewedMarker", { clear = true }),
    callback = function() M.sync(vim.api.nvim_get_current_win()) end,
  })
end

-- Winbar contents for the window being drawn.
function M.winbar()
  local win = vim.g.statusline_winid or vim.api.nvim_get_current_win()
  if not vim.api.nvim_win_is_valid(win) then return "" end
  local path = vim.b[vim.api.nvim_win_get_buf(win)][BUF_VAR]
  if not path then return "" end
  local viewed = require("reviewer-nvim.viewed")
  local files = require("reviewer-nvim.state").get_files() or {}
  local mark
  if viewed.is_viewed(path) then
    mark = "%#" .. config.HL.viewed .. "# ✓ viewed%*"
  else
    mark = "%#" .. config.HL.not_viewed .. "# ○ not viewed%*"
  end
  return string.format("%s %%#Comment#· %d/%d files viewed%%*", mark, viewed.count(files), #files)
end

-- Record that `bufnr` shows review file `path` and show its viewed state.
function M.apply(bufnr, is_viewed, path)
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
  vim.b[bufnr][BUF_VAR] = path
  local m = mode()
  if m == "eol" and vim.api.nvim_buf_line_count(bufnr) > 0 then
    vim.api.nvim_buf_set_extmark(bufnr, NS, 0, 0, {
      virt_text = {
        is_viewed and { "  ✓ viewed", config.HL.viewed }
          or { "  ○ not viewed", config.HL.not_viewed },
      },
      virt_text_pos = "eol",
      priority = 100,
    })
  end
  ensure_autocmds()
  sync_buf_windows(bufnr)
end

-- Forget that `bufnr` is a review file and remove its indicator.
function M.clear(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then return end
  vim.api.nvim_buf_clear_namespace(bufnr, NS, 0, -1)
  if vim.b[bufnr][BUF_VAR] == nil then return end
  vim.b[bufnr][BUF_VAR] = nil
  sync_buf_windows(bufnr)
end

-- Remove the indicator from every buffer (e.g. when another review is loaded).
function M.clear_all()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do M.clear(buf) end
end

return M
