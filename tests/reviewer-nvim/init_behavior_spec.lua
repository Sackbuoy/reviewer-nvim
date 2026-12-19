-- Behaviour tests for lua/reviewer-nvim/init.lua
--
-- init.lua requires its deps (highlights, indicators, target_file, etc.) at
-- module-load time via `local x = require(...)`.  To intercept them, stubs
-- must be placed in package.loaded BEFORE requiring "reviewer-nvim".
-- The outer before_each does this, then busts and re-requires the module so
-- every test starts with a clean nav cursor and fresh stubs.

describe("reviewer-nvim (behaviour)", function ()
  local M         -- the init module under test
  local state     -- reviewer-nvim.state (shared, reset each test)
  local helpers   -- reviewer-nvim.helpers (shared, spied on)
  local hl_stub   -- highlights stub
  local ind_stub  -- indicators stub
  local tf_stub   -- target_file stub
  local desc_stub -- description stub

  -- -----------------------------------------------------------------------
  -- Shared helpers
  -- -----------------------------------------------------------------------

  local EMPTY_DIFF = {
    added_lines = {}, deleted_at = {}, changed_ranges = {},
    deleted_lines = {}, old_changed_ranges = {},
    hunk_starts = {}, hunk_contexts = {},
  }

  local function make_review(opts)
    opts = opts or {}
    return {
      title         = opts.title         or "PR #1",
      description   = opts.description   or "test description",
      source_branch = opts.source_branch or "feature/test",
      author        = opts.author        or "testuser",

      set_comments      = spy.new(function () end),
      set_discussions   = spy.new(function () end),
      set_changed_files = spy.new(function () end),

      get_comments      = function () return opts.comments      or {} end,
      get_discussions   = function () return opts.discussions   or {} end,
      get_changed_files = function () return opts.changed_files or {} end,

      fetch_file_diff      = function () return EMPTY_DIFF end,
      fetch_mr_file_diff   = function () return EMPTY_DIFF end,
      get_discussions_map  = function () return opts.discussions_map or {} end,
    }
  end

  -- Open a real file from the project so current_file() returns a valid path.
  -- Returns the path as reported by vim.fn.expand("%:.")
  local function open_project_file()
    vim.cmd("edit lua/reviewer-nvim/config.lua")
    return vim.fn.expand("%:.")
  end

  -- -----------------------------------------------------------------------
  -- Shared setup / teardown
  -- -----------------------------------------------------------------------

  before_each(function ()
    -- Build fresh stubs
    hl_stub = {
      apply        = spy.new(function () end),
      apply_target = spy.new(function () end),
      clear        = spy.new(function () end),
    }
    ind_stub = {
      apply = spy.new(function () end),
      clear = spy.new(function () end),
    }
    tf_stub = {
      open        = spy.new(function () end),
      open_vsplit = spy.new(function () end),
      open_split  = spy.new(function () end),
      open_tab    = spy.new(function () end),
    }
    desc_stub = {
      open            = spy.new(function () end),
      OVERVIEW_BUFFER = "reviewer://overview",
    }

    -- Put stubs in place before the module loads
    package.loaded["reviewer-nvim.ui.highlights"]   = hl_stub
    package.loaded["reviewer-nvim.ui.indicators"]   = ind_stub
    package.loaded["reviewer-nvim.ui.target_file"]  = tf_stub
    package.loaded["reviewer-nvim.ui.description"]  = desc_stub
    package.loaded["reviewer-nvim"]                 = nil

    M = require("reviewer-nvim")

    -- State and helpers are cached; grab refs and reset
    state   = require("reviewer-nvim.state")
    helpers = require("reviewer-nvim.helpers")

    state.review      = nil
    state.comments    = nil
    state.discussions = nil
    state.files       = nil
    state.hunk_starts = nil

    -- Prevent helpers from hitting the network
    helpers.reviewer     = function () error("helpers.reviewer called unexpectedly") end
  end)

  after_each(function ()
    vim.cmd("silent! tabonly")
    vim.cmd("silent! only")
    package.loaded["reviewer-nvim.ui.highlights"]  = nil
    package.loaded["reviewer-nvim.ui.indicators"]  = nil
    package.loaded["reviewer-nvim.ui.target_file"] = nil
    package.loaded["reviewer-nvim.ui.description"] = nil
  end)

  -- -----------------------------------------------------------------------
  -- M.setup()
  -- -----------------------------------------------------------------------

  describe("M.setup()", function ()
    it("applies opts to config.options", function ()
      M.setup({ picker = "telescope", log_level = "debug" })
      local config = require("reviewer-nvim.config")
      assert.are.equal("telescope", config.options.picker)
      assert.are.equal("debug",     config.options.log_level)
    end)

    it("deep-merges popup options", function ()
      M.setup({ popup = { max_width = 120 } })
      local config = require("reviewer-nvim.config")
      assert.are.equal(120, config.options.popup.max_width)
      assert.are.equal(20,  config.options.popup.max_height)  -- default preserved
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.load_review()
  -- -----------------------------------------------------------------------

  describe("M.load_review()", function ()
    it("calls set_comments, set_discussions, and set_changed_files", function ()
      local review = make_review()
      M.load_review(review)
      assert.spy(review.set_comments).was_called()
      assert.spy(review.set_discussions).was_called()
      assert.spy(review.set_changed_files).was_called()
    end)

    it("stores the review in state", function ()
      local review = make_review()
      M.load_review(review)
      assert.are.equal(review, state.get_review())
    end)

    it("stores comments, discussions, and files in state", function ()
      local comments    = { { author = "alice", body = "LGTM" } }
      local discussions = { { path = "src/foo.lua", line = 5, comments = {} } }
      local files       = { { path = "src/foo.lua" } }
      local review = make_review({
        comments = comments, discussions = discussions, changed_files = files,
      })
      M.load_review(review)
      assert.are.equal(comments,    state.get_comments())
      assert.are.equal(discussions, state.get_discussions())
      assert.are.equal(files,       state.get_files())
    end)

    it("resets nav cursors so the next navigation starts from the beginning", function ()
      local files = { { path = "a.lua" }, { path = "b.lua" } }
      local review = make_review({ changed_files = files })
      M.open_review_file = spy.new(function () end)

      M.load_review(review)
      M.next_file()   -- should open files[1], not files[2]
      assert.spy(M.open_review_file).was_called_with(review, files[1])
    end)
  end)

  -- -----------------------------------------------------------------------
  -- with_review_and_file() guards
  -- Tested through open_file_on_target_branch, open_discussion, etc.
  -- -----------------------------------------------------------------------

  describe("with_review_and_file() guards", function ()
    local notify_stub

    before_each(function ()
      notify_stub = stub(vim, "notify")
    end)

    after_each(function ()
      notify_stub:revert()
    end)

    it("notifies WARN when no active review", function ()
      M.open_file_on_target_branch()
      assert.stub(notify_stub).was_called()
      assert.are.equal(vim.log.levels.WARN, notify_stub.calls[1].refs[2])
    end)

    it("notifies WARN when the current buffer is a reviewer:// URI", function ()
      local buf = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_buf_set_name(buf, "reviewer://guard-test")
      vim.api.nvim_win_set_buf(0, buf)

      state.set(make_review(), nil, nil, nil)
      M.open_file_on_target_branch()

      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[1].refs[1]:find("not a file", 1, true))
      vim.api.nvim_buf_delete(buf, { force = true })
    end)

    it("calls the delegate when review and file are both valid", function ()
      state.set(make_review(), nil, nil, nil)
      open_project_file()
      M.open_file_on_target_branch()
      assert.spy(tf_stub.open).was_called()
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.open_review_file()
  -- -----------------------------------------------------------------------

  describe("M.open_review_file()", function ()
    it("passes the diff from fetch_file_diff to highlights.apply", function ()
      local diff   = { added_lines = {1}, deleted_at = {}, changed_ranges = {},
                       deleted_lines = {}, old_changed_ranges = {} }
      local review = make_review()
      review.fetch_file_diff = function () return diff end

      M.open_review_file(review, { path = "lua/reviewer-nvim/config.lua" })

      assert.spy(hl_stub.apply).was_called()
      assert.are.equal(diff, hl_stub.apply.calls[1].refs[2])
    end)

    it("passes the buffer number to highlights.apply", function ()
      local review = make_review()
      M.open_review_file(review, { path = "lua/reviewer-nvim/config.lua" })
      local applied_bufnr = hl_stub.apply.calls[1].refs[1]
      assert.is_number(applied_bufnr)
      assert.truthy(vim.api.nvim_buf_is_valid(applied_bufnr))
    end)

    it("applies discussion indicators for the file path", function ()
      local discussions = { { path = "lua/reviewer-nvim/config.lua", line = 1, comments = {} } }
      local review = make_review()
      state.set(review, nil, discussions, nil)

      M.open_review_file(review, { path = "lua/reviewer-nvim/config.lua" })

      assert.spy(ind_stub.apply).was_called()
      assert.are.equal("lua/reviewer-nvim/config.lua", ind_stub.apply.calls[1].refs[3])
    end)

    it("saves hunk_starts from the diff into state", function ()
      local diff = vim.tbl_extend("force", EMPTY_DIFF, {
        hunk_starts = {4, 12}, hunk_contexts = {"fn foo", "fn bar"},
      })
      local review = make_review()
      review.fetch_file_diff = function () return diff end
      M.open_review_file(review, { path = "lua/reviewer-nvim/config.lua" })
      assert.are.same({4, 12}, state.get_hunk_starts())
    end)

    it("saves an empty table when the diff has no hunks", function ()
      local review = make_review()  -- fetch_file_diff returns EMPTY_DIFF (hunk_starts={})
      M.open_review_file(review, { path = "lua/reviewer-nvim/config.lua" })
      assert.are.same({}, state.get_hunk_starts())
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.open_review_discussion()
  -- -----------------------------------------------------------------------

  describe("M.open_review_discussion()", function ()
    it("moves the cursor to the discussion's line", function ()
      local discussion = { path = "lua/reviewer-nvim/config.lua", line = 3, comments = {} }
      local review     = make_review()
      M.open_review_discussion(review, discussion)
      assert.are.equal(3, vim.api.nvim_win_get_cursor(0)[1])
    end)

    it("applies diff highlights", function ()
      local discussion = { path = "lua/reviewer-nvim/config.lua", line = 1, comments = {} }
      M.open_review_discussion(make_review(), discussion)
      assert.spy(hl_stub.apply).was_called()
    end)

    it("applies discussion indicators for the discussion's file path", function ()
      local discussion = { path = "lua/reviewer-nvim/config.lua", line = 1, comments = {} }
      M.open_review_discussion(make_review(), discussion)
      assert.spy(ind_stub.apply).was_called()
      assert.are.equal("lua/reviewer-nvim/config.lua", ind_stub.apply.calls[1].refs[3])
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.select_review(): fresh list, checkout before load, abort on failure
  -- -----------------------------------------------------------------------

  describe("M.select_review()", function ()
    local reviewer, picked, notify_stub, orig_pickers, orig_current_branch, cfg

    before_each(function ()
      cfg = require("reviewer-nvim.config")
      cfg.options.checkout_on_load = true
      reviewer = {
        reviews = {},
        set_reviews = spy.new(function () end),
        get_reviews = function (self) return self.reviews end,
      }
      helpers.reviewer = function () return reviewer end
      orig_current_branch = helpers.current_branch
      helpers.current_branch = function () return "main" end
      orig_pickers = package.loaded["reviewer-nvim.pickers"]
      picked = nil
      package.loaded["reviewer-nvim.pickers"] = {
        pick = function (items, on_select) picked = { items = items, on_select = on_select } end,
      }
      notify_stub = stub(vim, "notify")
      M.load_review = spy.new(function () end)
      M.open_review_description = spy.new(function () end)
    end)

    after_each(function ()
      notify_stub:revert()
      helpers.current_branch = orig_current_branch
      package.loaded["reviewer-nvim.pickers"] = orig_pickers
      cfg.options.checkout_on_load = true
    end)

    local function review_with(checkout)
      local r = make_review({ source_branch = "feature/x" })
      r.review_id = 12
      r.checkout = spy.new(checkout or function () end)
      return r
    end

    it("fetches the review list every time, so new reviews show up", function ()
      reviewer.reviews = { review_with() }
      M.select_review()
      M.select_review()
      assert.spy(reviewer.set_reviews).was_called(2)
    end)

    it("shows a progress message before fetching, and clears it after", function ()
      local events = {}
      local orig = helpers.progress
      helpers.progress = function (m) table.insert(events, m or "<clear>") end
      reviewer.set_reviews = function () table.insert(events, "<fetch>") end
      reviewer.reviews = { review_with() }
      M.select_review()
      helpers.progress = orig
      assert.same({ "fetching open reviews…", "<fetch>", "<clear>" }, events)
    end)

    it("clears the progress message even when loading fails", function ()
      local events = {}
      local orig = helpers.progress
      helpers.progress = function (m) table.insert(events, m or "<clear>") end
      package.loaded["reviewer-nvim"] = nil
      local fresh = require("reviewer-nvim")
      local r = make_review()
      r.review_id = 3
      r.set_comments = function () error("runtime error: `gh api` failed: 502") end
      local ok = pcall(fresh.load_review, r)
      helpers.progress = orig
      assert.is_false(ok)
      assert.truthy(events[1]:find("loading #3", 1, true))
      assert.are.equal("<clear>", events[#events])
    end)

    it("says so when there are no open reviews instead of showing an empty picker", function ()
      M.select_review()
      assert.is_nil(picked)
      assert.stub(notify_stub).was_called_with("reviewer: no open reviews for this repository", vim.log.levels.INFO)
    end)

    it("checks the branch out with the forge CLI before loading", function ()
      local r = review_with()
      reviewer.reviews = { r }
      M.select_review()
      picked.on_select(r)
      assert.spy(r.checkout).was_called()
      assert.spy(M.load_review).was_called_with(r)
      assert.spy(M.open_review_description).was_called_with(r)
    end)

    it("does not load the review when checkout fails, and says why", function ()
      local r = review_with(function () error("runtime error: `gh pr checkout 12` failed: local changes would be overwritten") end)
      reviewer.reviews = { r }
      M.select_review()
      picked.on_select(r)
      assert.spy(M.load_review).was_not_called()
      local errors = vim.tbl_filter(function (c) return c.refs[2] == vim.log.levels.ERROR end, notify_stub.calls)
      assert.are.equal(1, #errors)
      local msg = errors[1].refs[1]
      assert.truthy(msg:find("was not loaded", 1, true))
      assert.truthy(msg:find("local changes would be overwritten", 1, true))
      assert.falsy(msg:find("runtime error", 1, true))
    end)

    it("skips checkout when the source branch is already checked out", function ()
      local r = review_with()
      helpers.current_branch = function () return "feature/x" end
      reviewer.reviews = { r }
      M.select_review()
      picked.on_select(r)
      assert.spy(r.checkout).was_not_called()
      assert.spy(M.load_review).was_called()
    end)

    it("skips checkout when checkout_on_load = false", function ()
      cfg.options.checkout_on_load = false
      local r = review_with()
      reviewer.reviews = { r }
      M.select_review()
      picked.on_select(r)
      assert.spy(r.checkout).was_not_called()
      assert.spy(M.load_review).was_called()
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.approve(): asks first
  -- -----------------------------------------------------------------------

  describe("M.approve()", function ()
    local review, confirm_stub, notify_stub, cfg

    before_each(function ()
      cfg = require("reviewer-nvim.config")
      cfg.options.confirm_approve = true
      review = make_review({ title = "Add dark mode" })
      review.review_id = 7
      review.approve = spy.new(function () end)
      state.set(review, {}, nil, nil)
      notify_stub = stub(vim, "notify")
    end)

    after_each(function ()
      if confirm_stub then confirm_stub:revert(); confirm_stub = nil end
      notify_stub:revert()
      cfg.options.confirm_approve = true
    end)

    it("defaults to asking", function ()
      assert.is_true(cfg.defaults.confirm_approve)
    end)

    it("does not approve when the prompt is cancelled", function ()
      confirm_stub = stub(vim.fn, "confirm").returns(2)
      M.approve()
      assert.stub(confirm_stub).was_called()
      assert.truthy(confirm_stub.calls[1].refs[1]:find("#7", 1, true))
      assert.spy(review.approve).was_not_called()
    end)

    it("approves when confirmed", function ()
      confirm_stub = stub(vim.fn, "confirm").returns(1)
      M.approve()
      assert.spy(review.approve).was_called()
    end)

    it("does not ask when confirm_approve = false", function ()
      cfg.options.confirm_approve = false
      confirm_stub = stub(vim.fn, "confirm").returns(2)
      M.approve()
      assert.stub(confirm_stub).was_not_called()
      assert.spy(review.approve).was_called()
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.open_review_description()
  -- -----------------------------------------------------------------------

  describe("M.open_review_description()", function ()
    it("opens the description buffer", function ()
      local review = make_review()
      state.set(review, {}, nil, nil)
      M.open_review_description(review)
      assert.spy(desc_stub.open).was_called()
    end)

    it("passes comments from state to desc.open", function ()
      local comments = { { author = "bob", body = "nice" } }
      local review   = make_review()
      state.set(review, comments, nil, nil)
      M.open_review_description(review)
      assert.are.equal(comments, desc_stub.open.calls[1].refs[2])
    end)
  end)

  -- -----------------------------------------------------------------------
  -- find_discussion_lines() guard — exercised via open_discussion*
  -- -----------------------------------------------------------------------

  describe("find_discussion_lines() guard", function ()
    local notify_stub

    before_each(function ()
      notify_stub = stub(vim, "notify")
    end)

    after_each(function ()
      notify_stub:revert()
    end)

    it("does not warn when there is no discussion yet (it offers to start one)", function ()
      state.set(make_review({ discussions_map = {} }), nil, nil, nil)
      open_project_file()
      M.open_discussion(99)
      assert.stub(notify_stub).was_not_called()
      local text = table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
      assert.truthy(text:find("No discussion on this line", 1, true))
      vim.cmd("close")
    end)

    it("open_discussion_split / _vsplit do not warn either", function ()
      state.set(make_review({ discussions_map = {} }), nil, nil, nil)
      open_project_file()
      M.open_discussion_split(99)
      vim.cmd("close")
      M.open_discussion_vsplit(99)
      vim.cmd("close")
      assert.stub(notify_stub).was_not_called()
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.open_discussion()  — floating popup
  -- -----------------------------------------------------------------------

  describe("M.open_discussion()", function ()
    -- Build a discussion anchored to the currently open file at a given line
    local function setup_discussion(line)
      local fp  = open_project_file()
      local key = fp .. ":" .. tostring(line)
      local discussion = {
        path     = fp,
        line     = line,
        comments = { { author = "alice", body = "looks good" } },
      }
      local review = make_review({ discussions_map = { [key] = discussion } })
      state.set(review, nil, nil, nil)
    end

    it("opens a new window for the float", function ()
      setup_discussion(1)
      local win_count = #vim.api.nvim_list_wins()
      M.open_discussion(1)
      assert.are.equal(win_count + 1, #vim.api.nvim_list_wins())
    end)

    it("the float buffer contains the discussion content", function ()
      setup_discussion(1)
      M.open_discussion(1)
      local bufnr = vim.api.nvim_win_get_buf(0)
      local text  = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n")
      assert.truthy(text:find("alice:",     1, true))
      assert.truthy(text:find("looks good", 1, true))
    end)

    it("the float window closes when focus leaves it", function ()
      setup_discussion(1)
      M.open_discussion(1)
      local float_win = vim.api.nvim_get_current_win()
      -- wincmd p jumps back to the previously focused window (the file buffer).
      -- That transition triggers WinLeave for the float, which fires the
      -- autocmd that closes it.
      vim.cmd("wincmd p")
      assert.is_false(vim.api.nvim_win_is_valid(float_win))
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.open_discussion_split() and M.open_discussion_vsplit()
  -- -----------------------------------------------------------------------

  describe("M.open_discussion_split() / open_discussion_vsplit()", function ()
    local file_path

    -- Build a discussion anchored to the file currently open in the window
    local function setup_discussion(line)
      file_path = open_project_file()
      vim.api.nvim_win_set_cursor(0, { line, 0 })
      local key = file_path .. ":" .. tostring(line)
      local discussion = {
        path     = file_path,
        line     = line,
        comments = { { author = "alice", body = "looks good" } },
      }
      local review = make_review({ discussions_map = { [key] = discussion } })
      state.set(review, nil, nil, nil)
    end

    it("open_discussion_split opens one additional window", function ()
      setup_discussion(1)
      local win_count = #vim.api.nvim_list_wins()
      M.open_discussion_split(1)
      assert.are.equal(win_count + 1, #vim.api.nvim_list_wins())
    end)

    it("open_discussion_split buffer contains the discussion content", function ()
      setup_discussion(1)
      M.open_discussion_split(1)
      local bufnr = vim.api.nvim_win_get_buf(0)
      local text  = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n")
      assert.truthy(text:find("alice:",      1, true))
      assert.truthy(text:find("looks good",  1, true))
    end)

    it("open_discussion_split buffer is modifiable (replies are supported)", function ()
      setup_discussion(1)
      M.open_discussion_split(1)
      assert.is_true(vim.bo[vim.api.nvim_win_get_buf(0)].modifiable)
    end)

    it("open_discussion_vsplit opens one additional window", function ()
      setup_discussion(1)
      local win_count = #vim.api.nvim_list_wins()
      M.open_discussion_vsplit(1)
      assert.are.equal(win_count + 1, #vim.api.nvim_list_wins())
    end)

    it("open_discussion_vsplit buffer contains the discussion content", function ()
      setup_discussion(1)
      M.open_discussion_vsplit(1)
      local bufnr = vim.api.nvim_win_get_buf(0)
      local text  = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n")
      assert.truthy(text:find("looks good", 1, true))
    end)
  end)

  -- -----------------------------------------------------------------------
  -- Navigation guards
  -- -----------------------------------------------------------------------

  describe("navigation guards", function ()
    local notify_stub

    before_each(function ()
      notify_stub = stub(vim, "notify")
    end)

    after_each(function ()
      notify_stub:revert()
    end)

    it("next_file() notifies WARN when no active review", function ()
      M.next_file()
      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[1].refs[1]:find("no active review", 1, true))
    end)

    it("prev_file() notifies WARN when no active review", function ()
      M.prev_file()
      assert.stub(notify_stub).was_called()
    end)

    it("next_discussion() notifies WARN when no active review", function ()
      M.next_discussion()
      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[1].refs[1]:find("no active review", 1, true))
    end)

    it("prev_discussion() notifies WARN when no active review", function ()
      M.prev_discussion()
      assert.stub(notify_stub).was_called()
    end)

    it("next_file() notifies WARN when the files list is empty", function ()
      M.load_review(make_review({ changed_files = {} }))
      M.next_file()
      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[1].refs[1]:find("no files", 1, true))
    end)

    it("prev_file() notifies WARN when the files list is empty", function ()
      M.load_review(make_review({ changed_files = {} }))
      M.prev_file()
      assert.stub(notify_stub).was_called()
    end)

    it("next_discussion() notifies WARN when the discussions list is empty", function ()
      M.load_review(make_review({ discussions = {} }))
      M.next_discussion()
      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[1].refs[1]:find("no discussions", 1, true))
    end)

    it("prev_discussion() notifies WARN when the discussions list is empty", function ()
      M.load_review(make_review({ discussions = {} }))
      M.prev_discussion()
      assert.stub(notify_stub).was_called()
    end)
  end)

  -- -----------------------------------------------------------------------
  -- Navigation behaviour
  -- nav_file / nav_discussion: start at 0 (nothing opened), so next opens
  -- the first item and prev the last; they stop at either end (no wrapping)
  -- and say so.
  -- -----------------------------------------------------------------------

  describe("navigation behaviour", function ()
    local files = {
      { path = "src/a.lua" },
      { path = "src/b.lua" },
      { path = "src/c.lua" },
    }
    local discussions = {
      { path = "src/a.lua", line = 1, comments = {} },
      { path = "src/b.lua", line = 2, comments = {} },
      { path = "src/c.lua", line = 3, comments = {} },
    }
    local review

    before_each(function ()
      review = make_review({ changed_files = files, discussions = discussions })
      M.load_review(review)
      -- Spy on the openers so we don't touch the filesystem
      M.open_review_file       = spy.new(function () end)
      M.open_review_discussion = spy.new(function () end)
    end)

    -- files ---

    it("next_file() opens files[1] on the first call", function ()
      M.next_file()
      assert.spy(M.open_review_file).was_called_with(review, files[1])
    end)

    it("next_file() advances through the list on successive calls", function ()
      M.next_file()
      M.next_file()
      local last = M.open_review_file.calls[2].refs[2]
      assert.are.equal(files[2], last)
    end)

    it("next_file() stops at the last file and says so", function ()
      local n = stub(vim, "notify")
      M.next_file()  -- 1
      M.next_file()  -- 2
      M.next_file()  -- 3
      M.next_file()  -- stays
      n:revert()
      assert.spy(M.open_review_file).was_called(3)
      assert.stub(n).was_called_with("reviewer: that was the last file (3 of 3)", vim.log.levels.INFO)
    end)

    it("prev_file() stops at the first file and says so", function ()
      local n = stub(vim, "notify")
      M.next_file()  -- 1
      M.prev_file()  -- stays
      n:revert()
      assert.spy(M.open_review_file).was_called(1)
      assert.stub(n).was_called_with("reviewer: that was the first file (1 of 3)", vim.log.levels.INFO)
    end)

    it("prev_file() before opening anything goes to the last file", function ()
      M.prev_file()
      assert.spy(M.open_review_file).was_called_with(review, files[3])
    end)

    it("prev_file() steps backward through the list", function ()
      M.next_file()  -- 1
      M.next_file()  -- 2
      M.prev_file()  -- back to 1
      local last = M.open_review_file.calls[3].refs[2]
      assert.are.equal(files[1], last)
    end)

    -- discussions ---

    it("next_discussion() opens discussions[1] on the first call", function ()
      M.next_discussion()
      assert.spy(M.open_review_discussion).was_called_with(review, discussions[1])
    end)

    it("next_discussion() advances through the list on successive calls", function ()
      M.next_discussion()
      M.next_discussion()
      local last = M.open_review_discussion.calls[2].refs[2]
      assert.are.equal(discussions[2], last)
    end)

    it("next_discussion() stops at the last discussion and says so", function ()
      local n = stub(vim, "notify")
      M.next_discussion()  -- 1
      M.next_discussion()  -- 2
      M.next_discussion()  -- 3
      M.next_discussion()  -- stays
      n:revert()
      assert.spy(M.open_review_discussion).was_called(3)
      assert.stub(n).was_called_with("reviewer: that was the last discussion (3 of 3)", vim.log.levels.INFO)
    end)

    it("prev_discussion() before opening anything goes to the last discussion", function ()
      M.prev_discussion()
      assert.spy(M.open_review_discussion).was_called_with(review, discussions[3])
    end)
  end)

  -- -----------------------------------------------------------------------
  -- select_review_file() / select_review_discussion() — no-review guard
  -- -----------------------------------------------------------------------

  describe("select_review_file() / select_review_discussion() guards", function ()
    before_each(function ()
      package.loaded["reviewer-nvim.pickers"] = {
        pick = spy.new(function () end),
      }
    end)

    after_each(function ()
      package.loaded["reviewer-nvim.pickers"] = nil
    end)

    it("select_review_file() does not call pickers.pick when no active review", function ()
      local pickers = package.loaded["reviewer-nvim.pickers"]
      M.select_review_file()
      assert.spy(pickers.pick).was_not_called()
    end)

    it("select_review_discussion() does not call pickers.pick when no active review", function ()
      local pickers = package.loaded["reviewer-nvim.pickers"]
      M.select_review_discussion()
      assert.spy(pickers.pick).was_not_called()
    end)

    it("select_review_file() calls pickers.pick when a review is active", function ()
      local files = { { path = "src/foo.lua" } }
      state.set(make_review({ changed_files = files }), nil, nil, files)
      local pickers = package.loaded["reviewer-nvim.pickers"]
      M.select_review_file()
      assert.spy(pickers.pick).was_called()
    end)

    it("select_review_discussion() calls pickers.pick when a review is active", function ()
      -- make_review already has set_discussions (spy no-op) and
      -- get_discussions (returns opts.discussions).  select_review_discussion
      -- calls set_discussions() then get_discussions() to refresh state.
      local review = make_review({
        discussions = { { path = "src/foo.lua", line = 1, comments = {} } },
      })
      state.set(review, nil, nil, nil)
      local pickers = package.loaded["reviewer-nvim.pickers"]
      M.select_review_discussion()
      assert.spy(pickers.pick).was_called()
    end)
  end)

  -- -----------------------------------------------------------------------
  -- Target-file delegation
  -- -----------------------------------------------------------------------

  describe("target-file delegation", function ()
    before_each(function ()
      state.set(make_review(), nil, nil, nil)
      open_project_file()
    end)

    it("open_file_on_target_branch() delegates to target_file.open", function ()
      M.open_file_on_target_branch()
      assert.spy(tf_stub.open).was_called()
    end)

    it("open_target_file_vsplit() delegates to target_file.open_vsplit", function ()
      M.open_target_file_vsplit()
      assert.spy(tf_stub.open_vsplit).was_called()
    end)

    it("open_target_file_split() delegates to target_file.open_split", function ()
      M.open_target_file_split()
      assert.spy(tf_stub.open_split).was_called()
    end)

    it("open_target_file_tab() delegates to target_file.open_tab", function ()
      M.open_target_file_tab()
      assert.spy(tf_stub.open_tab).was_called()
    end)

    it("passes the current file path as the second argument", function ()
      local path = vim.fn.expand("%:.")
      M.open_file_on_target_branch()
      assert.are.equal(path, tf_stub.open.calls[1].refs[2])
    end)

    it("passes the active review as the first argument", function ()
      local review = make_review()
      state.set(review, nil, nil, nil)
      M.open_file_on_target_branch()
      assert.are.equal(review, tf_stub.open.calls[1].refs[1])
    end)
  end)

  -- -----------------------------------------------------------------------
  -- M.select_review_change()
  -- -----------------------------------------------------------------------

  describe("M.select_review_change()", function ()
    local notify_stub
    local pickers_stub

    before_each(function ()
      notify_stub  = stub(vim, "notify")
      pickers_stub = { pick = spy.new(function () end) }
      package.loaded["reviewer-nvim.pickers"] = pickers_stub
    end)

    after_each(function ()
      notify_stub:revert()
      package.loaded["reviewer-nvim.pickers"] = nil
    end)

    it("notifies WARN when no active review", function ()
      state.review = nil
      M.select_review_change()
      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[1].refs[1]:find("no active review", 1, true))
    end)

    it("notifies WARN when the files list is empty", function ()
      state.set(make_review(), nil, nil, {})
      M.select_review_change()
      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[1].refs[1]:find("no files", 1, true))
    end)

    it("notifies WARN when no hunks are found in any file", function ()
      local review = make_review()  -- fetch_mr_file_diff returns EMPTY_DIFF (hunk_starts={})
      local files  = { { path = "src/foo.lua", additions = 0, deletions = 0, change_type = "MODIFIED" } }
      state.set(review, nil, nil, files)
      M.select_review_change()
      assert.stub(notify_stub).was_called()
      assert.truthy(notify_stub.calls[1].refs[1]:find("no changes found", 1, true))
    end)

    it("calls pickers.pick when at least one hunk is found", function ()
      local diff = vim.tbl_extend("force", EMPTY_DIFF, {
        hunk_starts = {4}, hunk_contexts = {"fn bar"},
      })
      local review = make_review()
      review.fetch_mr_file_diff = function () return diff end
      local files = { { path = "src/foo.lua", additions = 1, deletions = 0, change_type = "MODIFIED" } }
      state.set(review, nil, nil, files)
      M.select_review_change()
      assert.spy(pickers_stub.pick).was_called()
    end)

    it("collects all hunks from all files as the items list", function ()
      local diff_a = vim.tbl_extend("force", EMPTY_DIFF, {
        hunk_starts = {3, 10}, hunk_contexts = {"fn a", "fn b"},
      })
      local diff_b = vim.tbl_extend("force", EMPTY_DIFF, {
        hunk_starts = {7}, hunk_contexts = {"fn c"},
      })
      local review = make_review()
      review.fetch_mr_file_diff = function (_, path)
        if path == "src/a.lua" then return diff_a end
        return diff_b
      end
      local files = {
        { path = "src/a.lua", additions = 2, deletions = 0, change_type = "MODIFIED" },
        { path = "src/b.lua", additions = 1, deletions = 0, change_type = "MODIFIED" },
      }
      state.set(review, nil, nil, files)
      M.select_review_change()
      local items = pickers_stub.pick.calls[1].refs[1]
      assert.are.equal(3, #items)
      -- order: file a's hunks first, then file b's
      assert.are.equal(3,  items[1].line)
      assert.are.equal(10, items[2].line)
      assert.are.equal(7,  items[3].line)
    end)

    it("attaches the context string to each item", function ()
      local diff = vim.tbl_extend("force", EMPTY_DIFF, {
        hunk_starts = {5}, hunk_contexts = {"fn my_func"},
      })
      local review = make_review()
      review.fetch_mr_file_diff = function () return diff end
      local files = { { path = "src/foo.lua", additions = 1, deletions = 0, change_type = "MODIFIED" } }
      state.set(review, nil, nil, files)
      M.select_review_change()
      local item = pickers_stub.pick.calls[1].refs[1][1]
      assert.are.equal("fn my_func", item.context)
    end)

    it("attaches the file object to each item", function ()
      local diff = vim.tbl_extend("force", EMPTY_DIFF, {
        hunk_starts = {5}, hunk_contexts = {""},
      })
      local review = make_review()
      review.fetch_mr_file_diff = function () return diff end
      local file = { path = "src/foo.lua", additions = 1, deletions = 0, change_type = "MODIFIED" }
      state.set(review, nil, nil, { file })
      M.select_review_change()
      local item = pickers_stub.pick.calls[1].refs[1][1]
      assert.are.equal(file, item.file)
    end)
  end)
end)
