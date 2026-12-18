describe("reviewer-nvim.ui.viewed_marker", function ()
  local marker, config, viewed, state

  local function winbar(win)
    return vim.api.nvim_get_option_value("winbar", { scope = "local", win = win or 0 })
  end

  local function scratch(name)
    local buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_name(buf, name)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "a", "b" })
    return buf
  end

  before_each(function ()
    package.loaded["reviewer-nvim.ui.viewed_marker"] = nil
    package.loaded["reviewer-nvim.viewed"] = nil
    config = require("reviewer-nvim.config")
    config.options = vim.deepcopy(config.defaults)
    marker = require("reviewer-nvim.ui.viewed_marker")
    viewed = require("reviewer-nvim.viewed")
    state = require("reviewer-nvim.state")
    state.files = { { path = "a.lua" }, { path = "b.lua" } }
    -- Other specs may leave an active review's auto-decoration behind.
    pcall(vim.api.nvim_del_augroup_by_name, "ReviewerNvimDecorate")
    vim.o.winbar = ""
  end)

  after_each(function ()
    vim.cmd("silent! only")
    vim.cmd("enew")
    for _, b in ipairs(vim.api.nvim_list_bufs()) do
      if b ~= vim.api.nvim_get_current_buf() then pcall(vim.api.nvim_buf_delete, b, { force = true }) end
    end
    pcall(vim.api.nvim_del_augroup_by_name, "ReviewerNvimViewedMarker")
    vim.o.winbar = ""
    state.files = nil
  end)

  it("defaults to the winbar style", function ()
    assert.are.equal("winbar", config.defaults.viewed_indicator)
  end)

  it("sets the winbar of windows showing the file", function ()
    local buf = scratch("/tmp/rn-a.lua")
    vim.api.nvim_set_current_buf(buf)
    marker.apply(buf, false, "a.lua")
    assert.are.equal(marker.WINBAR, winbar())
  end)

  it("reports live viewed state and progress", function ()
    local buf = scratch("/tmp/rn-a.lua")
    vim.api.nvim_set_current_buf(buf)
    marker.apply(buf, false, "a.lua")
    vim.g.statusline_winid = vim.api.nvim_get_current_win()
    assert.truthy(marker.winbar():find("not viewed", 1, true))
    assert.truthy(marker.winbar():find("0/2 files viewed", 1, true))
    viewed.mark("a.lua")
    assert.truthy(marker.winbar():find("✓ viewed", 1, true))
    assert.truthy(marker.winbar():find("1/2 files viewed", 1, true))
    vim.g.statusline_winid = nil
  end)

  it("restores the window's own winbar when switching back to another buffer", function ()
    local other = scratch("/tmp/rn-other.txt")
    vim.api.nvim_set_current_buf(other)
    vim.wo.winbar = "mine"
    local buf = scratch("/tmp/rn-a.lua")
    vim.api.nvim_set_current_buf(buf)
    marker.apply(buf, false, "a.lua")
    assert.are.equal(marker.WINBAR, winbar())
    vim.api.nvim_set_current_buf(other)
    assert.are.equal("mine", winbar())
  end)

  it("re-attaches when returning to the review file", function ()
    local buf = scratch("/tmp/rn-a.lua")
    vim.api.nvim_set_current_buf(buf)
    marker.apply(buf, false, "a.lua")
    vim.cmd("enew")
    assert.are.equal("", winbar())
    vim.api.nvim_set_current_buf(buf)
    assert.are.equal(marker.WINBAR, winbar())
  end)

  it("clears the bar from a split that inherited it", function ()
    local buf = scratch("/tmp/rn-a.lua")
    vim.api.nvim_set_current_buf(buf)
    marker.apply(buf, false, "a.lua")
    vim.cmd("split")
    vim.cmd("enew")
    assert.are.equal("", winbar())
  end)

  it("clear() removes the bar", function ()
    local buf = scratch("/tmp/rn-a.lua")
    vim.api.nvim_set_current_buf(buf)
    marker.apply(buf, false, "a.lua")
    marker.clear(buf)
    assert.are.equal("", winbar())
  end)

  it("eol style uses virtual text and leaves the winbar alone", function ()
    config.options.viewed_indicator = "eol"
    local buf = scratch("/tmp/rn-a.lua")
    vim.api.nvim_set_current_buf(buf)
    marker.apply(buf, true, "a.lua")
    assert.are.equal("", winbar())
    local ns = vim.api.nvim_get_namespaces()["reviewer_nvim_viewed"]
    local marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })
    assert.are.equal(1, #marks)
    assert.truthy(marks[1][4].virt_text[1][1]:find("viewed", 1, true))
  end)

  it("false disables the indicator", function ()
    config.options.viewed_indicator = false
    local buf = scratch("/tmp/rn-a.lua")
    vim.api.nvim_set_current_buf(buf)
    marker.apply(buf, true, "a.lua")
    assert.are.equal("", winbar())
    local ns = vim.api.nvim_get_namespaces()["reviewer_nvim_viewed"]
    assert.are.equal(0, #vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, {}))
  end)
end)
