local M = {}

-- Build the display lines for a discussion (shared between sizing and rendering)
local SEP = string.rep("\u{2500}", 40)  -- ────────────────────────────────────────

function M.discussion_lines(discussion)
  local lines = {}
  for i, c in ipairs(discussion.comments) do
    if i > 1 then
      table.insert(lines, SEP)
    end
    table.insert(lines, c.author .. ":")
    for part in (c.body .. "\n"):gmatch("([^\n]*)\n") do
      table.insert(lines, "| " .. part)
    end
  end
  return lines
end

local function dw(str) return vim.fn.strdisplaywidth(str) end

-- Split `str` into its first `width` display columns and the rest, never
-- cutting a multi-byte character (always takes at least one character).
local function take_columns(str, width)
  local n = vim.fn.strchars(str)
  local used, i = 0, 0
  while i < n do
    local ch = vim.fn.strcharpart(str, i, 1)
    local w = dw(ch)
    if used + w > width and i > 0 then break end
    used = used + w
    i = i + 1
  end
  return vim.fn.strcharpart(str, 0, i), vim.fn.strcharpart(str, i)
end

-- Wrap a single line to `width` display columns, returning a list of
-- sub-lines. Breaks at spaces where it can; a word longer than the width is
-- split between characters (never inside one).
function M.wrap_line(line, width)
  if dw(line) <= width then return { line } end
  local result, current = {}, ""
  for token in line:gmatch("%S*%s*") do
    if token ~= "" then
      if dw(current .. token:gsub("%s+$", "")) <= width then
        current = current .. token
      else
        if current ~= "" then table.insert(result, (current:gsub("%s+$", ""))) end
        current = token
        while dw((current:gsub("%s+$", ""))) > width do
          local head, rest = take_columns(current, width)
          table.insert(result, head)
          current = rest
        end
      end
    end
  end
  current = current:gsub("%s+$", "")
  if current ~= "" or #result == 0 then table.insert(result, current) end
  return result
end

-- Given raw lines and config, return the wrapped lines + (width, height) for
-- the window, all measured in display columns (so accents, emoji and CJK size
-- correctly). When wrap=false the window is just wide enough for the longest
-- line (capped at max_width).
function M.compute_size(raw_lines, popup_cfg)
  local max_w   = popup_cfg.max_width
  local max_h   = popup_cfg.max_height
  local do_wrap = popup_cfg.wrap

  local natural_w = 1
  for _, l in ipairs(raw_lines) do
    natural_w = math.max(natural_w, dw(l))
  end
  local width = math.min(natural_w, max_w)

  local display_lines = {}
  for _, l in ipairs(raw_lines) do
    if do_wrap and dw(l) > width then
      vim.list_extend(display_lines, M.wrap_line(l, width))
    else
      table.insert(display_lines, l)
    end
  end

  local height = math.min(#display_lines, max_h)
  return display_lines, width, height
end

return M
