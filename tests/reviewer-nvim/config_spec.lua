describe("reviewer-nvim.config", function ()
  local config

  before_each(function ()
    -- Bust the require cache so every test gets a clean module state.
    package.loaded["reviewer-nvim.config"] = nil
    -- user_commands is side-effectfully required by setup(); stub it out so
    -- we don't need the full plugin initialised for config tests.
    package.loaded["reviewer-nvim.user_commands"] = {}
    config = require("reviewer-nvim.config")
  end)

  describe("defaults", function ()
    it("enabled is true by default", function ()
      assert.is_true(config.defaults.enabled)
    end)

    it("picker defaults to 'native'", function ()
      assert.are.equal("native", config.defaults.picker)
    end)

    it("log_level defaults to 'info'", function ()
      assert.are.equal("info", config.defaults.log_level)
    end)

    it("popup.max_width defaults to 80", function ()
      assert.are.equal(80, config.defaults.popup.max_width)
    end)

    it("popup.max_height defaults to 20", function ()
      assert.are.equal(20, config.defaults.popup.max_height)
    end)

    it("popup.wrap defaults to true", function ()
      assert.is_true(config.defaults.popup.wrap)
    end)
  end)

  describe("initial options", function ()
    it("options matches defaults before setup() is called", function ()
      assert.are.same(config.defaults, config.options)
    end)

    it("options is a distinct table from defaults (deep copy)", function ()
      assert.are_not.equal(config.defaults, config.options)
    end)

    it("options.popup is a distinct table from defaults.popup", function ()
      assert.are_not.equal(config.defaults.popup, config.options.popup)
    end)
  end)

  describe("setup() with no arguments", function ()
    before_each(function ()
      config.setup()
    end)

    it("keeps enabled = true", function ()
      assert.is_true(config.options.enabled)
    end)

    it("keeps picker = 'native'", function ()
      assert.are.equal("native", config.options.picker)
    end)

    it("keeps popup.max_width = 80", function ()
      assert.are.equal(80, config.options.popup.max_width)
    end)
  end)

  describe("setup() merges top-level scalars", function ()
    it("overrides picker", function ()
      config.setup({ picker = "telescope" })
      assert.are.equal("telescope", config.options.picker)
    end)

    it("overrides log_level", function ()
      config.setup({ log_level = "debug" })
      assert.are.equal("debug", config.options.log_level)
    end)

    it("overrides enabled", function ()
      config.setup({ enabled = false })
      assert.is_false(config.options.enabled)
    end)

    it("does not clobber defaults table itself", function ()
      config.setup({ picker = "fzf-lua" })
      -- defaults.picker must remain 'native'
      assert.are.equal("native", config.defaults.picker)
    end)
  end)

  describe("setup() deep-merges popup config", function ()
    it("overrides popup.max_width while keeping other popup keys", function ()
      config.setup({ popup = { max_width = 120 } })
      assert.are.equal(120, config.options.popup.max_width)
      assert.are.equal(20, config.options.popup.max_height) -- unchanged
      assert.is_true(config.options.popup.wrap) -- unchanged
    end)

    it("overrides popup.wrap to false while keeping dimensions", function ()
      config.setup({ popup = { wrap = false } })
      assert.is_false(config.options.popup.wrap)
      assert.are.equal(80, config.options.popup.max_width)
      assert.are.equal(20, config.options.popup.max_height)
    end)

    it("overrides multiple popup keys at once", function ()
      config.setup({ popup = { max_width = 60, max_height = 10, wrap = false } })
      assert.are.equal(60, config.options.popup.max_width)
      assert.are.equal(10, config.options.popup.max_height)
      assert.is_false(config.options.popup.wrap)
    end)

    it("does not mutate defaults.popup", function ()
      config.setup({ popup = { max_width = 200 } })
      assert.are.equal(80, config.defaults.popup.max_width)
    end)
  end)

  describe("successive setup() calls", function ()
    it("second call re-applies force merge from defaults", function ()
      config.setup({ picker = "telescope" })
      assert.are.equal("telescope", config.options.picker)

      -- A second call with a different picker should win
      config.setup({ picker = "fzf-lua" })
      assert.are.equal("fzf-lua", config.options.picker)
    end)

    it("second call with no override restores defaults for that key", function ()
      -- vim.tbl_deep_extend("force", defaults, opts) means a key absent from
      -- opts falls back to the defaults value, not the previous options value.
      config.setup({ picker = "telescope" })
      config.setup({}) -- no picker override
      assert.are.equal("native", config.options.picker)
    end)
  end)
end)

describe("reviewer-nvim.config viewed default", function ()
  it("does not auto-mark files viewed unless asked", function ()
    package.loaded["reviewer-nvim.config"] = nil
    assert.is_false(require("reviewer-nvim.config").defaults.mark_viewed_on_open)
  end)
end)
