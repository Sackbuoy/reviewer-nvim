-- Behaviour tests for the review workflow helpers added on top of init.lua:
-- auto-decoration of review files, viewed tracking, smart next/prev,
-- statusline, file labels and discussion indicator refresh.

describe("reviewer-nvim (workflow)", function ()
  local M, state, viewed, hl_stub, ind_stub, notify_stub

  local FILE_A = "lua/reviewer-nvim/config.lua"
  local FILE_B = "lua/reviewer-nvim/state.lua"
  local FILE_C = "lua/reviewer-nvim/viewed.lua"

  local function diff_with(hunks)
    return {
      added_lines = {}, deleted_at = {}, changed_ranges = {},
      deleted_lines = {}, old_changed_ranges = {},
      hunk_starts = hunks or {}, hunk_contexts = {},
    }
  end

  local function make_review(diffs, extra)
    extra = extra or {}
    local r = {
      review_id = 7, title = "t", description = "d", source_branch = "s",
      set_comments = function () end,
      set_discussions = function () end,
      set_changed_files = function () end,
      get_comments = function () return {} end,
      get_discussions = function () return extra.discussions or {} end,
      get_changed_files = function () return extra.files or {} end,
      get_discussions_map = function () return {} end,
      fetch_file_diff = function (_, path) return diffs[path] or diff_with({}) end,
      fetch_mr_file_diff = function (_, path) return diffs[path] or diff_with({}) end,
      fetch_target_file_content = function () return "old1\nold2\nold3" end,
      refresh_base = spy.new(function () return true end),
    }
    return r
  end

  local function load(diffs, extra)
    local review = make_review(diffs, extra)
    M.load_review(review)
    return review
  end

  local files = { { path = FILE_A }, { path = FILE_B }, { path = FILE_C } }

  before_each(function ()
    hl_stub  = { apply = spy.new(function () end), apply_target = spy.new(function () end), clear = spy.new(function () end) }
    ind_stub = { apply = spy.new(function () end), clear = spy.new(function () end) }
    package.loaded["reviewer-nvim.ui.highlights"] = hl_stub
    package.loaded["reviewer-nvim.ui.indicators"] = ind_stub
    package.loaded["reviewer-nvim.viewed"] = nil
    package.loaded["reviewer-nvim.ui.target_file"] = nil
    package.loaded["reviewer-nvim"] = nil
    M = require("reviewer-nvim")
    viewed = require("reviewer-nvim.viewed")
    state = require("reviewer-nvim.state")
    state.review, state.comments, state.discussions, state.files, state.hunk_starts = nil, nil, nil, nil, nil
    require("reviewer-nvim.config").options.mark_viewed_on_open = true
    notify_stub = stub(vim, "notify")
  end)

  after_each(function ()
    notify_stub:revert()
    vim.cmd("silent! tabonly")
    vim.cmd("silent! only")
    pcall(vim.api.nvim_del_augroup_by_name, "ReviewerNvimDecorate")
    package.loaded["reviewer-nvim.ui.highlights"] = nil
    package.loaded["reviewer-nvim.ui.indicators"] = nil
  end)

  describe("load_review()", function ()
    it("refreshes the diff base", function ()
      local r = load({}, { files = files })
      assert.spy(r.refresh_base).was_called()
    end)

    it("works with reviews that have no refresh_base", function ()
      local r = make_review({}, { files = files })
      r.refresh_base = nil
      assert.has_no.errors(function () M.load_review(r) end)
    end)

    it("does not fail when refresh_base errors", function ()
      local r = make_review({}, { files = files })
      r.refresh_base = function () error("offline") end
      assert.has_no.errors(function () M.load_review(r) end)
    end)

    it("clears viewed state from the previous review", function ()
      load({}, { files = files })
      viewed.mark(FILE_A)
      load({}, { files = files })
      assert.is_false(viewed.is_viewed(FILE_A))
    end)
  end)

  describe("decorate_buffer()", function ()
    it("returns false without an active review", function ()
      vim.cmd("edit " .. FILE_A)
      assert.is_false(M.decorate_buffer(0))
      assert.spy(hl_stub.apply).was_not_called()
    end)

    it("decorates a buffer holding a review file and records hunks", function ()
      load({ [FILE_A] = diff_with({ 3, 9 }) }, { files = files })
      vim.cmd("edit " .. FILE_A)
      hl_stub.apply:clear()
      assert.is_true(M.decorate_buffer(0))
      assert.spy(hl_stub.apply).was_called()
      assert.spy(ind_stub.apply).was_called()
      assert.same({ 3, 9 }, state.get_hunk_starts())
    end)

    it("ignores files that are not part of the review", function ()
      load({}, { files = { { path = FILE_B } } })
      vim.cmd("edit " .. FILE_A)
      hl_stub.apply:clear()
      assert.is_false(M.decorate_buffer(0))
      assert.spy(hl_stub.apply).was_not_called()
    end)

    it("ignores reviewer:// buffers", function ()
      load({}, { files = files })
      vim.cmd("enew")
      vim.api.nvim_buf_set_name(0, "reviewer://target/" .. FILE_A)
      assert.is_false(M.decorate_buffer(0))
    end)

    it("returns false when the diff cannot be fetched", function ()
      local r = load({}, { files = files })
      r.fetch_file_diff = function () error("git exploded") end
      vim.cmd("edit " .. FILE_A)
      assert.is_false(M.decorate_buffer(0))
    end)

    it("runs automatically when entering a review file by any route", function ()
      load({ [FILE_A] = diff_with({ 5 }) }, { files = files })
      vim.cmd("enew")
      hl_stub.apply:clear()
      vim.cmd("edit " .. FILE_A) -- e.g. what LSP go-to-definition does
      assert.spy(hl_stub.apply).was_called()
      assert.same({ 5 }, state.get_hunk_starts())
    end)

    it("does not auto-decorate non-review files", function ()
      load({}, { files = { { path = FILE_B } } })
      vim.cmd("enew")
      hl_stub.apply:clear()
      vim.cmd("edit " .. FILE_A)
      assert.spy(hl_stub.apply).was_not_called()
    end)
  end)

  describe("viewed tracking", function ()
    it("open_review_file marks the file viewed", function ()
      local r = load({}, { files = files })
      M.open_review_file(r, files[2])
      assert.is_true(viewed.is_viewed(FILE_B))
    end)

    it("respects mark_viewed_on_open = false", function ()
      require("reviewer-nvim.config").options.mark_viewed_on_open = false
      local r = load({}, { files = files })
      M.open_review_file(r, files[2])
      assert.is_false(viewed.is_viewed(FILE_B))
    end)

    it("toggle_viewed flips the current file", function ()
      load({}, { files = files })
      vim.cmd("edit " .. FILE_A)
      M.toggle_viewed()
      assert.is_true(viewed.is_viewed(FILE_A))
      M.toggle_viewed()
      assert.is_false(viewed.is_viewed(FILE_A))
    end)

    it("toggle_viewed warns when the buffer is not a review file", function ()
      load({}, { files = { { path = FILE_B } } })
      vim.cmd("edit " .. FILE_A)
      M.toggle_viewed()
      assert.stub(notify_stub).was_called()
      assert.is_false(viewed.is_viewed(FILE_A))
    end)

    it("toggle_viewed warns without a review", function ()
      M.toggle_viewed()
      assert.stub(notify_stub).was_called_with("reviewer: no active review", vim.log.levels.WARN)
    end)

    it("next_unviewed_file opens the first unviewed file", function ()
      local r = load({}, { files = files })
      viewed.mark(FILE_A)
      M.open_review_file = spy.new(function () end)
      vim.cmd("edit " .. FILE_A)
      M.next_unviewed_file()
      assert.spy(M.open_review_file).was_called_with(r, files[2])
    end)

    it("next_unviewed_file skips viewed files", function ()
      local r = load({}, { files = files })
      viewed.mark(FILE_B)
      M.open_review_file = spy.new(function () end)
      vim.cmd("edit " .. FILE_A)
      M.next_unviewed_file()
      assert.spy(M.open_review_file).was_called_with(r, files[3])
    end)

    it("next_unviewed_file reports when everything is viewed", function ()
      load({}, { files = files })
      for _, f in ipairs(files) do viewed.mark(f.path) end
      M.open_review_file = spy.new(function () end)
      M.next_unviewed_file()
      assert.spy(M.open_review_file).was_not_called()
      assert.stub(notify_stub).was_called()
    end)
  end)

  describe("file_label()", function ()
    it("shows additions and deletions", function ()
      load({}, { files = files })
      assert.truthy(M.file_label({ path = "x.lua", additions = 4, deletions = 2 }):find("[+4/-2] x.lua", 1, true))
    end)

    it("shows deletions (regression: used to always print 0)", function ()
      assert.truthy(M.file_label({ path = "x", additions = 0, deletions = 9 }):find("-9", 1, true))
    end)

    it("marks viewed files", function ()
      viewed.mark("x.lua")
      assert.truthy(M.file_label({ path = "x.lua", additions = 1, deletions = 1 }):find("✓", 1, true))
      assert.is_nil(M.file_label({ path = "y.lua", additions = 1, deletions = 1 }):find("✓", 1, true))
    end)
  end)

  describe("statusline()", function ()
    it("is empty without a review", function ()
      assert.are.equal("", M.statusline())
    end)

    it("shows id and viewed progress", function ()
      load({}, { files = files })
      vim.cmd("enew")
      viewed.mark(FILE_A)
      assert.are.equal("#7 1/3 viewed", M.statusline())
    end)

    it("includes the discussion count when there are discussions", function ()
      load({}, { files = files, discussions = { { path = FILE_A, line = 1, comments = {} } } })
      assert.truthy(M.statusline():find("💬 1", 1, true))
    end)
  end)

  describe("next_change() / prev_change()", function ()
    local function put_cursor(n)
      vim.api.nvim_win_set_cursor(0, { n, 0 })
    end

    before_each(function ()
      M.open_review_file = spy.new(function (_, f)
        vim.cmd("edit " .. f.path)
        local r = state.get_review()
        state.set_hunk_starts(r:fetch_file_diff(f.path).hunk_starts)
      end)
      require("reviewer-nvim.config").options.cross_file_navigation = true
    end)

    after_each(function ()
      require("reviewer-nvim.config").options.cross_file_navigation = false
    end)

    describe("with cross_file_navigation = false (default)", function ()
      before_each(function ()
        require("reviewer-nvim.config").options.cross_file_navigation = false
      end)

      it("is the default", function ()
        assert.is_false(require("reviewer-nvim.config").defaults.cross_file_navigation)
      end)

      it("next() stays on the last change of the file and says so", function ()
        load({ [FILE_A] = diff_with({ 2 }), [FILE_B] = diff_with({ 4 }) }, { files = files })
        vim.cmd("edit " .. FILE_A)
        put_cursor(2)
        M.next_change()
        assert.spy(M.open_review_file).was_not_called()
        assert.are.equal(2, vim.api.nvim_win_get_cursor(0)[1])
        assert.stub(notify_stub).was_called_with(
          "reviewer: reached the last change in this file (:ReviewFileNext for the next file)",
          vim.log.levels.INFO)
      end)

      it("next() still moves within the file", function ()
        load({ [FILE_A] = diff_with({ 2, 6 }) }, { files = files })
        vim.cmd("edit " .. FILE_A)
        put_cursor(2)
        M.next_change()
        assert.are.equal(6, vim.api.nvim_win_get_cursor(0)[1])
      end)

      it("prev() stays on the first change of the file and says so", function ()
        load({ [FILE_A] = diff_with({ 2 }), [FILE_B] = diff_with({ 3 }) }, { files = files })
        vim.cmd("edit " .. FILE_B)
        put_cursor(3)
        M.prev_change()
        assert.spy(M.open_review_file).was_not_called()
        assert.stub(notify_stub).was_called_with(
          "reviewer: reached the first change in this file (:ReviewFilePrev for the previous file)",
          vim.log.levels.INFO)
      end)

      it("reports a file without changes", function ()
        load({ [FILE_A] = diff_with({}) }, { files = files })
        vim.cmd("edit " .. FILE_A)
        M.next_change()
        assert.stub(notify_stub).was_called_with(
          "reviewer: no changes in this file (:ReviewFileNext for the next file)",
          vim.log.levels.INFO)
      end)
    end)

    it("warns without a review", function ()
      M.next_change()
      assert.stub(notify_stub).was_called_with("reviewer: no active review", vim.log.levels.WARN)
      M.prev_change()
      assert.stub(notify_stub).was_called_with("reviewer: no active review", vim.log.levels.WARN)
    end)

    it("next() moves to the next hunk in the same file", function ()
      load({ [FILE_A] = diff_with({ 2, 6 }) }, { files = files })
      vim.cmd("edit " .. FILE_A)
      put_cursor(2)
      M.next_change()
      assert.are.equal(6, vim.api.nvim_win_get_cursor(0)[1])
      assert.spy(M.open_review_file).was_not_called()
    end)

    it("next() continues into the first change of the next file", function ()
      local r = load({ [FILE_A] = diff_with({ 2 }), [FILE_B] = diff_with({ 4 }) }, { files = files })
      vim.cmd("edit " .. FILE_A)
      put_cursor(2)
      M.next_change()
      assert.spy(M.open_review_file).was_called_with(r, files[2])
      assert.are.equal(4, vim.api.nvim_win_get_cursor(0)[1])
    end)

    it("next() stops at the end of the review", function ()
      load({ [FILE_C] = diff_with({ 1 }) }, { files = files })
      vim.cmd("edit " .. FILE_C)
      M.next_change()
      assert.spy(M.open_review_file).was_not_called()
      assert.stub(notify_stub).was_called()
    end)

    it("prev() moves to the previous hunk in the same file", function ()
      load({ [FILE_A] = diff_with({ 2, 6 }) }, { files = files })
      vim.cmd("edit " .. FILE_A)
      put_cursor(6)
      M.prev_change()
      assert.are.equal(2, vim.api.nvim_win_get_cursor(0)[1])
    end)

    it("prev() goes to the last change of the previous file", function ()
      local r = load({ [FILE_A] = diff_with({ 2, 7 }), [FILE_B] = diff_with({ 3 }) }, { files = files })
      vim.cmd("edit " .. FILE_B)
      put_cursor(3)
      M.prev_change()
      assert.spy(M.open_review_file).was_called_with(r, files[1])
      assert.are.equal(7, vim.api.nvim_win_get_cursor(0)[1])
    end)

    it("prev() stops at the start of the review", function ()
      load({ [FILE_A] = diff_with({ 2 }) }, { files = files })
      vim.cmd("edit " .. FILE_A)
      put_cursor(2)
      M.prev_change()
      assert.spy(M.open_review_file).was_not_called()
      assert.stub(notify_stub).was_called()
    end)
  end)

  describe("navigation cursor sync", function ()
    it("next_file continues from a file opened by other means", function ()
      local r = load({}, { files = files })
      M.open_review_file(r, files[2])      -- user jumped to file 2 via picker
      local opened = {}
      M.open_review_file = function (_, f) table.insert(opened, f.path) end
      M.next_file()
      assert.same({ FILE_C }, opened)
    end)
  end)

  describe("discussion creation", function ()
    it("refreshes indicators on the file buffer", function ()
      local r = load({}, { files = files, discussions = {} })
      r.create_discussion = function () return "new-id" end
      vim.cmd("edit " .. FILE_A)
      local file_buf = vim.api.nvim_get_current_buf()
      M.comment()
      -- now in the popup buffer; type a reply
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "> hello" })
      ind_stub.apply:clear()
      M.submit()
      assert.spy(ind_stub.apply).was_called()
      local args = ind_stub.apply.calls[1].vals
      assert.are.equal(file_buf, args[1])
      assert.are.equal(1, #args[2])
      assert.are.equal(FILE_A, args[3])
    end)
  end)

  describe("close_review()", function ()
    local helpers, orig_branch_fn, orig_system, branch, git_calls

    before_each(function ()
      helpers = require("reviewer-nvim.helpers")
      orig_branch_fn, orig_system = helpers.current_branch, vim.system
      branch = "my-work"
      helpers.current_branch = function () return branch end
      git_calls = {}
      vim.system = function (cmd)
        table.insert(git_calls, cmd)
        return { wait = function () branch = cmd[3]; return { code = 0, stderr = "" } end }
      end
    end)

    after_each(function ()
      helpers.current_branch, vim.system = orig_branch_fn, orig_system
      require("reviewer-nvim.config").options.return_to_branch = true
    end)

    -- Pick a review the way :ReviewSelect does: checkout, then load.
    local function pick(r)
      r.review_id = 9
      r.checkout = function () branch = r.source_branch end
      assert.is_true(M.checkout_review(r))
      M.load_review(r)
    end

    it("warns when there is no review", function ()
      M.close_review()
      assert.stub(notify_stub).was_called_with("reviewer: no active review", vim.log.levels.WARN)
    end)

    it("forgets the review and stops decorating buffers", function ()
      local r = make_review({}, { files = files })
      pick(r)
      vim.cmd("edit " .. FILE_A)
      local buf = vim.api.nvim_get_current_buf()
      M.close_review()
      assert.is_nil(state.get_review())
      assert.is_nil(state.get_files())
      assert.spy(hl_stub.clear).was_called_with(buf)
      assert.spy(ind_stub.clear).was_called_with(buf)
      assert.has_error(function () vim.api.nvim_get_autocmds({ group = "ReviewerNvimDecorate" }) end)
      assert.are.equal("", vim.api.nvim_get_option_value("winbar", { scope = "local", win = 0 }))
    end)

    it("wipes the plugin's own buffers (overview, base versions, popups)", function ()
      local r = make_review({}, { files = files })
      pick(r)
      local ob = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_buf_set_name(ob, "reviewer://overview")
      M.close_review()
      assert.is_false(vim.api.nvim_buf_is_valid(ob))
    end)

    it("checks out the branch you were on before the review", function ()
      local r = make_review({}, { files = files })
      pick(r)
      assert.are.equal("s", branch)
      M.close_review()
      assert.same({ "git", "checkout", "my-work" }, git_calls[1])
      assert.stub(notify_stub).was_called_with("reviewer: closed #9, back on my-work", vim.log.levels.INFO)
    end)

    it("goes back to where you started even after switching between reviews", function ()
      pick(make_review({}, { files = files }))
      local r2 = make_review({}, { files = files })
      r2.source_branch = "other"
      pick(r2)
      M.close_review()
      assert.same({ "git", "checkout", "my-work" }, git_calls[1])
    end)

    it("does not switch branches when the plugin never did", function ()
      branch = "s" -- already on the review's branch
      pick(make_review({}, { files = files }))
      M.close_review()
      assert.are.equal(0, #git_calls)
      assert.stub(notify_stub).was_called_with("reviewer: closed #9", vim.log.levels.INFO)
    end)

    it("stays put with return_to_branch = false", function ()
      require("reviewer-nvim.config").options.return_to_branch = false
      pick(make_review({}, { files = files }))
      M.close_review()
      assert.are.equal(0, #git_calls)
    end)

    it("still closes, and explains, when switching back fails", function ()
      pick(make_review({}, { files = files }))
      vim.system = function ()
        return { wait = function () return { code = 1, stderr = "error: Your local changes would be overwritten\n" } end }
      end
      M.close_review()
      assert.is_nil(state.get_review())
      assert.stub(notify_stub).was_called_with(
        "reviewer: closed #9, but could not switch back to my-work:\nerror: Your local changes would be overwritten",
        vim.log.levels.WARN)
    end)
  end)

  describe("discussion_label()", function ()
    it("shows where, who, the first line and the reply count", function ()
      local d = { path = "a.lua", line = 12, comments = {
        { author = "alice", body = "nit: rename this\nbecause reasons" },
        { author = "bob", body = "ok" }, { author = "alice", body = "thanks" },
      } }
      assert.are.equal("a.lua:12  alice: nit: rename this  (+2 replies)", M.discussion_label(d))
    end)

    it("says 'reply' for one and nothing for none", function ()
      local one = { path = "a.lua", line = 1, comments = { { author = "a", body = "x" }, { author = "b", body = "y" } } }
      assert.truthy(M.discussion_label(one):find("(+1 reply)", 1, true))
      local none = { path = "a.lua", line = 1, comments = { { author = "a", body = "x" } } }
      assert.are.equal("a.lua:1  a: x", M.discussion_label(none))
    end)
  end)

  describe("comment() / start_reply()", function ()
    it("comment('vsplit') opens the thread in a split with a '> ' line ready", function ()
      load({}, { files = files })
      vim.cmd("edit " .. FILE_A)
      local before = #vim.api.nvim_tabpage_list_wins(0)
      M.comment("vsplit")
      assert.are.equal(before + 1, #vim.api.nvim_tabpage_list_wins(0))
      assert.are.equal("", vim.api.nvim_win_get_config(0).relative) -- not a float
      local last = vim.api.nvim_buf_line_count(0)
      assert.are.equal("> ", vim.api.nvim_buf_get_lines(0, last - 1, last, false)[1])
      vim.cmd("stopinsert")
    end)

    it("submit() ignores an empty '> ' line instead of posting a blank comment", function ()
      local r = load({}, { files = files, discussions = {} })
      r.create_discussion = spy.new(function () return "id" end)
      vim.cmd("edit " .. FILE_A)
      M.comment()
      vim.cmd("stopinsert")
      M.submit()
      assert.spy(r.create_discussion).was_not_called()
      assert.stub(notify_stub).was_called_with(
        "reviewer: nothing to submit (write your text on a line starting with '> ')",
        vim.log.levels.WARN)
    end)

    it("comment() opens a popup with a '> ' line ready for typing", function ()
      load({}, { files = files })
      vim.cmd("edit " .. FILE_A)
      local before = #vim.api.nvim_list_wins()
      M.comment()
      assert.are.equal(before + 1, #vim.api.nvim_list_wins())
      local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
      assert.are.equal("> ", lines[#lines])
      vim.cmd("stopinsert")
    end)

    it("start_reply() does not stack multiple empty reply lines", function ()
      vim.cmd("enew")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "text" })
      M.start_reply()
      M.start_reply()
      local n = 0
      for _, l in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
        if l == "> " then n = n + 1 end
      end
      assert.are.equal(1, n)
      vim.cmd("stopinsert")
    end)
  end)

  describe("viewed marker", function ()
    -- Text of the viewed winbar in the current window, or nil when not shown.
    local function marker_text()
      local marker = require("reviewer-nvim.ui.viewed_marker")
      local wb = vim.api.nvim_get_option_value("winbar", { scope = "local", win = 0 })
      if wb ~= marker.WINBAR then return nil end
      vim.g.statusline_winid = vim.api.nvim_get_current_win()
      local text = marker.winbar()
      vim.g.statusline_winid = nil
      return text ~= "" and text or nil
    end

    it("shows 'not viewed' when a review file is entered", function ()
      require("reviewer-nvim.config").options.mark_viewed_on_open = false
      load({}, { files = files })
      vim.cmd("edit " .. FILE_A)
      assert.truthy(marker_text(0):find("not viewed", 1, true))
    end)

    it("flips to 'viewed' after toggle_viewed and back", function ()
      load({}, { files = files })
      vim.cmd("edit " .. FILE_A)
      viewed.unmark(FILE_A)
      M.decorate_buffer(0)
      M.toggle_viewed()
      assert.truthy(marker_text(0):find("✓ viewed", 1, true))
      M.toggle_viewed()
      assert.truthy(marker_text(0):find("not viewed", 1, true))
    end)

    it("is shown as viewed right after open_review_file", function ()
      local r = load({}, { files = files })
      M.open_review_file(r, files[1])
      assert.truthy(marker_text(0):find("✓ viewed", 1, true))
    end)

    it("is not shown on non-review files", function ()
      load({}, { files = files })
      vim.cmd("edit " .. FILE_A) -- decorated by the previous review
      load({}, { files = { { path = FILE_B } } })
      vim.cmd("edit " .. FILE_A)
      M.decorate_buffer(0)
      assert.is_nil(marker_text(0))
    end)

    it("statusline reflects the current file", function ()
      load({}, { files = files })
      vim.cmd("edit " .. FILE_A)
      viewed.unmark(FILE_A)
      assert.truthy(M.statusline():find("○", 1, true))
      viewed.mark(FILE_A)
      assert.truthy(M.statusline():find("✓", 1, true))
    end)
  end)

  describe("path matching from a subdirectory", function ()
    it("toggle_viewed works when cwd is below the repo root", function ()
      load({}, { files = files })
      local cwd = vim.fn.getcwd()
      vim.cmd("cd lua")
      vim.cmd("edit reviewer-nvim/config.lua")
      M.toggle_viewed()
      vim.cmd("cd " .. cwd)
      assert.is_true(viewed.is_viewed(FILE_A))
    end)
  end)

  describe("cursor jumps", function ()
    it("clamps a hunk start past the end of the file", function ()
      local n = vim.fn.line("$", vim.fn.win_getid())
      load({ [FILE_A] = diff_with({ 100000 }) }, { files = files })
      vim.cmd("edit " .. FILE_A)
      assert.has_no.errors(function () M.next_change() end)
      assert.is_true(vim.api.nvim_win_get_cursor(0)[1] <= vim.api.nvim_buf_line_count(0))
      assert.is_true(n >= 0)
    end)
  end)

  describe("deleted files", function ()
    local del = { path = "gone/old.lua", change_type = "DELETED", additions = 0, deletions = 3 }
    local function marker_ns_text(buf, nsname)
      local ns = vim.api.nvim_get_namespaces()[nsname]
      local marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })
      return marks[1]
    end

    it("opens the base version instead of a blank buffer", function ()
      local r = load({}, { files = { del } })
      M.open_review_file(r, del)
      local buf = vim.api.nvim_get_current_buf()
      assert.are.equal("reviewer://target/gone/old.lua", vim.api.nvim_buf_get_name(buf))
      assert.same({ "old1", "old2", "old3" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
    end)

    it("shows a DELETED banner above the first line", function ()
      local r = load({}, { files = { del } })
      M.open_review_file(r, del)
      local mark = marker_ns_text(0, "reviewer_nvim_deleted")
      assert.is_not_nil(mark)
      assert.truthy(mark[4].virt_lines[1][1][1]:find("DELETED", 1, true))
      assert.is_true(mark[4].virt_lines_above)
    end)

    it("marks deleted lines using the branch-to-branch diff", function ()
      local r = load({}, { files = { del } })
      local used
      r.fetch_mr_file_diff = function () used = true; return { deleted_lines = { 1, 2, 3 }, old_changed_ranges = {}, hunk_starts = {}, hunk_contexts = {} } end
      M.open_review_file(r, del)
      assert.is_true(used)
      assert.spy(hl_stub.apply_target).was_called()
    end)

    it("still opens when the diff cannot be fetched", function ()
      local r = load({}, { files = { del } })
      r.fetch_mr_file_diff = function () error("boom") end
      assert.has_no.errors(function () M.open_review_file(r, del) end)
    end)

    it("lets the user toggle viewed on the deleted file buffer", function ()
      require("reviewer-nvim.config").options.mark_viewed_on_open = false
      local r = load({}, { files = { del } })
      M.open_review_file(r, del)
      M.toggle_viewed()
      assert.is_true(viewed.is_viewed(del.path))
    end)

    it("reports a native error as a notification, not an exception", function ()
      local r = load({}, { files = { del } })
      r.fetch_target_file_content = function () error("git show failed: bad object") end
      local stale = vim.fn.bufnr("reviewer://target/" .. del.path)
      if stale ~= -1 then vim.api.nvim_buf_delete(stale, { force = true }) end
      local before = vim.api.nvim_get_current_buf()
      assert.has_no.errors(function () M.open_review_file(r, del) end)
      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[#notify_stub.calls].vals[1]:find("bad object", 1, true))
      assert.are.equal(before, vim.api.nvim_get_current_buf())
    end)

    it("handles error objects that are not strings (mlua raises userdata-like errors)", function ()
      local r = load({}, { files = { del } })
      local err_obj = setmetatable({}, { __tostring = function () return "runtime error: git show failed" end })
      r.fetch_target_file_content = function () error(err_obj) end
      local stale = vim.fn.bufnr("reviewer://target/" .. del.path)
      if stale ~= -1 then vim.api.nvim_buf_delete(stale, { force = true }) end
      assert.has_no.errors(function () M.open_review_file(r, del) end)
      assert.truthy(notify_stub.calls[#notify_stub.calls].vals[1]:find("git show failed", 1, true))
    end)

    it("warns that the branch is stale when the target already deleted the file", function ()
      local r = load({}, { files = { del } })
      r.target_has_file = function () return false end
      local stale = vim.fn.bufnr("reviewer://target/" .. del.path)
      if stale ~= -1 then vim.api.nvim_buf_delete(stale, { force = true }) end
      M.open_review_file(r, del)
      local mark = marker_ns_text(0, "reviewer_nvim_deleted")
      assert.truthy(mark[4].virt_lines[1][1][1]:find("rebase", 1, true))
    end)

    it("uses the normal banner when the target still has the file", function ()
      local r = load({}, { files = { del } })
      r.target_has_file = function () return true end
      local stale = vim.fn.bufnr("reviewer://target/" .. del.path)
      if stale ~= -1 then vim.api.nvim_buf_delete(stale, { force = true }) end
      M.open_review_file(r, del)
      local mark = marker_ns_text(0, "reviewer_nvim_deleted")
      assert.is_nil(mark[4].virt_lines[1][1][1]:find("rebase", 1, true))
    end)

    it("labels deleted files in the picker", function ()
      assert.truthy(M.file_label(del):find("[deleted]", 1, true))
      assert.is_nil(M.file_label({ path = "a", change_type = "MODIFIED" }):find("deleted", 1, true))
    end)

    it("gives a deleted file a change stop so next/prev can land on it", function ()
      local r = load({}, { files = { del } })
      M.open_review_file(r, del)
      assert.same({ 1 }, state.get_hunk_starts())
    end)

    it("does not try to :edit the missing path", function ()
      local r = load({}, { files = { del } })
      local before = vim.fn.bufnr("gone/old.lua")
      M.open_review_file(r, del)
      assert.are.equal(before, vim.fn.bufnr("gone/old.lua"))
    end)
  end)
end)
