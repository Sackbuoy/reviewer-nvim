local COMMANDS = {
  "ReviewSelect", "ReviewFileSelect", "ReviewDiscussionSelect", "ReviewDescription",
  "ReviewDiscussionOpen", "ReviewFileTarget",
  "ReviewChangeSelect", "ReviewChangeNext", "ReviewChangePrev",
  "ReviewFileNext", "ReviewFilePrev", "ReviewDiscussionNext", "ReviewDiscussionPrev",
  "ReviewSubmit", "ReviewApprove",
  "ReviewFileViewed", "ReviewFileNextUnviewed", "ReviewComment", "Review",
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

    it("registers ReviewDiscussionOpen", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewDiscussionOpen"])
    end)

    it("registers ReviewFileTarget", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewFileTarget"])
    end)

    it("no longer registers the old duplicate commands", function ()
      local cmds = vim.api.nvim_get_commands({})
      for _, n in ipairs({ "ReviewNext", "ReviewPrev",
        "ReviewDiscussionOpenSplit", "ReviewDiscussionOpenVsplit",
        "ReviewFileTargetVsplit", "ReviewFileTargetSplit", "ReviewFileTargetTab" }) do
        assert.is_nil(cmds[n], n)
      end
    end)

    it("registers ReviewFileNext", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewFileNext"])
    end)

    it("registers ReviewFilePrev", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewFilePrev"])
    end)

    it("registers ReviewDiscussionNext", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewDiscussionNext"])
    end)

    it("registers ReviewDiscussionPrev", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewDiscussionPrev"])
    end)

    it("registers ReviewSubmit", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewSubmit"])
    end)

    it("registers ReviewApprove", function ()
      assert.is_not_nil(vim.api.nvim_get_commands({})["ReviewApprove"])
    end)
  end)

  describe("command metadata", function ()
    it("all registered commands accept no arguments (nargs = '0')", function ()
      local cmds = vim.api.nvim_get_commands({})
      for _, name in ipairs(COMMANDS) do
        -- :Review takes an optional subcommand
        local expected = name == "Review" and "?" or "0"
        assert.are.equal(expected, cmds[name].nargs, name .. " nargs")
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

    it("ReviewFileNext calls next_file()", function ()
      vim.cmd("ReviewFileNext")
      assert.spy(mock.next_file).was_called()
    end)

    it("ReviewFilePrev calls prev_file()", function ()
      vim.cmd("ReviewFilePrev")
      assert.spy(mock.prev_file).was_called()
    end)

    it("ReviewDiscussionNext calls next_discussion()", function ()
      vim.cmd("ReviewDiscussionNext")
      assert.spy(mock.next_discussion).was_called()
    end)

    it("ReviewDiscussionPrev calls prev_discussion()", function ()
      vim.cmd("ReviewDiscussionPrev")
      assert.spy(mock.prev_discussion).was_called()
    end)

    it("ReviewFileTarget calls open_file_on_target_branch()", function ()
      vim.cmd("ReviewFileTarget")
      assert.spy(mock.open_file_on_target_branch).was_called()
      assert.spy(mock.open_target_file_vsplit).was_not_called()
    end)

    it(":vertical / :horizontal / :tab ReviewFileTarget pick the layout", function ()
      vim.cmd("vertical ReviewFileTarget")
      assert.spy(mock.open_target_file_vsplit).was_called()
      vim.cmd("horizontal ReviewFileTarget")
      assert.spy(mock.open_target_file_split).was_called()
      vim.cmd("tab ReviewFileTarget")
      assert.spy(mock.open_target_file_tab).was_called()
      assert.spy(mock.open_file_on_target_branch).was_not_called()
    end)

    it(":Review keeps modifiers when dispatching", function ()
      vim.cmd("vertical Review base")
      assert.spy(mock.open_target_file_vsplit).was_called()
    end)

    it("ReviewDiscussionOpen without modifiers opens the popup", function ()
      vim.cmd("ReviewDiscussionOpen")
      assert.spy(mock.open_discussion).was_called()
      assert.spy(mock.open_discussion_split).was_not_called()
      assert.spy(mock.open_discussion_vsplit).was_not_called()
    end)

    it("ReviewDiscussionOpen passes the current cursor line to open_discussion()", function ()
      local bufnr = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "a", "b", "c", "d", "e" })
      vim.api.nvim_win_set_buf(0, bufnr)
      vim.api.nvim_win_set_cursor(0, { 3, 0 })
      vim.cmd("ReviewDiscussionOpen")
      assert.spy(mock.open_discussion).was_called_with(3)
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end)

    it(":horizontal ReviewDiscussionOpen passes the current cursor line to open_discussion_split()", function ()
      local bufnr = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "a", "b", "c", "d", "e" })
      vim.api.nvim_win_set_buf(0, bufnr)
      vim.api.nvim_win_set_cursor(0, { 4, 0 })
      vim.cmd("horizontal ReviewDiscussionOpen")
      assert.spy(mock.open_discussion_split).was_called_with(4)
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end)

    it(":vertical ReviewDiscussionOpen passes the current cursor line to open_discussion_vsplit()", function ()
      local bufnr = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "a", "b", "c", "d", "e" })
      vim.api.nvim_win_set_buf(0, bufnr)
      vim.api.nvim_win_set_cursor(0, { 2, 0 })
      vim.cmd("vertical ReviewDiscussionOpen")
      assert.spy(mock.open_discussion_vsplit).was_called_with(2)
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end)
  end)

  describe(":Review dispatcher", function ()
    it("completes subcommands by prefix", function ()
      local c = vim.fn.getcompletion("Review ne", "cmdline")
      assert.same({ "next" }, c)
    end)

    it("lists all subcommands for an empty argument", function ()
      local c = vim.fn.getcompletion("Review ", "cmdline")
      assert.truthy(vim.tbl_contains(c, "select"))
      assert.truthy(vim.tbl_contains(c, "viewed"))
      assert.truthy(vim.tbl_contains(c, "comment"))
    end)

    it("dispatches to the matching command", function ()
      local called = false
      vim.api.nvim_create_user_command("ReviewChangeNext", function () called = true end, {})
      vim.cmd("Review next")
      assert.is_true(called)
    end)

    it("reports unknown subcommands", function ()
      local n = stub(vim, "notify")
      vim.cmd("Review nonsense")
      assert.stub(n).was_called()
      n:revert()
    end)

    it("prints usage without arguments", function ()
      local n = stub(vim, "notify")
      vim.cmd("Review")
      assert.stub(n).was_called()
      n:revert()
    end)
  end)
end)
