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

  describe("git_checkout(branch)", function ()
    local orig_system
    local notify_stub

    before_each(function ()
      orig_system = vim.system
      notify_stub = stub(vim, "notify")
    end)

    after_each(function ()
      vim.system = orig_system
      notify_stub:revert()
    end)

    local function fake_system(code, stderr)
      return function (cmd)
        return { wait = function (_) return { code = code, stderr = stderr } end }
      end
    end

    it("calls vim.system with { 'git', 'checkout', <branch> }", function ()
      local captured
      vim.system = function (cmd)
        captured = cmd
        return { wait = function (_) return { code = 0, stderr = "" } end }
      end
      helpers.git_checkout("feature-branch")
      assert.are.same({ "git", "checkout", "feature-branch" }, captured)
    end)

    it("notifies with ERROR level when git exits with a non-zero code", function ()
      vim.system = fake_system(1, "error: pathspec 'bad' did not match")
      helpers.git_checkout("bad")
      assert.stub(notify_stub).was_called()
      assert.are.equal(vim.log.levels.ERROR, notify_stub.calls[1].refs[2])
    end)

    it("does not notify when git exits with code 0", function ()
      vim.system = fake_system(0, "")
      helpers.git_checkout("main")
      assert.stub(notify_stub).was_not_called()
    end)

    it("includes the stderr output in the error notification", function ()
      vim.system = fake_system(1, "pathspec 'ghost' did not match any file")
      helpers.git_checkout("ghost")
      local msg = notify_stub.calls[1].refs[1]
      assert.truthy(msg:find("pathspec 'ghost' did not match any file", 1, true))
    end)
  end)

  describe("reviewer()", function ()
    local native
    local orig_new_reviewer
    local new_reviewer_spy

    before_each(function ()
      native = package.loaded["libreviewer_native"]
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

    it("calls set_reviews() on a freshly created reviewer", function ()
      local set_reviews_spy = spy.new(function (_) end)
      native.new_reviewer = function (_) return { set_reviews = set_reviews_spy } end
      helpers.reviewer()
      assert.spy(set_reviews_spy).was_called()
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
