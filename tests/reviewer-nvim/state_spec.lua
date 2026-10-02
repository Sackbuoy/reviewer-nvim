local function reset(s)
  s.review = nil
  s.comments = nil
  s.discussions = nil
  s.files = nil
end

describe("reviewer-nvim.state", function ()
  local s

  before_each(function ()
    s = require("reviewer-nvim.state")
    reset(s)
  end)

  describe("initial state", function ()
    it("get_review() returns nil before anything is set", function ()
      assert.is_nil(s.get_review())
    end)

    it("get_comments() returns nil before anything is set", function ()
      assert.is_nil(s.get_comments())
    end)

    it("get_discussions() returns nil before anything is set", function ()
      assert.is_nil(s.get_discussions())
    end)

    it("get_files() returns nil before anything is set", function ()
      assert.is_nil(s.get_files())
    end)
  end)

  describe("set() with all arguments", function ()
    local fake_review = { title = "PR #42", id = 42 }
    local fake_comments = { { author = "alice", body = "LGTM" } }
    local fake_discussions = { { path = "src/foo.lua", line = 10, comments = {} } }
    local fake_files = { { path = "src/foo.lua", additions = 3, deletions = 1 } }

    before_each(function ()
      s.set(fake_review, fake_comments, fake_discussions, fake_files)
    end)

    it("stores and retrieves the review", function ()
      assert.are.equal(fake_review, s.get_review())
      assert.are.equal("PR #42", s.get_review().title)
    end)

    it("stores and retrieves comments", function ()
      assert.are.equal(fake_comments, s.get_comments())
      assert.are.equal("alice", s.get_comments()[1].author)
    end)

    it("stores and retrieves discussions", function ()
      assert.are.equal(fake_discussions, s.get_discussions())
      assert.are.equal("src/foo.lua", s.get_discussions()[1].path)
    end)

    it("stores and retrieves files", function ()
      assert.are.equal(fake_files, s.get_files())
      assert.are.equal("src/foo.lua", s.get_files()[1].path)
    end)
  end)

  describe("set() with nil arguments preserves existing values", function ()
    local original_review = { title = "original" }
    local original_comments = { { author = "bob", body = "nit" } }

    before_each(function ()
      -- First call: populate everything
      s.set(original_review, original_comments, {}, {})
      -- Second call: nil for review and comments — they must survive
      s.set(nil, nil, { { path = "new.lua", line = 1, comments = {} } }, nil)
    end)

    it("does not overwrite review when nil is passed", function ()
      assert.are.equal(original_review, s.get_review())
    end)

    it("does not overwrite comments when nil is passed", function ()
      assert.are.equal(original_comments, s.get_comments())
    end)

    it("does update discussions when a new value is passed", function ()
      assert.are.equal("new.lua", s.get_discussions()[1].path)
    end)

    it("does not overwrite files when nil is passed", function ()
      -- files was set to {} in the first call; nil in the second must keep {}
      assert.is_table(s.get_files())
    end)
  end)

  describe("set() replaces values when non-nil arguments are given", function ()
    it("replaces review on a second call", function ()
      local r1 = { title = "first" }
      local r2 = { title = "second" }
      s.set(r1, nil, nil, nil)
      s.set(r2, nil, nil, nil)
      assert.are.equal("second", s.get_review().title)
    end)

    it("replaces files on a second call", function ()
      local f1 = { { path = "a.lua" } }
      local f2 = { { path = "b.lua" }, { path = "c.lua" } }
      s.set(nil, nil, nil, f1)
      s.set(nil, nil, nil, f2)
      local files = s.get_files()
      assert.are.equal(2, #files)
      assert.are.equal("b.lua", files[1].path)
    end)
  end)

  describe("hunk_starts", function ()
    before_each(function () reset(s) end)

    it("get_hunk_starts() returns {} (not nil) before anything is set", function ()
      assert.are.same({}, s.get_hunk_starts())
    end)

    it("set_hunk_starts() stores values that get_hunk_starts() retrieves", function ()
      s.set_hunk_starts({3, 10, 20})
      assert.are.same({3, 10, 20}, s.get_hunk_starts())
    end)

    it("set_hunk_starts() replaces the previous value on a second call", function ()
      s.set_hunk_starts({1, 2})
      s.set_hunk_starts({5, 15})
      assert.are.same({5, 15}, s.get_hunk_starts())
    end)

    it("set_hunk_starts({}) stores an empty table, not nil", function ()
      s.set_hunk_starts({1, 2})
      s.set_hunk_starts({})
      assert.are.same({}, s.get_hunk_starts())
    end)
  end)

  describe("edge cases", function ()
    it("accepts empty tables as valid values", function ()
      s.set({}, {}, {}, {})
      assert.is_table(s.get_review())
      assert.is_table(s.get_comments())
      assert.is_table(s.get_discussions())
      assert.is_table(s.get_files())
    end)

    it("accepts arbitrary value types (strings, numbers)", function ()
      -- The state module imposes no type constraints
      s.set("string-review", 0, false, 99)
      assert.are.equal("string-review", s.get_review())
      assert.are.equal(0, s.get_comments())
    end)
  end)
end)
