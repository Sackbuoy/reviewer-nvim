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
      title         = "feat: add dark mode",
      description   = "This PR introduces dark mode.\nSee design doc for details.",
      source_branch = "feat/dark-mode"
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

  describe("open() with no comments", function ()
    it("still creates the buffer successfully", function ()
      local r = { title = "chore: tidy up", description = "Minor cleanup.", source_branch = "chore/tidy" }
      desc.open(r, {})
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      assert.are_not.equal(-1, bufnr)
    end)

    it("buffer title is still the review title", function ()
      local r = { title = "chore: tidy up", description = "Minor cleanup.", source_branch = "chore/tidy" }
      desc.open(r, {})
      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.are.equal("chore: tidy up", lines[1])
    end)
  end)

  describe("open() idempotency", function ()
    it("does not overwrite the buffer if it already exists", function ()
      local r1 = { title = "first", description = "d1", source_branch = "b1" }
      local r2 = { title = "second", description = "d2", source_branch = "b2" }
      desc.open(r1, {})
      desc.open(r2, {}) -- should be a no-op

      local bufnr = vim.fn.bufnr(desc.OVERVIEW_BUFFER)
      local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
      assert.are.equal("first", lines[1])
    end)
  end)
end)
