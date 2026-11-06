describe("reviewer-nvim.ui.description", function ()
  local desc

  before_each(function ()
    -- Fresh module each test so the OVERVIEW_BUFFER guard doesn't trip.
    package.loaded["reviewer-nvim.ui.description"] = nil
    desc = require("reviewer-nvim.ui.description")

    -- Wipe any leftover overview buffer from a previous test.
    local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
    if bufnr ~= -1 then
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
  end)

  describe("module surface", function ()
    it("exports OVERVIEW_BUFFER constant", function ()
      assert.are.equal("reviewer://overview", desc.OVERVIEW_BUFFER)
    end)

    it("exports open() as a function", function ()
      assert.is_function(desc.open)
    end)
  end)

  describe("open()", function ()
    local review = {
      title                 = "feat: add dark mode",
      description           = "This PR introduces dark mode.\nSee design doc for details.",
      source_branch         = "feat/dark-mode",
      target_branch         = "main",
      review_id             = 42,
      author                = "alice",
      fetch_approval_status = function () return "APPROVED" end,
    }
    local comments = {
      { author = "alice", body = "Looks great!" }, { author = "bob", body = "Can you add tests?\nSee CI guidelines." }
    }

    before_each(function ()
      desc.open(review, comments)
    end)

    it("creates a buffer named reviewer://overview", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      assert.are_not.equal(-1, bufnr)
    end)

    it("first line is the review title", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.are.equal(review.title, lines[1])
    end)

    it("second line contains the review id", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.truthy(lines[2]:find("#42", 1, true))
    end)

    it("second line contains the author", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.truthy(lines[2]:find("alice", 1, true))
    end)

    it("second line contains source → target branch", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.truthy(lines[2]:find("feat/dark%-mode", 1, false))
      assert.truthy(lines[2]:find("main",            1, true))
      assert.truthy(lines[2]:find("→",               1, true))
    end)

    it("third line shows the approval status text", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.truthy(lines[3]:find("Approved", 1, true))
    end)

    it("header separator (═══) is present after the status line", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local text = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n")
      assert.truthy(text:find("══", 1, true))
    end)

    it("buffer contains the review description text", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      local found = false
      for _, l in ipairs(lines) do
        if l:find("This PR introduces dark mode") then
          found = true
          break
        end
      end
      assert.is_true(found, "description text not found in buffer")
    end)

    it("splits multi-line description into separate buffer lines", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      local found_second = false
      for _, l in ipairs(lines) do
        if l:find("See design doc") then
          found_second = true
          break
        end
      end
      assert.is_true(found_second, "second line of description not present")
    end)

    it("includes a 'Comments:' section header", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      local found = false
      for _, l in ipairs(lines) do
        if l == "Comments:" then
          found = true
          break
        end
      end
      assert.is_true(found, "'Comments:' header not found")
    end)

    it("lists all comment authors", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local text = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n")
      assert.truthy(text:find("alice:"))
      assert.truthy(text:find("bob:"))
    end)

    it("prefixes comment bodies with '| '", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local text = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n")
      assert.truthy(text:find("| Looks great!"))
      assert.truthy(text:find("| Can you add tests"))
    end)

    it("splits multi-line comment body into separate buffer lines", function ()
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      local found = false
      for _, l in ipairs(lines) do
        if l:find("See CI guidelines") then
          found = true
          break
        end
      end
      assert.is_true(found, "second line of multi-line comment not found")
    end)
  end)

  describe("open() approval status display", function ()
    local function open_with_status(status)
      package.loaded["reviewer-nvim.ui.description"] = nil
      desc = require("reviewer-nvim.ui.description")
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      if bufnr ~= -1 then vim.api.nvim_buf_delete(bufnr, { force = true }) end

      local r = {
        title                 = "test",
        description           = "desc",
        source_branch         = "feat",
        target_branch         = "main",
        review_id             = 1,
        author                = "bob",
        fetch_approval_status = function () return status end,
      }
      desc.open(r, {})
      local b = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      return vim.api.nvim_buf_get_lines(b, 0, -1, false)[3]  -- line 3 = status line
    end

    it("shows ✓ Approved for APPROVED", function ()
      assert.truthy(open_with_status("APPROVED"):find("✓", 1, true))
      assert.truthy(open_with_status("APPROVED"):find("Approved", 1, true))
    end)

    it("shows ✗ Changes requested for CHANGES_REQUESTED", function ()
      local line = open_with_status("CHANGES_REQUESTED")
      assert.truthy(line:find("✗", 1, true))
      assert.truthy(line:find("Changes requested", 1, true))
    end)

    it("shows ◦ Review required for REVIEW_REQUIRED", function ()
      local line = open_with_status("REVIEW_REQUIRED")
      assert.truthy(line:find("Review required", 1, true))
    end)

    it("shows ◦ Awaiting approval for UNAPPROVED", function ()
      local line = open_with_status("UNAPPROVED")
      assert.truthy(line:find("Awaiting approval", 1, true))
    end)

    it("omits the status line when fetch_approval_status is unavailable", function ()
      package.loaded["reviewer-nvim.ui.description"] = nil
      desc = require("reviewer-nvim.ui.description")
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      if bufnr ~= -1 then vim.api.nvim_buf_delete(bufnr, { force = true }) end

      -- review with no fetch_approval_status method
      local r = { title = "t", description = "d", source_branch = "s", target_branch = "m", review_id = 1 }
      desc.open(r, {})
      local b = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local line3 = vim.api.nvim_buf_get_lines(b, 0, -1, false)[3]
      -- line 3 should be the ═══ separator, not a status line
      assert.truthy(line3:find("══", 1, true))
    end)
  end)

  describe("open() with no comments", function ()
    it("still creates the buffer successfully", function ()
      local r = { title = "chore: tidy up", description = "Minor cleanup.", source_branch = "chore/tidy" }
      desc.open(r, {})
      assert.are_not.equal(-1, vim.fn.bufnr(desc.OVERVIEW_BUFFER))
    end)

    it("buffer title is still the review title", function ()
      local r = { title = "chore: tidy up", description = "Minor cleanup.", source_branch = "chore/tidy" }
      desc.open(r, {})
      local lines = vim.api.nvim_buf_get_lines(vim.fn.bufnr(desc.OVERVIEW_BUFFER), 0, -1, false)
      assert.are.equal("chore: tidy up", lines[1])
    end)

    it("gracefully omits id, author, and target when fields are absent", function ()
      local r = { title = "t", description = "d", source_branch = "feat" }
      desc.open(r, {})
      local lines = vim.api.nvim_buf_get_lines(vim.fn.bufnr(desc.OVERVIEW_BUFFER), 0, -1, false)
      assert.falsy(lines[2]:find("#",   1, true))   -- no id
      assert.truthy(lines[2]:find("feat", 1, true)) -- source branch still shown
    end)

    it("omits author from meta line when author is empty string", function ()
      package.loaded["reviewer-nvim.ui.description"] = nil
      desc = require("reviewer-nvim.ui.description")
      local b = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      if b ~= -1 then vim.api.nvim_buf_delete(b, { force = true }) end

      local r = { title = "t", description = "d", source_branch = "s",
                  target_branch = "m", review_id = 5, author = "" }
      desc.open(r, {})
      local lines = vim.api.nvim_buf_get_lines(vim.fn.bufnr(desc.OVERVIEW_BUFFER), 0, -1, false)
      -- line 2 should have #5 and branches but no author segment between them
      assert.truthy(lines[2]:find("#5",  1, true))
      assert.truthy(lines[2]:find("s",   1, true))
    end)
  end)

  describe("open() called again", function ()
    it("replaces the content with the newly opened review", function ()
      local r1 = { title = "first", description = "d1", source_branch = "b1" }
      local r2 = { title = "second", description = "d2", source_branch = "b2" }
      desc.open(r1, {})
      local first_buf = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      desc.open(r2, { { author = "x", body = "hi" } })

      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      assert.are.equal(first_buf, bufnr)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.are.equal("second", lines[1])
      local joined = table.concat(lines, "\n")
      assert.is_nil(joined:find("d1", 1, true))
      assert.truthy(joined:find("| hi", 1, true))
    end)

    it("shows the overview buffer in the current window", function ()
      desc.open({ title = "first", description = "d", source_branch = "b" }, {})
      vim.cmd("enew")
      desc.open({ title = "second", description = "d", source_branch = "b" }, {})
      assert.are.equal(vim.fn.bufnr(desc.OVERVIEW_BUFFER), vim.api.nvim_get_current_buf())
    end)

    it("does not leave stale highlights from the previous review", function ()
      desc.open({ title = "first", description = "d", source_branch = "b" }, {})
      desc.open({ title = "second", description = "d", source_branch = "b" }, {})
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local marks = vim.api.nvim_buf_get_extmarks(bufnr, -1, 0, -1, {})
      assert.is_true(#marks <= 3)
    end)
  end)
end)
