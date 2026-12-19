describe("reviewer-nvim.keymaps", function ()
  local km

  before_each(function ()
    package.loaded["reviewer-nvim.keymaps"] = nil
    km = require("reviewer-nvim.keymaps")
    require("reviewer-nvim.user_commands")
  end)

  after_each(function ()
    km.apply(nil)
  end)

  it("maps nothing when spec is nil or false", function ()
    km.apply(nil)
    km.apply(false)
    assert.same({}, km.mapped)
  end)

  it("maps an action to its command", function ()
    km.apply({ next = "<leader>zn" })
    local m = vim.fn.maparg("<leader>zn", "n", false, true)
    assert.truthy(m.rhs:find("ReviewChangeNext", 1, true))
    assert.truthy(m.desc:find("next", 1, true))
  end)

  it("removes previously applied maps when re-applied", function ()
    km.apply({ next = "<leader>zn" })
    km.apply({ prev = "<leader>zp" })
    assert.are.equal("", vim.fn.maparg("<leader>zn", "n"))
    assert.truthy(vim.fn.maparg("<leader>zp", "n"):find("ReviewChangePrev", 1, true))
  end)

  it("warns on unknown actions and keeps going", function ()
    local n = stub(vim, "notify")
    km.apply({ bogus = "<leader>zb", next = "<leader>zn" })
    assert.stub(n).was_called()
    assert.truthy(vim.fn.maparg("<leader>zn", "n"):find("ReviewChangeNext", 1, true))
    n:revert()
  end)

  it("every action points at a registered command", function ()
    local cmds = vim.api.nvim_get_commands({})
    for action, cmd in pairs(km.actions) do
      local name = cmd:match("(%S+)$") -- allow a leading modifier, e.g. "vertical ..."
      assert.is_not_nil(cmds[name], action .. " -> " .. cmd .. " is not a command")
    end
  end)

  it("waits until startup has finished, so <leader> uses the final mapleader", function ()
    local started = km._started
    km._started = function () return false end
    local leader = vim.g.mapleader
    vim.g.mapleader = nil                 -- setup() called before the config sets it
    km.apply({ next = "<leader>zn" })
    vim.g.mapleader = " "                 -- config sets it later in startup
    assert.are.equal("", vim.fn.maparg("\\zn", "n"))
    km._started = started
    vim.api.nvim_exec_autocmds("VimEnter", { group = "ReviewerNvimKeymaps" })
    assert.truthy(vim.fn.maparg(" zn", "n"):find("ReviewChangeNext", 1, true))
    assert.are.equal("", vim.fn.maparg("\\zn", "n"))
    km.apply(nil)
    vim.g.mapleader = leader
  end)

  it("setup() applies config.keymaps", function ()
    package.loaded["reviewer-nvim"] = nil
    local M = require("reviewer-nvim")
    M.setup({ keymaps = { statusline_unused = nil, comment = "<leader>zc" } })
    assert.truthy(vim.fn.maparg("<leader>zc", "n"):find("ReviewComment", 1, true))
    M.setup({})
    assert.are.equal("", vim.fn.maparg("<leader>zc", "n"))
  end)
end)
