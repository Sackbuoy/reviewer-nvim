describe("reviewer-nvim.pickers", function ()
  local pickers
  local config

  before_each(function ()
    package.loaded["reviewer-nvim.pickers"] = nil
    package.loaded["reviewer-nvim.config"] = nil
    package.loaded["reviewer-nvim.user_commands"] = {}
    pickers = require("reviewer-nvim.pickers")
    config = require("reviewer-nvim.config")
    config.setup({ picker = "native" })
  end)

  describe("module surface", function ()
    it("exports pick() as a function", function ()
      assert.is_function(pickers.pick)
    end)
  end)

  describe("M.pick() dispatcher", function ()
    it("raises an error when config.options.picker is an unknown string", function ()
      config.options.picker = "DNE"
      assert.has_error(function ()
        pickers.pick({}, function (selected) end)
      end)
    end)

    it("raises an error when config.options.picker is nil", function ()
      config.options.picker = nil
      assert.has_error(function ()
        pickers.pick({}, function (selected) end)
      end)
    end)

    it("dispatches to the native backend when picker = 'native'", function ()
      local s = stub(vim.ui, "select")
      pickers.pick({}, function (selected) end)
      assert.stub(s).was_called()
      s:revert()
    end)

    it("dispatches to the telescope backend when picker = 'telescope'", function ()
      local new_spy = spy.new(function () return { find = function () end } end)
      package.loaded["telescope.pickers"] = { new = new_spy }
      package.loaded["telescope.finders"] = { new_table = function () return {} end }
      package.loaded["telescope.config"] = { values = { generic_sorter = function () return {} end } }
      package.loaded["telescope.actions"] = {
        select_default = { replace = function () end },
        close = function () end
      }
      package.loaded["telescope.actions.state"] = { get_selected_entry = function () return { value = {} } end }

      config.options.picker = "telescope"
      pickers.pick({}, function (selected) end)
      assert.spy(new_spy).was_called()

      package.loaded["telescope.pickers"] = nil
      package.loaded["telescope.finders"] = nil
      package.loaded["telescope.config"] = nil
      package.loaded["telescope.actions"] = nil
      package.loaded["telescope.actions.state"] = nil
    end)

    it("dispatches to the fzf-lua backend when picker = 'fzf-lua'", function ()
      local fzf_exec_spy = spy.new(function () end)
      package.loaded["fzf-lua"] = { fzf_exec = fzf_exec_spy }

      config.options.picker = "fzf-lua"
      pickers.pick({}, function (selected) end)
      assert.spy(fzf_exec_spy).was_called()

      package.loaded["fzf-lua"] = nil
    end)
  end)

  describe("default display_fn", function ()
    it("uses item.title when no display_fn argument is provided", function ()
      local item = { title = "feat: dark mode" }
      local captured_opts
      local original = vim.ui.select
      vim.ui.select = function (_, opts, _) captured_opts = opts end
      pickers.pick({ item }, function (selected) end)
      vim.ui.select = original
      assert.are.equal("feat: dark mode", captured_opts.format_item(item))
    end)

    it("uses the supplied display_fn when one is provided", function ()
      local display_fn = function (item) return item.path end
      local captured_opts
      local original = vim.ui.select
      vim.ui.select = function (_, opts, _) captured_opts = opts end
      pickers.pick({}, function (selected) end, display_fn)
      vim.ui.select = original
      assert.are.equal(display_fn, captured_opts.format_item)
    end)

    it("does not error when items have no .title and a custom display_fn is given", function ()
      local s = stub(vim.ui, "select")
      assert.has_no_error(function ()
        pickers.pick({ { path = "src/foo.lua" } }, function (selected) end, function (item) return item.path end)
      end)
      s:revert()
    end)
  end)

  describe("native picker", function ()
    it("calls vim.ui.select with the items list", function ()
      local items = { { title = "a" }, { title = "b" } }
      local captured_items
      local original = vim.ui.select
      vim.ui.select = function (its, _, _) captured_items = its end
      pickers.pick(items, function (selected) end)
      vim.ui.select = original
      assert.are.equal(items, captured_items)
    end)

    it("passes prompt = 'Select' to vim.ui.select options", function ()
      local captured_opts
      local original = vim.ui.select
      vim.ui.select = function (_, opts, _) captured_opts = opts end
      pickers.pick({}, function (selected) end)
      vim.ui.select = original
      assert.are.equal("Select", captured_opts.prompt)
    end)

    it("calls on_select with the chosen item when a selection is made", function ()
      local item = { title = "chosen" }
      local on_select_spy = spy.new(function () end)
      local original = vim.ui.select
      vim.ui.select = function (_, _, cb) cb(item) end
      pickers.pick({ item }, on_select_spy)
      vim.ui.select = original
      assert.spy(on_select_spy).was_called_with(item)
    end)

    it("does not call on_select when the user cancels (selected is nil)", function ()
      local on_select_spy = spy.new(function () end)
      local original = vim.ui.select
      vim.ui.select = function (_, _, cb) cb(nil) end
      pickers.pick({}, on_select_spy)
      vim.ui.select = original
      assert.spy(on_select_spy).was_not_called()
    end)

    it("uses the display_fn as format_item in vim.ui.select options", function ()
      local display_fn = function (item) return item.path end
      local captured_opts
      local original = vim.ui.select
      vim.ui.select = function (_, opts, _) captured_opts = opts end
      pickers.pick({}, function (selected) end, display_fn)
      vim.ui.select = original
      assert.are.equal(display_fn, captured_opts.format_item)
    end)
  end)

  describe("telescope picker (stubbed)", function ()
    local items = { { title = "PR #1", id = 1 }, { title = "PR #2", id = 2 } }
    local new_spy
    local captured_finder_opts
    local captured_attach_mappings
    local captured_select_default_fn
    local close_spy

    before_each(function ()
      captured_finder_opts = nil
      captured_attach_mappings = nil
      captured_select_default_fn = nil

      close_spy = spy.new(function () end)
      new_spy = spy.new(function (_, picker_opts)
        captured_attach_mappings = picker_opts.attach_mappings
        return { find = function () end }
      end)

      package.loaded["telescope.pickers"] = { new = new_spy }
      package.loaded["telescope.finders"] = {
        new_table = function (opts)
          captured_finder_opts = opts
          return {}
        end
      }
      package.loaded["telescope.config"] = { values = { generic_sorter = function () return {} end } }
      package.loaded["telescope.actions"] = {
        select_default = {
          replace = function (_, fn) captured_select_default_fn = fn end
        },
        close = close_spy
      }
      package.loaded["telescope.actions.state"] = { get_selected_entry = function () return { value = items[1] } end }

      config.options.picker = "telescope"
    end)

    after_each(function ()
      package.loaded["telescope.pickers"] = nil
      package.loaded["telescope.finders"] = nil
      package.loaded["telescope.config"] = nil
      package.loaded["telescope.actions"] = nil
      package.loaded["telescope.actions.state"] = nil
    end)

    it("calls telescope.pickers.new() with a finder built from the items list", function ()
      pickers.pick(items, function (selected) end)
      assert.spy(new_spy).was_called()
      assert.are.equal(items, captured_finder_opts.results)
    end)

    it("calls on_select with the item from the selected entry on default action", function ()
      local on_select_spy = spy.new(function () end)
      pickers.pick(items, on_select_spy)
      -- attach_mappings is called by telescope internally; invoke it to
      -- register the select_default replacement, then fire it
      captured_attach_mappings("fake_buf", nil)
      captured_select_default_fn()
      assert.spy(on_select_spy).was_called_with(items[1])
    end)

    it("closes the telescope buffer before calling on_select", function ()
      local call_order = {}
      package.loaded["telescope.actions"].close = function ()
        table.insert(call_order, "close")
      end
      local on_select_spy = spy.new(function ()
        table.insert(call_order, "on_select")
      end)
      pickers.pick(items, on_select_spy)
      captured_attach_mappings("fake_buf", nil)
      captured_select_default_fn()
      assert.are.equal("close", call_order[1])
      assert.are.equal("on_select", call_order[2])
    end)
  end)

  describe("fzf-lua picker (stubbed)", function ()
    local fzf_exec_spy
    local captured_labels
    local captured_actions

    before_each(function ()
      captured_labels = nil
      captured_actions = nil

      fzf_exec_spy = spy.new(function (labels, opts)
        captured_labels = labels
        captured_actions = opts.actions
      end)

      package.loaded["fzf-lua"] = { fzf_exec = fzf_exec_spy }
      config.options.picker = "fzf-lua"
    end)

    after_each(function ()
      package.loaded["fzf-lua"] = nil
    end)

    it("calls fzf.fzf_exec with '<index>\\t<label>' entries (only the label is shown)", function ()
      local items = { { title = "PR #1" }, { title = "PR #2" } }
      pickers.pick(items, function (selected) end)
      assert.spy(fzf_exec_spy).was_called()
      assert.are.same({ "1\tPR #1", "2\tPR #2" }, captured_labels)
    end)

    it("calls on_select with the correct item when a label is chosen", function ()
      local item = { title = "PR #42" }
      local on_select_spy = spy.new(function () end)
      pickers.pick({ item }, on_select_spy)
      captured_actions["default"]({ "1\tPR #42" })
      assert.spy(on_select_spy).was_called_with(item)
    end)

    it("handles items whose display labels contain special characters", function ()
      local item = { title = "[feat] dark-mode (#42)" }
      local on_select_spy = spy.new(function () end)
      pickers.pick({ item }, on_select_spy)
      captured_actions["default"]({ "1\t[feat] dark-mode (#42)" })
      assert.spy(on_select_spy).was_called_with(item)
    end)
  end)

  describe("prompts and duplicate labels", function ()
    local config
    before_each(function ()
      config = require("reviewer-nvim.config")
      package.loaded["reviewer-nvim.pickers"] = nil
    end)
    after_each(function ()
      config.options.picker = "native"
      package.loaded["fzf-lua"] = nil
    end)

    it("native picker shows what is being picked", function ()
      config.options.picker = "native"
      local seen
      local s = stub(vim.ui, "select", function (_, opts) seen = opts.prompt end)
      require("reviewer-nvim.pickers").pick({ { title = "x" } }, function () end, nil, "Changed files")
      s:revert()
      assert.are.equal("Changed files", seen)
    end)

    it("fzf-lua returns the item that was picked even when labels repeat", function ()
      config.options.picker = "fzf-lua"
      local entries, opts
      package.loaded["fzf-lua"] = { fzf_exec = function (e, o) entries, opts = e, o end }
      local a, b = { title = "nit" }, { title = "nit" }
      local got
      require("reviewer-nvim.pickers").pick({ a, b }, function (item) got = item end, nil, "Discussions")
      assert.same({ "1\tnit", "2\tnit" }, entries)
      assert.are.equal("Discussions> ", opts.prompt)
      opts.actions.default({ entries[2] })
      assert.are.equal(b, got)
    end)
  end)
end)
