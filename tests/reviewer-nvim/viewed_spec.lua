describe("reviewer-nvim.viewed", function ()
  local v
  local files = { { path = "a" }, { path = "b" }, { path = "c" } }

  before_each(function ()
    package.loaded["reviewer-nvim.viewed"] = nil
    v = require("reviewer-nvim.viewed")
  end)

  it("starts with nothing viewed", function ()
    assert.is_false(v.is_viewed("a"))
    assert.are.equal(0, v.count(files))
  end)

  it("mark / unmark", function ()
    v.mark("a")
    assert.is_true(v.is_viewed("a"))
    v.unmark("a")
    assert.is_false(v.is_viewed("a"))
  end)

  it("toggle returns the new state", function ()
    assert.is_true(v.toggle("a"))
    assert.is_false(v.toggle("a"))
  end)

  it("count only counts files in the given list", function ()
    v.mark("a"); v.mark("zzz")
    assert.are.equal(1, v.count(files))
  end)

  it("reset clears everything", function ()
    v.mark("a")
    v.reset()
    assert.is_false(v.is_viewed("a"))
  end)

  describe("next_unviewed()", function ()
    it("returns the first unviewed file after the index", function ()
      v.mark("b")
      assert.are.equal(3, v.next_unviewed(files, 1))
    end)

    it("wraps around", function ()
      v.mark("c")
      assert.are.equal(1, v.next_unviewed(files, 2))
    end)

    it("starts from the top when index is 0", function ()
      assert.are.equal(1, v.next_unviewed(files, 0))
    end)

    it("can return the current file if it is the only unviewed one", function ()
      v.mark("a"); v.mark("c")
      assert.are.equal(2, v.next_unviewed(files, 2))
    end)

    it("returns nil when all are viewed", function ()
      v.mark("a"); v.mark("b"); v.mark("c")
      assert.is_nil(v.next_unviewed(files, 1))
    end)

    it("returns nil for an empty list", function ()
      assert.is_nil(v.next_unviewed({}, 0))
    end)
  end)
end)

describe("reviewer-nvim.viewed persistence", function ()
  local v, store

  before_each(function ()
    package.loaded["reviewer-nvim.viewed"] = nil
    v = require("reviewer-nvim.viewed")
    store = vim.fn.tempname() .. "/viewed.json"
    v.store_path = store
  end)

  local function no_changes() return {} end

  it("remembers viewed files for the same review", function ()
    v.load("https://x/pr/1", "aaa", no_changes)
    v.mark("a.lua")
    v.mark("b.lua")
    v.unmark("b.lua")
    package.loaded["reviewer-nvim.viewed"] = nil -- like restarting Neovim
    local v2 = require("reviewer-nvim.viewed")
    v2.store_path = store
    v2.load("https://x/pr/1", "aaa", no_changes)
    assert.is_true(v2.is_viewed("a.lua"))
    assert.is_false(v2.is_viewed("b.lua"))
  end)

  it("keeps reviews apart", function ()
    v.load("https://x/pr/1", "aaa", no_changes)
    v.mark("a.lua")
    v.load("https://x/pr/2", "bbb", no_changes)
    assert.is_false(v.is_viewed("a.lua"))
  end)

  it("un-views a file that changed since it was viewed, keeps the others", function ()
    v.load("https://x/pr/1", "old", no_changes)
    v.mark("changed.lua")
    v.mark("same.lua")
    local asked
    v.load("https://x/pr/1", "new", function (sha) asked = sha; return { ["changed.lua"] = true } end)
    assert.are.equal("old", asked)
    assert.is_false(v.is_viewed("changed.lua"))
    assert.is_true(v.is_viewed("same.lua"))
  end)

  it("treats files as unviewed when the change can't be determined", function ()
    v.load("https://x/pr/1", "old", no_changes)
    v.mark("a.lua")
    v.load("https://x/pr/1", "new", function () return nil end)
    assert.is_false(v.is_viewed("a.lua"))
  end)

  it("does not save anything in in-memory mode", function ()
    v.reset()
    v.mark("a.lua")
    assert.are.equal(0, vim.fn.filereadable(store))
  end)

  it("survives a corrupt store file", function ()
    vim.fn.mkdir(vim.fn.fnamemodify(store, ":h"), "p")
    vim.fn.writefile({ "{not json" }, store)
    assert.has_no.errors(function () v.load("https://x/pr/1", "aaa", no_changes) end)
    v.mark("a.lua")
    assert.is_true(v.is_viewed("a.lua"))
  end)
end)
