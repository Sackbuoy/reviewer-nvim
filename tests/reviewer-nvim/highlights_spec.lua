describe("reviewer-nvim.ui.highlights", function ()
  local hl
  local bufnr
  local NS_NAME = "reviewer_nvim_diff"

  local function get_marks()
    local ns = vim.api.nvim_get_namespaces()[NS_NAME]
    return vim.api.nvim_buf_get_extmarks(bufnr, ns, 0, -1, { details = true })
  end

  -- Convenience: a diff with nothing in it
  local function empty_diff()
    return { added_lines = {}, deleted_at = {}, changed_ranges = {} }
  end

  before_each(function ()
    package.loaded["reviewer-nvim.ui.highlights"] = nil
    hl = require("reviewer-nvim.ui.highlights")
    bufnr = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {
      "line 1",
      "line 2",
      "line 3",
      "line 4",
      "line 5"
    })
  end)

  after_each(function ()
    if vim.api.nvim_buf_is_valid(bufnr) then
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
  end)

  describe("module surface", function ()
    it("exports apply() as a function", function ()
      assert.is_function(hl.apply)
    end)

    it("exports clear() as a function", function ()
      assert.is_function(hl.clear)
    end)
  end)

  describe("apply() with empty diff", function ()
    it("does not error when all diff fields are empty tables", function ()
      assert.has_no_error(function ()
        hl.apply(bufnr, empty_diff())
      end)
    end)

    it("leaves the buffer with no extmarks in the namespace", function ()
      hl.apply(bufnr, empty_diff())
      assert.are.equal(0, #get_marks())
    end)
  end)

  describe("apply() added_lines", function ()
    it("adds a highlight extmark for each line in diff.added_lines", function ()
      hl.apply(bufnr, { added_lines = { 1, 2, 3 }, deleted_at = {}, changed_ranges = {} })
      assert.are.equal(3, #get_marks())
    end)

    it("uses the DiffAdd highlight group", function ()
      hl.apply(bufnr, { added_lines = { 1 }, deleted_at = {}, changed_ranges = {} })
      assert.are.equal("DiffAdd", get_marks()[1][4].hl_group)
    end)

    it("extmark starts at col 0", function ()
      hl.apply(bufnr, { added_lines = { 1 }, deleted_at = {}, changed_ranges = {} })
      assert.are.equal(0, get_marks()[1][3])
    end)

    it("uses 0-indexed rows (diff line 1 → row 0)", function ()
      hl.apply(bufnr, { added_lines = { 1 }, deleted_at = {}, changed_ranges = {} })
      assert.are.equal(0, get_marks()[1][2])
    end)

    it("handles multiple added lines", function ()
      hl.apply(bufnr, { added_lines = { 1, 3, 5 }, deleted_at = {}, changed_ranges = {} })
      local marks = get_marks()
      assert.are.equal(3, #marks)
      assert.are.equal(0, marks[1][2])
      assert.are.equal(2, marks[2][2])
      assert.are.equal(4, marks[3][2])
    end)
  end)

  describe("apply() deleted_at", function ()
    it("adds a sign extmark for each entry in diff.deleted_at", function ()
      hl.apply(bufnr, { added_lines = {}, deleted_at = { 3 }, changed_ranges = {} })
      assert.are.equal(1, #get_marks())
    end)

    it("sign_text is ▾", function ()
      hl.apply(bufnr, { added_lines = {}, deleted_at = { 3 }, changed_ranges = {} })
      assert.are.equal("▾", get_marks()[1][4].sign_text:gsub("%s+", ""))
    end)

    it("uses the DiffDelete sign_hl_group", function ()
      hl.apply(bufnr, { added_lines = {}, deleted_at = { 3 }, changed_ranges = {} })
      assert.are.equal("DiffDelete", get_marks()[1][4].sign_hl_group)
    end)

    it("places the sign at row (deleted_at_line - 2)", function ()
      -- deleted_at line 3: row = max(0, 3 - 2) = 1
      hl.apply(bufnr, { added_lines = {}, deleted_at = { 3 }, changed_ranges = {} })
      assert.are.equal(1, get_marks()[1][2])
    end)

    it("clamps to row 0 when deleted_at_line is 1 (top-of-file deletion)", function ()
      -- row = max(0, 1 - 2) = max(0, -1) = 0
      hl.apply(bufnr, { added_lines = {}, deleted_at = { 1 }, changed_ranges = {} })
      assert.are.equal(0, get_marks()[1][2])
    end)

    it("handles multiple deletion indicators", function ()
      -- line 2 → row 0, line 4 → row 2
      hl.apply(bufnr, { added_lines = {}, deleted_at = { 2, 4 }, changed_ranges = {} })
      local marks = get_marks()
      assert.are.equal(2, #marks)
      assert.are.equal(0, marks[1][2])
      assert.are.equal(2, marks[2][2])
    end)
  end)

  describe("apply() changed_ranges", function ()
    it("adds an extmark for each entry in diff.changed_ranges", function ()
      hl.apply(bufnr, {
        added_lines = {},
        deleted_at = {},
        changed_ranges = { { line = 1, col_start = 0, col_end = 3 } }
      })
      assert.are.equal(1, #get_marks())
    end)

    it("uses the DiffText hl_group", function ()
      hl.apply(bufnr, {
        added_lines = {},
        deleted_at = {},
        changed_ranges = { { line = 1, col_start = 0, col_end = 3 } }
      })
      assert.are.equal("DiffText", get_marks()[1][4].hl_group)
    end)

    it("extmark starts at change.col_start", function ()
      hl.apply(bufnr, {
        added_lines = {},
        deleted_at = {},
        changed_ranges = { { line = 1, col_start = 2, col_end = 5 } }
      })
      assert.are.equal(2, get_marks()[1][3])
    end)

    it("extmark ends at change.col_end", function ()
      hl.apply(bufnr, {
        added_lines = {},
        deleted_at = {},
        changed_ranges = { { line = 1, col_start = 2, col_end = 5 } }
      })
      assert.are.equal(5, get_marks()[1][4].end_col)
    end)

    it("uses 0-indexed rows (change.line 1 → row 0)", function ()
      hl.apply(bufnr, {
        added_lines = {},
        deleted_at = {},
        changed_ranges = { { line = 1, col_start = 0, col_end = 3 } }
      })
      assert.are.equal(0, get_marks()[1][2])
    end)

    it("sets priority to 200", function ()
      hl.apply(bufnr, {
        added_lines = {},
        deleted_at = {},
        changed_ranges = { { line = 1, col_start = 0, col_end = 3 } }
      })
      assert.are.equal(200, get_marks()[1][4].priority)
    end)

    it("handles multiple changed ranges on the same line", function ()
      hl.apply(bufnr, {
        added_lines = {},
        deleted_at = {},
        changed_ranges = {
          { line = 1, col_start = 0, col_end = 2 },
          { line = 1, col_start = 4, col_end = 6 }
        }
      })
      assert.are.equal(2, #get_marks())
    end)

    it("handles changed ranges on different lines", function ()
      hl.apply(bufnr, {
        added_lines = {},
        deleted_at = {},
        changed_ranges = {
          { line = 1, col_start = 0, col_end = 2 },
          { line = 3, col_start = 0, col_end = 2 }
        }
      })
      local marks = get_marks()
      assert.are.equal(2, #marks)
      assert.are.equal(0, marks[1][2])
      assert.are.equal(2, marks[2][2])
    end)
  end)

  describe("apply() clears previous decorations before re-applying", function ()
    it("removes extmarks from a prior apply() call", function ()
      hl.apply(bufnr, { added_lines = { 1, 2, 3 }, deleted_at = {}, changed_ranges = {} })
      hl.apply(bufnr, empty_diff())
      assert.are.equal(0, #get_marks())
    end)

    it("does not accumulate duplicate extmarks on successive calls with the same diff", function ()
      local diff = { added_lines = { 1 }, deleted_at = {}, changed_ranges = {} }
      hl.apply(bufnr, diff)
      hl.apply(bufnr, diff)
      assert.are.equal(1, #get_marks())
    end)
  end)

  describe("clear()", function ()
    it("removes all extmarks in the namespace", function ()
      hl.apply(bufnr, {
        added_lines    = { 1, 2 },
        deleted_at     = { 3 },
        changed_ranges = { { line = 4, col_start = 0, col_end = 3 } }
      })
      assert.truthy(#get_marks() > 0)
      hl.clear(bufnr)
      assert.are.equal(0, #get_marks())
    end)

    it("does not error when called on a buffer with no extmarks", function ()
      assert.has_no_error(function ()
        hl.clear(bufnr)
      end)
    end)

    it("does not affect extmarks in other namespaces", function ()
      local other_ns = vim.api.nvim_create_namespace("test_hl_other_ns")
      vim.api.nvim_buf_set_extmark(bufnr, other_ns, 0, 0, { sign_text = "X" })

      hl.apply(bufnr, { added_lines = { 1 }, deleted_at = {}, changed_ranges = {} })
      hl.clear(bufnr)

      local other_marks = vim.api.nvim_buf_get_extmarks(bufnr, other_ns, 0, -1, {})
      assert.are.equal(1, #other_marks)
    end)
  end)
end)
