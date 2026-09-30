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

-- Wrap a single line at `width` columns, returning a list of sub-lines
function M.wrap_line(line, width)
  if #line <= width then return { line } end
  local result = {}
  local i = 1
  while i <= #line do
    table.insert(result, line:sub(i, i + width - 1))
    i = i + width
  end
  return result
end

-- Given raw lines and config, return the wrapped lines + (width, height) for the window.
-- When wrap=false the window is just wide enough for the longest line (capped at max_width).
function M.compute_size(raw_lines, popup_cfg)
  local max_w   = popup_cfg.max_width
  local max_h   = popup_cfg.max_height
  local do_wrap = popup_cfg.wrap

  -- Natural width = longest raw line, capped at max_width
  local natural_w = 1
  for _, l in ipairs(raw_lines) do
    if #l > natural_w then natural_w = #l end
  end
  local width = math.min(natural_w, max_w)

  local display_lines = {}
  for _, l in ipairs(raw_lines) do
    if do_wrap and #l > width then
      for _, sub in ipairs(M.wrap_line(l, width)) do
        table.insert(display_lines, sub)
      end
    else
      table.insert(display_lines, l)
    end
  end

  local height = math.min(#display_lines, max_h)
  return display_lines, width, height
end

return M
