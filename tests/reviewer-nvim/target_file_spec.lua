-- Tests for lua/reviewer-nvim/ui/target_file.lua
--
-- get_or_create_buf creates / reuses a scratch buffer for the target-branch
-- file; open_with_diff (private) fetches the diff and applies highlights before
-- opening the window.
--
-- highlights.apply is stubbed out via package.loaded so the tests do not
-- depend on the highlights module or real extmark state.  The stub is put in
-- place BEFORE requiring target_file so that target_file's module-level
-- `local highlights = require(...)` resolves to the stub.

describe("reviewer-nvim.ui.target_file", function ()
  local tf
  local hl_stub
  local FILE     = "src/bar.lua"
  local BUF_NAME = "reviewer://target/src/bar.lua"
  local EMPTY_DIFF = { added_lines = {}, deleted_at = {}, changed_ranges = {}, deleted_lines = {}, old_changed_ranges = {} }

  -- Build a mock review object.
  -- fetch_file_diff is a spy so tests can assert on it directly.
  local function make_review(content, err, diff)
    diff = diff or EMPTY_DIFF
    return {
      fetch_target_file_content = function (_, _path) return content, err end,
      fetch_file_diff           = spy.new(function (_, _path) return diff end),
    }
  end

  before_each(function ()
    -- Stub highlights before requiring target_file so the module-level
    -- `local highlights = require(...)` resolves to our stub.
    hl_stub = {
      apply        = spy.new(function (_, _) end),
      apply_target = spy.new(function (_, _) end),
      clear        = spy.new(function (_)    end),
    }
    package.loaded["reviewer-nvim.ui.highlights"]   = hl_stub
    package.loaded["reviewer-nvim.ui.target_file"]  = nil
    tf = require("reviewer-nvim.ui.target_file")

    local existing = vim.fn.bufnr(BUF_NAME)
    if existing ~= -1 then
      vim.api.nvim_buf_delete(existing, { force = true })
    end
  end)

  after_each(function ()
    vim.cmd("silent! tabonly")
    vim.cmd("silent! only")
    local existing = vim.fn.bufnr(BUF_NAME)
    if existing ~= -1 then
      vim.api.nvim_buf_delete(existing, { force = true })
    end
    -- Let the real highlights module reload for any other spec that needs it
    package.loaded["reviewer-nvim.ui.highlights"] = nil
  end)

  -- -----------------------------------------------------------------------
  -- Module surface
  -- -----------------------------------------------------------------------

  describe("module surface", function ()
    it("exports open() as a function", function ()
      assert.is_function(tf.open)
    end)

    it("exports open_vsplit() as a function", function ()
      assert.is_function(tf.open_vsplit)
    end)

    it("exports open_split() as a function", function ()
      assert.is_function(tf.open_split)
    end)

    it("exports open_tab() as a function", function ()
      assert.is_function(tf.open_tab)
    end)
  end)

  -- -----------------------------------------------------------------------
  -- Buffer creation
  -- -----------------------------------------------------------------------

  describe("buffer creation", function ()
    it("creates a buffer named 'reviewer://target/<file_path>'", function ()
      tf.open(make_review("content", nil), FILE)
      assert.are_not.equal(-1, vim.fn.bufnr(BUF_NAME))
    end)

    it("splits the file content by newline into buffer lines", function ()
      tf.open(make_review("alpha\nbeta\ngamma", nil), FILE)
      local bufnr = vim.fn.bufnr(BUF_NAME)
      assert.are.same({ "alpha", "beta", "gamma" }, vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))
    end)

    it("a trailing newline in the content produces a trailing empty line", function ()
      tf.open(make_review("line1\nline2\n", nil), FILE)
      local bufnr = vim.fn.bufnr(BUF_NAME)
      assert.are.same({ "line1", "line2", "" }, vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))
    end)

    it("handles multi-line content correctly", function ()
      tf.open(make_review("a\nb\nc\nd", nil), FILE)
      local bufnr = vim.fn.bufnr(BUF_NAME)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.are.equal(4, #lines)
      assert.are.equal("a", lines[1])
      assert.are.equal("d", lines[4])
    end)

    it("sets the buffer as non-modifiable after writing content", function ()
      tf.open(make_review("content", nil), FILE)
      local bufnr = vim.fn.bufnr(BUF_NAME)
      assert.is_false(vim.bo[bufnr].modifiable)
    end)

    it("infers and sets the filetype from the file extension", function ()
      tf.open(make_review("local x = 1", nil), FILE)
      local bufnr = vim.fn.bufnr(BUF_NAME)
      assert.are.equal("lua", vim.bo[bufnr].filetype)
    end)
  end)

  -- -----------------------------------------------------------------------
  -- Error handling
  -- -----------------------------------------------------------------------

  describe("error handling", function ()
    it("notifies with ERROR level when fetch_target_file_content returns an error", function ()
      local notify_stub = stub(vim, "notify")
      tf.open(make_review(nil, "not found"), FILE)
      assert.stub(notify_stub).was_called()
      assert.are.equal(vim.log.levels.ERROR, notify_stub.calls[1].refs[2])
      notify_stub:revert()
    end)

    it("does not create or open a buffer when fetch returns an error", function ()
      local notify_stub = stub(vim, "notify")
      tf.open(make_review(nil, "not found"), FILE)
      assert.are.equal(-1, vim.fn.bufnr(BUF_NAME))
      notify_stub:revert()
    end)

    it("includes the error message from fetch in the notification", function ()
      local notify_stub = stub(vim, "notify")
      tf.open(make_review(nil, "branch does not exist"), FILE)
      local msg = notify_stub.calls[1].refs[1]
      assert.truthy(msg:find("branch does not exist", 1, true))
      notify_stub:revert()
    end)
  end)

  -- -----------------------------------------------------------------------
  -- Buffer reuse / idempotency
  -- -----------------------------------------------------------------------

  describe("buffer reuse / idempotency", function ()
    it("reuses an already-loaded buffer with the same name instead of creating a new one", function ()
      tf.open(make_review("first", nil), FILE)
      local first_bufnr = vim.fn.bufnr(BUF_NAME)

      tf.open(make_review("second", nil), FILE)
      local second_bufnr = vim.fn.bufnr(BUF_NAME)

      assert.are.equal(first_bufnr, second_bufnr)
    end)

    it("does not overwrite buffer content when reusing a loaded buffer", function ()
      tf.open(make_review("original content", nil), FILE)
      tf.open(make_review("new content", nil), FILE)

      local bufnr = vim.fn.bufnr(BUF_NAME)
      assert.are.same({ "original content" }, vim.api.nvim_buf_get_lines(bufnr, 0, -1, false))
    end)

    it("does not call fetch_target_file_content again when reusing a loaded buffer", function ()
      local fetch_spy = spy.new(function (_, _path) return "content", nil end)
      local review = {
        fetch_target_file_content = fetch_spy,
        fetch_file_diff           = function (_, _path) return EMPTY_DIFF end,
      }

      tf.open(review, FILE)
      tf.open(review, FILE)

      assert.spy(fetch_spy).was_called(1)
    end)

    it("deletes an unloaded buffer with the same name and creates a fresh one", function ()
      local old_buf = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_name(old_buf, BUF_NAME)
      vim.cmd("bunload " .. old_buf)
      assert.is_false(vim.api.nvim_buf_is_loaded(old_buf))

      tf.open(make_review("fresh content", nil), FILE)

      local new_buf = vim.fn.bufnr(BUF_NAME)
      assert.are_not.equal(-1,      new_buf)
      assert.are_not.equal(old_buf, new_buf)
      assert.is_true(vim.api.nvim_buf_is_loaded(new_buf))
    end)
  end)

  -- -----------------------------------------------------------------------
  -- Diff highlighting
  -- -----------------------------------------------------------------------

  describe("diff highlighting", function ()
    it("calls fetch_file_diff with the file path", function ()
      local review = make_review("hi", nil)
      tf.open(review, FILE)
      assert.spy(review.fetch_file_diff).was_called_with(review, FILE)
    end)

    it("passes the buffer number to highlights.apply_target", function ()
      tf.open(make_review("hi", nil), FILE)
      local expected_buf = vim.fn.bufnr(BUF_NAME)
      assert.are.equal(expected_buf, hl_stub.apply_target.calls[1].refs[1])
    end)

    it("passes the diff returned by fetch_file_diff to highlights.apply_target", function ()
      local diff   = { added_lines = {}, deleted_at = {}, changed_ranges = {}, deleted_lines = {1}, old_changed_ranges = { { line = 2, col_start = 0, col_end = 3 } } }
      local review = make_review("hi", nil, diff)
      tf.open(review, FILE)
      assert.are.equal(diff, hl_stub.apply_target.calls[1].refs[2])
    end)

    it("applies highlights on every open() call, including when reusing a cached buffer", function ()
      local review = make_review("hi", nil)
      tf.open(review, FILE)
      tf.open(review, FILE)
      assert.spy(hl_stub.apply_target).was_called(2)
    end)

    it("does not call fetch_file_diff when buffer creation fails", function ()
      local notify_stub = stub(vim, "notify")
      local review = make_review(nil, "fetch error")
      tf.open(review, FILE)
      assert.spy(review.fetch_file_diff).was_not_called()
      notify_stub:revert()
    end)

    it("does not call highlights.apply_target when buffer creation fails", function ()
      local notify_stub = stub(vim, "notify")
      tf.open(make_review(nil, "fetch error"), FILE)
      assert.spy(hl_stub.apply_target).was_not_called()
      notify_stub:revert()
    end)

    it("applies highlights when opening in a vsplit", function ()
      tf.open_vsplit(make_review("hi", nil), FILE)
      assert.spy(hl_stub.apply_target).was_called()
    end)

    it("applies highlights when opening in a split", function ()
      tf.open_split(make_review("hi", nil), FILE)
      assert.spy(hl_stub.apply_target).was_called()
    end)

    it("applies highlights when opening in a tab", function ()
      tf.open_tab(make_review("hi", nil), FILE)
      assert.spy(hl_stub.apply_target).was_called()
    end)
  end)

  -- -----------------------------------------------------------------------
  -- open()
  -- -----------------------------------------------------------------------

  describe("open()", function ()
    it("sets the target buffer as the current window's buffer", function ()
      tf.open(make_review("hi", nil), FILE)
      assert.are.equal(BUF_NAME, vim.fn.bufname(vim.api.nvim_win_get_buf(0)))
    end)

    it("does not open any extra windows", function ()
      local win_count = #vim.api.nvim_list_wins()
      tf.open(make_review("hi", nil), FILE)
      assert.are.equal(win_count, #vim.api.nvim_list_wins())
    end)
  end)

  -- -----------------------------------------------------------------------
  -- open_vsplit()
  -- -----------------------------------------------------------------------

  describe("open_vsplit()", function ()
    it("opens a vertical split (one additional window)", function ()
      local win_count = #vim.api.nvim_list_wins()
      tf.open_vsplit(make_review("hi", nil), FILE)
      assert.are.equal(win_count + 1, #vim.api.nvim_list_wins())
    end)

    it("the target buffer is visible in the current window after the split", function ()
      tf.open_vsplit(make_review("hi", nil), FILE)
      assert.are.equal(BUF_NAME, vim.fn.bufname(vim.api.nvim_win_get_buf(0)))
    end)
  end)

  -- -----------------------------------------------------------------------
  -- open_split()
  -- -----------------------------------------------------------------------

  describe("open_split()", function ()
    it("opens a horizontal split (one additional window)", function ()
      local win_count = #vim.api.nvim_list_wins()
      tf.open_split(make_review("hi", nil), FILE)
      assert.are.equal(win_count + 1, #vim.api.nvim_list_wins())
    end)

    it("the target buffer is visible in the current window after the split", function ()
      tf.open_split(make_review("hi", nil), FILE)
      assert.are.equal(BUF_NAME, vim.fn.bufname(vim.api.nvim_win_get_buf(0)))
    end)
  end)

  -- -----------------------------------------------------------------------
  -- open_tab()
  -- -----------------------------------------------------------------------

  describe("open_tab()", function ()
    it("opens a new tab (one additional tabpage)", function ()
      local tab_count = #vim.api.nvim_list_tabpages()
      tf.open_tab(make_review("hi", nil), FILE)
      assert.are.equal(tab_count + 1, #vim.api.nvim_list_tabpages())
    end)

    it("the target buffer is visible in the current window of the new tab", function ()
      tf.open_tab(make_review("hi", nil), FILE)
      assert.are.equal(BUF_NAME, vim.fn.bufname(vim.api.nvim_win_get_buf(0)))
    end)
  end)

  describe("files that do not exist on the base branch", function ()
    local function new_file_review(has_file)
      return {
        fetch_target_file_content = function () error("git show failed: path does not exist in base") end,
        base_has_file             = function () return has_file end,
        fetch_file_diff           = spy.new(function () return EMPTY_DIFF end),
      }
    end

    local function banner(buf)
      local ns = vim.api.nvim_get_namespaces()["reviewer_nvim_newfile"]
      local marks = vim.api.nvim_buf_get_extmarks(buf, ns, 0, -1, { details = true })
      return marks[1] and marks[1][4].virt_lines[1][1][1]
    end

    it("opens an empty buffer with a NEW FILE banner instead of erroring", function ()
      local n = stub(vim, "notify")
      assert.has_no.errors(function () tf.open(new_file_review(false), FILE) end)
      assert.stub(n).was_not_called()
      local buf = vim.api.nvim_get_current_buf()
      assert.are.equal(BUF_NAME, vim.api.nvim_buf_get_name(buf))
      assert.same({ "" }, vim.api.nvim_buf_get_lines(buf, 0, -1, false))
      assert.truthy(banner(buf):find("NEW FILE", 1, true))
      n:revert()
    end)

    it("works for vsplit, split and tab too", function ()
      for _, opener in ipairs({ "open_vsplit", "open_split", "open_tab" }) do
        local existing = vim.fn.bufnr(BUF_NAME)
        if existing ~= -1 then vim.api.nvim_buf_delete(existing, { force = true }) end
        assert.has_no.errors(function () tf[opener](new_file_review(false), FILE) end)
        assert.truthy(banner(vim.api.nvim_get_current_buf()))
        vim.cmd("silent! tabonly")
        vim.cmd("silent! only")
      end
    end)

    it("still reports a genuine error when the base does have the file", function ()
      local n = stub(vim, "notify")
      tf.open(new_file_review(true), FILE)
      assert.stub(n).was_called()
      assert.truthy(n.calls[1].vals[1]:find("path does not exist in base", 1, true))
      n:revert()
    end)

    it("reports the error when the review cannot tell whether the base has the file", function ()
      local n = stub(vim, "notify")
      local r = new_file_review(false)
      r.base_has_file = nil
      tf.open(r, FILE)
      assert.stub(n).was_called()
      n:revert()
    end)
  end)
end)
