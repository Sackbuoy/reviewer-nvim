describe("reviewer-nvim.helpers", function ()
  local helpers

  before_each(function ()
    package.loaded["reviewer-nvim.helpers"] = nil
    helpers = require("reviewer-nvim.helpers")
  end)

  describe("get_git_upstream_url()", function ()
    local orig_popen
    local orig_getenv

    before_each(function ()
      orig_popen = io.popen
      orig_getenv = os.getenv
      -- Default: GIT_REMOTE = "origin" so the command string never contains nil
      os.getenv = function (var)
        if var == "GIT_REMOTE" then return "origin" end
        return orig_getenv(var)
      end
    end)

    after_each(function ()
      io.popen = orig_popen
      os.getenv = orig_getenv
    end)

    -- Helper: build a fake popen handle
    local function fake_handle(output, ok)
      return {
        read  = function (_, _) return output end,
        close = function (_)
          if ok then
            return true, "exit", 0
          else
            return nil, "exit", 1
          end
        end
      }
    end

    it("returns a trimmed URL with no trailing newline or whitespace", function ()
      io.popen = function (_) return fake_handle("https://github.com/u/r.git\n", true) end
      local url, err = helpers.get_git_upstream_url()
      assert.is_nil(err)
      assert.are.equal("https://github.com/u/r.git", url)
    end)

    it("defaults to the configured remote (origin) when GIT_REMOTE is unset", function ()
      local captured_cmd
      os.getenv = function (var)
        if var == "GIT_REMOTE" then return nil end
        return orig_getenv(var)
      end
      io.popen = function (cmd)
        captured_cmd = cmd
        return fake_handle("https://example.com/repo.git", true)
      end
      helpers.get_git_upstream_url()
      assert.truthy(captured_cmd:find("remote.origin.url", 1, true))
    end)

    it("uses config.remote when GIT_REMOTE is unset", function ()
      local config = require("reviewer-nvim.config")
      local saved = config.options.remote
      config.options.remote = "fork"
      os.getenv = function (var)
        if var == "GIT_REMOTE" then return nil end
        return orig_getenv(var)
      end
      local captured_cmd
      io.popen = function (cmd)
        captured_cmd = cmd
        return fake_handle("https://example.com/repo.git", true)
      end
      helpers.get_git_upstream_url()
      config.options.remote = saved
      assert.truthy(captured_cmd:find("remote.fork.url", 1, true))
    end)

    it("uses the value of the GIT_REMOTE environment variable to build the git command", function ()
      local captured_cmd
      os.getenv = function (var)
        if var == "GIT_REMOTE" then return "upstream" end
        return orig_getenv(var)
      end
      io.popen = function (cmd)
        captured_cmd = cmd
        return fake_handle("https://example.com/repo.git", true)
      end
      helpers.get_git_upstream_url()
      assert.truthy(captured_cmd:find("remote.upstream.url", 1, true))
    end)

    it("returns nil and an error string when io.popen fails", function ()
      io.popen = function (_) return nil end
      local url, err = helpers.get_git_upstream_url()
      assert.is_nil(url)
      assert.are.equal("failed to invoke git", err)
    end)

    it("returns nil and an error string when git exits with a non-zero code", function ()
      io.popen = function (_) return fake_handle("", false) end
      local url, err = helpers.get_git_upstream_url()
      assert.is_nil(url)
      assert.is_not_nil(err)
    end)

    it("returns nil and an error string when the result string is empty", function ()
      -- ok is true but result is empty – the function treats this as a failure
      io.popen = function (_) return fake_handle("", true) end
      local url, err = helpers.get_git_upstream_url()
      assert.is_nil(url)
      assert.is_not_nil(err)
    end)

    it("returns nil and an error string when GIT_REMOTE points to a non-existent remote", function ()
      io.popen = function (_)
        return fake_handle("error: key does not contain a section: remote..url\n", false)
      end
      local url, err = helpers.get_git_upstream_url()
      assert.is_nil(url)
      assert.is_not_nil(err)
    end)
  end)

  describe("clean_error()", function ()
    it("strips mlua's prefix, the Lua location and the traceback", function ()
      local raw = "runtime error: `gh pr list` failed: not logged in\nstack traceback:\n\t[C]: in ?"
      assert.are.equal("`gh pr list` failed: not logged in", helpers.clean_error(raw))
    end)

    it("strips a :command callback wrapper and source location", function ()
      local raw = "Vim:Lua :command callback: .../lua/reviewer-nvim/helpers.lua:42: no git remote 'origin' here"
      assert.are.equal("no git remote 'origin' here", helpers.clean_error(raw))
    end)

    it("leaves plain messages alone", function ()
      assert.are.equal("boom", helpers.clean_error("boom"))
    end)
  end)

  describe("guard()", function ()
    it("turns an error into one ERROR notification", function ()
      local n = stub(vim, "notify")
      helpers.guard(function () error("runtime error: nope") end)()
      assert.stub(n).was_called_with("reviewer: nope", vim.log.levels.ERROR)
      n:revert()
    end)

    it("passes arguments through and stays quiet on success", function ()
      local n = stub(vim, "notify")
      local got
      helpers.guard(function (x) got = x end)(42)
      assert.are.equal(42, got)
      assert.stub(n).was_not_called()
      n:revert()
    end)
  end)

  describe("current_branch()", function ()
    it("returns the checked-out branch name in a git repo", function ()
      local b = helpers.current_branch()
      assert.is_string(b)
      assert.are_not.equal("", b)
    end)
  end)

  describe("reviewer()", function ()
    local native
    local orig_new_reviewer
    local new_reviewer_spy

    before_each(function ()
      native = require("libreviewer_native")
      orig_new_reviewer = native.new_reviewer

      -- Default URL so tests that don't care about it still work
      helpers.get_git_upstream_url = function ()
        return "https://github.com/user/repo.git", nil
      end

      -- Spy wrapping a stub reviewer; records calls and returns a usable object
      new_reviewer_spy = spy.new(function (_url)
        return { set_reviews = function (_) end }
      end)
      native.new_reviewer = new_reviewer_spy
    end)

    after_each(function ()
      native.new_reviewer = orig_new_reviewer
    end)

    it("errors when get_git_upstream_url() returns nil", function ()
      helpers.get_git_upstream_url = function ()
        return nil, "no remote configured"
      end
      assert.has_error(function () helpers.reviewer() end)
    end)

    it("creates a new reviewer via reviewer_native.new_reviewer on first call", function ()
      helpers.get_git_upstream_url = function ()
        return "https://github.com/u/r.git", nil
      end
      helpers.reviewer()
      assert.spy(new_reviewer_spy).was_called_with("https://github.com/u/r.git")
    end)

    it("does not fetch reviews itself (callers fetch fresh lists)", function ()
      local set_reviews_spy = spy.new(function (_) end)
      native.new_reviewer = function (_) return { set_reviews = set_reviews_spy } end
      helpers.reviewer()
      assert.spy(set_reviews_spy).was_not_called()
    end)

    it("errors with a readable message when there is no remote", function ()
      helpers.get_git_upstream_url = function () return nil, "no git remote 'origin' here" end
      local ok, err = pcall(helpers.reviewer)
      assert.is_false(ok)
      assert.are.equal("no git remote 'origin' here", err)
    end)

    it("returns the cached reviewer on a second call for the same upstream URL", function ()
      local r1 = helpers.reviewer()
      local r2 = helpers.reviewer()
      assert.are.equal(r1, r2)
      assert.spy(new_reviewer_spy).was_called(1)
    end)

    it("creates a new reviewer when the upstream URL differs from the cached one", function ()
      local urls = { "https://github.com/u/r1.git", "https://github.com/u/r2.git" }
      local idx = 0
      helpers.get_git_upstream_url = function ()
        idx = idx + 1
        return urls[idx], nil
      end

      helpers.reviewer()
      helpers.reviewer()

      assert.spy(new_reviewer_spy).was_called(2)
    end)
  end)
end)
