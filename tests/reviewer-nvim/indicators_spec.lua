describe("reviewer-nvim.ui.indicators", function ()
  local ind
  local bufnr
  local FILE = "src/foo.lua"
  local NS_NAME = "reviewer_nvim_discussions"

  local function get_marks()
    local ns = vim.api.nvim_get_namespaces()[NS_NAME]
    return vim.api.nvim_buf_get_extmarks(bufnr, ns, 0, -1, { details = true })
  end

  -- Build a minimal discussion object.
  local function discussion(path, line, n_comments)
    local comments = {}
    for i = 1, n_comments do
      comments[i] = { author = "user" .. i, body = "body " .. i }
    end
    return { path = path, line = line, comments = comments }
  end

  before_each(function ()
    package.loaded["reviewer-nvim.ui.indicators"] = nil
    ind = require("reviewer-nvim.ui.indicators")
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
      assert.is_function(ind.apply)
    end)

    it("exports clear() as a function", function ()
      assert.is_function(ind.clear)
    end)
  end)

  describe("apply() path filtering", function ()
    it("renders a discussion whose .path matches file_path", function ()
      ind.apply(bufnr, { discussion(FILE, 1, 1) }, FILE)
      assert.are.equal(1, #get_marks())
    end)

    it("does not render a discussion whose .path differs from file_path", function ()
      ind.apply(bufnr, { discussion("other/file.lua", 1, 1) }, FILE)
      assert.are.equal(0, #get_marks())
    end)

    it("renders nothing when the discussions list is empty", function ()
      ind.apply(bufnr, {}, FILE)
      assert.are.equal(0, #get_marks())
    end)

    it("renders only the matching discussions when the list is mixed", function ()
      local discussions = {
        discussion(FILE, 1, 1), discussion("other.lua", 2, 1), discussion(FILE, 3, 1), discussion("another.lua", 4, 1)
      }
      ind.apply(bufnr, discussions, FILE)
      assert.are.equal(2, #get_marks())
    end)
  end)

  describe("apply() sign decoration", function ()
    it("sets sign_text to 💬", function ()
      ind.apply(bufnr, { discussion(FILE, 1, 1) }, FILE)
      assert.are.equal("💬", get_marks()[1][4].sign_text)
    end)

    it("uses ReviewerNvimDiscussion as the sign_hl_group", function ()
      ind.apply(bufnr, { discussion(FILE, 1, 1) }, FILE)
      assert.are.equal("ReviewerNvimDiscussion", get_marks()[1][4].sign_hl_group)
    end)

    it("places the sign at row (discussion.line - 1) [0-indexed]", function ()
      ind.apply(bufnr, { discussion(FILE, 3, 1) }, FILE)
      assert.are.equal(2, get_marks()[1][2])
    end)
  end)

  describe("apply() virtual text", function ()
    it("appends virt_text at end-of-line (virt_text_pos = 'eol')", function ()
      ind.apply(bufnr, { discussion(FILE, 1, 1) }, FILE)
      assert.are.equal("eol", get_marks()[1][4].virt_text_pos)
    end)

    it("shows '1 comment' (singular) when a discussion has exactly one comment", function ()
      ind.apply(bufnr, { discussion(FILE, 1, 1) }, FILE)
      local text = get_marks()[1][4].virt_text[1][1]
      assert.truthy(text:find("1 comment", 1, true))
      assert.is_nil(text:find("1 comments", 1, true))
    end)

    it("shows 'N comments' (plural) when a discussion has more than one comment", function ()
      ind.apply(bufnr, { discussion(FILE, 1, 3) }, FILE)
      local text = get_marks()[1][4].virt_text[1][1]
      assert.truthy(text:find("3 comments", 1, true))
    end)

    it("uses ReviewerNvimDiscussion as the highlight group for the virtual text", function ()
      ind.apply(bufnr, { discussion(FILE, 1, 1) }, FILE)
      assert.are.equal("ReviewerNvimDiscussion", get_marks()[1][4].virt_text[1][2])
    end)
  end)

  describe("apply() out-of-range line handling", function ()
    it("skips a discussion whose .line is greater than the buffer line count", function ()
      -- buffer has 5 lines; line 6 is out of range
      ind.apply(bufnr, { discussion(FILE, 6, 1) }, FILE)
      assert.are.equal(0, #get_marks())
    end)

    it("skips a discussion whose .line is 0 (row would be -1)", function ()
      ind.apply(bufnr, { discussion(FILE, 0, 1) }, FILE)
      assert.are.equal(0, #get_marks())
    end)

    it("renders a discussion on the last valid line of the buffer", function ()
      -- buffer has 5 lines; line 5 → row 4 is the last valid row
      ind.apply(bufnr, { discussion(FILE, 5, 1) }, FILE)
      local marks = get_marks()
      assert.are.equal(1, #marks)
      assert.are.equal(4, marks[1][2])
    end)
  end)

  describe("apply() multiple discussions", function ()
    it("renders all matching discussions in the list", function ()
      local discussions = { discussion(FILE, 1, 1), discussion(FILE, 2, 2), discussion(FILE, 3, 4) }
      ind.apply(bufnr, discussions, FILE)
      assert.are.equal(3, #get_marks())
    end)

    it("places each extmark on the correct row", function ()
      local discussions = { discussion(FILE, 1, 1), discussion(FILE, 3, 1), discussion(FILE, 5, 1) }
      ind.apply(bufnr, discussions, FILE)
      local marks = get_marks()
      assert.are.equal(0, marks[1][2])
      assert.are.equal(2, marks[2][2])
      assert.are.equal(4, marks[3][2])
    end)
  end)

  describe("apply() clears previous markers before re-applying", function ()
    it("removes markers from a prior apply() call", function ()
      ind.apply(bufnr, { discussion(FILE, 1, 1), discussion(FILE, 2, 1) }, FILE)
      ind.apply(bufnr, {}, FILE)
      assert.are.equal(0, #get_marks())
    end)

    it("does not double-mark a line when apply() is called twice with the same discussions", function ()
      local discussions = { discussion(FILE, 1, 1) }
      ind.apply(bufnr, discussions, FILE)
      ind.apply(bufnr, discussions, FILE)
      assert.are.equal(1, #get_marks())
    end)
  end)

  describe("clear()", function ()
    it("removes all extmarks in the namespace", function ()
      ind.apply(bufnr, {
        discussion(FILE, 1, 1),
        discussion(FILE, 3, 2)
      }, FILE
      )
      assert.truthy(#get_marks() > 0)
      ind.clear(bufnr)
      assert.are.equal(0, #get_marks())
    end)

    it("does not error when called on a buffer with no extmarks", function ()
      assert.has_no_error(function ()
        ind.clear(bufnr)
      end)
    end)

    it("does not affect extmarks placed in a different namespace", function ()
      local other_ns = vim.api.nvim_create_namespace("test_ind_other_ns")
      vim.api.nvim_buf_set_extmark(bufnr, other_ns, 0, 0, { sign_text = "X" })

      ind.apply(bufnr, { discussion(FILE, 1, 1) }, FILE)
      ind.clear(bufnr)

      local other_marks = vim.api.nvim_buf_get_extmarks(bufnr, other_ns, 0, -1, {})
      assert.are.equal(1, #other_marks)
    end)
  end)
end)
