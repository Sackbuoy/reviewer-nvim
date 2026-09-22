describe("reviewer-nvim.ui.target_file", function ()
  local tf
  local FILE = "src/bar.lua"
  local BUF_NAME = "reviewer://target/src/bar.lua"

  local function make_review(content, err)
    return {
      fetch_target_file_content = function (_, _path)
        return content, err
      end
    }
  end

  before_each(function ()
    package.loaded["reviewer-nvim.ui.target_file"] = nil
    tf = require("reviewer-nvim.ui.target_file")
    local existing = vim.fn.bufnr(BUF_NAME)
    if existing ~= -1 then
      vim.api.nvim_buf_delete(existing, { force = true })
    end
  end)

  after_each(function ()
    -- Collapse any splits / tabs opened during the test
    vim.cmd("silent! tabonly")
    vim.cmd("silent! only")
    local existing = vim.fn.bufnr(BUF_NAME)
    if existing ~= -1 then
      vim.api.nvim_buf_delete(existing, { force = true })
    end
  end)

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
      -- The parser appends "\n" then splits on "\n", so content that already
      -- ends with "\n" yields an extra empty string at the end.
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
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.are.same({ "original content" }, lines)
    end)

    it("does not call fetch_target_file_content again when reusing a loaded buffer", function ()
      local fetch_spy = spy.new(function (_, _path)
          return "content", nil
        end)
      local review = { fetch_target_file_content = fetch_spy }

      tf.open(review, FILE)
      tf.open(review, FILE)

      assert.spy(fetch_spy).was_called(1)
    end)

    it("deletes an unloaded buffer with the same name and creates a fresh one", function ()
      -- Create a listed-but-unloaded buffer with the target name
      local old_buf = vim.api.nvim_create_buf(true, false)
      vim.api.nvim_buf_set_name(old_buf, BUF_NAME)
      vim.cmd("bunload " .. old_buf)
      assert.is_false(vim.api.nvim_buf_is_loaded(old_buf))

      tf.open(make_review("fresh content", nil), FILE)

      local new_buf = vim.fn.bufnr(BUF_NAME)
      assert.are_not.equal(-1, new_buf)
      assert.are_not.equal(old_buf, new_buf)
      assert.is_true(vim.api.nvim_buf_is_loaded(new_buf))
    end)
  end)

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
end)
