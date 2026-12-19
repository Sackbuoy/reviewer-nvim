describe(":checkhealth reviewer-nvim", function ()
  -- :checkhealth finds health.lua through the runtimepath, which busted
  -- doesn't set up (it only extends package.path).
  setup(function () vim.opt.runtimepath:prepend(vim.fn.getcwd()) end)
  local function run()
    require("reviewer-nvim.config").setup({})
    vim.cmd("checkhealth reviewer-nvim")
    local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
    vim.cmd("bwipeout!")
    return text
  end

  it("reports the native library, setup and picker", function ()
    local text = run()
    assert.truthy(text:find("native library loaded", 1, true))
    assert.truthy(text:find("commands are registered", 1, true))
    assert.truthy(text:find("picker: native", 1, true))
  end)

  it("flags a configured picker that isn't installed", function ()
    require("reviewer-nvim.config").setup({ picker = "fzf-lua" })
    package.loaded["fzf-lua"] = nil
    vim.cmd("checkhealth reviewer-nvim")
    local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
    vim.cmd("bwipeout!")
    require("reviewer-nvim.config").setup({})
    assert.truthy(text:find('picker is "fzf-lua" but fzf-lua is not installed', 1, true))
  end)
end)
