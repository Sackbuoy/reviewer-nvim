describe("reviewer-nvim", function()
  it("runs inside neovim, so vim API is available", function()
    assert.is_table(vim.api)
    assert.is_function(vim.api.nvim_create_buf)
  end)

  it("can be required without errors", function()
    local ok, mod = pcall(require, "reviewer-nvim")
    assert.is_true(ok, tostring(mod))
    assert.is_table(mod)
  end)

  it("exposes the expected public API surface", function()
    local ok, mod = pcall(require, "reviewer-nvim")
    assert.is_true(ok, tostring(mod))

    -- Navigation
    assert.is_function(mod.next_file)
    assert.is_function(mod.prev_file)
    assert.is_function(mod.next_discussion)
    assert.is_function(mod.prev_discussion)
    assert.is_function(mod.next_change)
    assert.is_function(mod.prev_change)
    assert.is_function(mod.select_review_change)

    -- Review loading / selection
    assert.is_function(mod.load_review)
    assert.is_function(mod.select_review)
    assert.is_function(mod.list_reviews)

    -- File / discussion openers
    assert.is_function(mod.open_review_file)
    assert.is_function(mod.open_review_discussion)
    assert.is_function(mod.open_review_description)
    assert.is_function(mod.open_discussion)

    -- Target-branch helpers
    assert.is_function(mod.open_file_on_target_branch)
    assert.is_function(mod.open_target_file_vsplit)
    assert.is_function(mod.open_target_file_split)
    assert.is_function(mod.open_target_file_tab)

    -- Discussion openers
    assert.is_function(mod.open_discussion_split)
    assert.is_function(mod.open_discussion_vsplit)

    -- setup
    assert.is_function(mod.setup)

    -- cli_test_func is only defined in debug mode – not part of the public API
    -- assert.is_function(mod.cli_test_func)  -- do NOT assert on debug-only symbols
  end)
end)
