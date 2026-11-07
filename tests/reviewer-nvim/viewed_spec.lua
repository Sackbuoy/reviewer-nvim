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
