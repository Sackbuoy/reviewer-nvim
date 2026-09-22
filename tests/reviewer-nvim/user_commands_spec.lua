local COMMANDS = {
  "ReviewSelect", "ReviewFileSelect", "ReviewDiscussionSelect", "ReviewDescription",
  "ReviewShowCurrentLineDiscussion", "ReviewShowCurrentLineDiscussionSplit", "ReviewShowCurrentLineDiscussionVsplit",
  "ReviewShowTargetFile", "ReviewShowTargetFileVsplit", "ReviewShowTargetFileSplit", "ReviewShowTargetFileTab",
  "ReviewNextFile", "ReviewPrevFile", "ReviewNextDiscussion", "ReviewPrevDiscussion",
}

describe("reviewer-nvim.user_commands", function ()
  before_each(function ()
    package.loaded["reviewer-nvim.user_commands"] = nil
    require("reviewer-nvim.user_commands")
  end)

  describe("command registration", function ()
    it("registers ReviewSelect", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewSelect"])
    end)

    it("registers ReviewFileSelect", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewFileSelect"])
    end)

    it("registers ReviewDiscussionSelect", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewDiscussionSelect"])
    end)

    it("registers ReviewDescription", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewDescription"])
    end)

    it("registers ReviewShowCurrentLineDiscussion", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewShowCurrentLineDiscussion"])
    end)

    it("registers ReviewShowCurrentLineDiscussionSplit", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewShowCurrentLineDiscussionSplit"])
    end)

    it("registers ReviewShowCurrentLineDiscussionVsplit", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewShowCurrentLineDiscussionVsplit"])
    end)

    it("registers ReviewShowTargetFile", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewShowTargetFile"])
    end)

    it("registers ReviewShowTargetFileVsplit", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewShowTargetFileVsplit"])
    end)

    it("registers ReviewShowTargetFileSplit", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewShowTargetFileSplit"])
    end)

    it("registers ReviewShowTargetFileTab", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewShowTargetFileTab"])
    end)

    it("registers ReviewNextFile", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewNextFile"])
    end)

    it("registers ReviewPrevFile", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewPrevFile"])
    end)

    it("registers ReviewNextDiscussion", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewNextDiscussion"])
    end)

    it("registers ReviewPrevDiscussion", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewPrevDiscussion"])
    end)
  end)

  describe("command metadata", function ()
    it("all registered commands accept no arguments (nargs = '0')", function ()
      local cmds = vim.api.nvim_get_commands({})
      for _, name in ipairs(COMMANDS) do
        assert.are.equal("0", cmds[name].nargs, name .. " should have nargs = '0'")
      end
    end)

    it("no registered command requires a bang", function ()
      local cmds = vim.api.nvim_get_commands({})
      for _, name in ipairs(COMMANDS) do
        assert.is_false(cmds[name].bang, name .. " should not require a bang")
      end
    end)

    it("all command names start with 'Review'", function ()
      for _, name in ipairs(COMMANDS) do
        assert.truthy(name:sub(1, 6) == "Review", name .. " does not start with 'Review'")
      end
    end)
  end)

  describe("command delegation", function ()
    local mock

    before_each(function ()
      mock = {
        select_review              = spy.new(function () end),
        select_review_file         = spy.new(function () end),
        select_review_discussion   = spy.new(function () end),
        open_file_on_target_branch = spy.new(function () end),
        open_target_file_vsplit    = spy.new(function () end),
        open_target_file_split     = spy.new(function () end),
        open_target_file_tab       = spy.new(function () end),
        next_file                  = spy.new(function () end),
        prev_file                  = spy.new(function () end),
        next_discussion            = spy.new(function () end),
        prev_discussion            = spy.new(function () end),
        open_discussion            = spy.new(function () end),
        open_discussion_split      = spy.new(function () end),
        open_discussion_vsplit     = spy.new(function () end),
      }
      package.loaded["reviewer-nvim"] = mock
    end)

    after_each(function ()
      package.loaded["reviewer-nvim"] = nil
    end)

    it("ReviewSelect calls select_review()", function ()
      vim.cmd("ReviewSelect")
      assert.spy(mock.select_review).was_called()
    end)

    it("ReviewFileSelect calls select_review_file()", function ()
      vim.cmd("ReviewFileSelect")
      assert.spy(mock.select_review_file).was_called()
    end)

    it("ReviewDiscussionSelect calls select_review_discussion()", function ()
      vim.cmd("ReviewDiscussionSelect")
      assert.spy(mock.select_review_discussion).was_called()
    end)

    it("ReviewNextFile calls next_file()", function ()
      vim.cmd("ReviewNextFile")
      assert.spy(mock.next_file).was_called()
    end)

    it("ReviewPrevFile calls prev_file()", function ()
      vim.cmd("ReviewPrevFile")
      assert.spy(mock.prev_file).was_called()
    end)

    it("ReviewNextDiscussion calls next_discussion()", function ()
      vim.cmd("ReviewNextDiscussion")
      assert.spy(mock.next_discussion).was_called()
    end)

    it("ReviewPrevDiscussion calls prev_discussion()", function ()
      vim.cmd("ReviewPrevDiscussion")
      assert.spy(mock.prev_discussion).was_called()
    end)

    it("ReviewShowTargetFile calls open_file_on_target_branch()", function ()
      vim.cmd("ReviewShowTargetFile")
      assert.spy(mock.open_file_on_target_branch).was_called()
    end)

    it("ReviewShowCurrentLineDiscussion passes the current cursor line to open_discussion()", function ()
      local bufnr = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "a", "b", "c", "d", "e" })
      vim.api.nvim_win_set_buf(0, bufnr)
      vim.api.nvim_win_set_cursor(0, { 3, 0 })
      vim.cmd("ReviewShowCurrentLineDiscussion")
      assert.spy(mock.open_discussion).was_called_with(3)
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end)

    it("ReviewShowCurrentLineDiscussionSplit passes the current cursor line to open_discussion_split()", function ()
      local bufnr = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "a", "b", "c", "d", "e" })
      vim.api.nvim_win_set_buf(0, bufnr)
      vim.api.nvim_win_set_cursor(0, { 4, 0 })
      vim.cmd("ReviewShowCurrentLineDiscussionSplit")
      assert.spy(mock.open_discussion_split).was_called_with(4)
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end)

    it("ReviewShowCurrentLineDiscussionVsplit passes the current cursor line to open_discussion_vsplit()", function ()
      local bufnr = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "a", "b", "c", "d", "e" })
      vim.api.nvim_win_set_buf(0, bufnr)
      vim.api.nvim_win_set_cursor(0, { 2, 0 })
      vim.cmd("ReviewShowCurrentLineDiscussionVsplit")
      assert.spy(mock.open_discussion_vsplit).was_called_with(2)
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end)
  end)
end)
