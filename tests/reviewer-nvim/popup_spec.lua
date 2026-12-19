-- Tests for lua/reviewer-nvim/ui/popup.lua
--
-- Widths are display columns (vim.fn.strdisplaywidth), so these run inside
-- Neovim like the rest of the suite.

describe("reviewer-nvim.ui.popup", function ()
  local popup

  before_each(function ()
    package.loaded["reviewer-nvim.ui.popup"] = nil
    popup = require("reviewer-nvim.ui.popup")
  end)

  -- -----------------------------------------------------------------------
  -- discussion_lines(discussion)
  -- -----------------------------------------------------------------------

  describe("discussion_lines()", function ()
    it("returns one 'author:' line followed by one '| body' line per comment", function ()
      local discussion = {
        comments = { { author = "alice", body = "LGTM" } },
      }
      local lines = popup.discussion_lines(discussion)
      assert.are.equal("alice:", lines[1])
      assert.are.equal("| LGTM", lines[2])
    end)

    it("handles a discussion with a single comment", function ()
      local discussion = {
        comments = { { author = "bob", body = "nit" } },
      }
      local lines = popup.discussion_lines(discussion)
      assert.are.equal(2, #lines)
    end)

    it("handles a discussion with multiple comments", function ()
      local discussion = {
        comments = {
          { author = "alice", body = "first"  },
          { author = "bob",   body = "second" },
          { author = "carol", body = "third"  },
        },
      }
      local lines = popup.discussion_lines(discussion)
      -- 2 separators (one between each pair of comments) + 6 content lines = 8
      assert.are.equal(8, #lines)
      assert.are.equal("alice:",   lines[1])
      assert.are.equal("| first",  lines[2])
      -- lines[3] is the separator
      assert.are.equal("bob:",     lines[4])
      assert.are.equal("| second", lines[5])
      -- lines[6] is the separator
      assert.are.equal("carol:",   lines[7])
      assert.are.equal("| third",  lines[8])
    end)

    it("returns an empty list when discussion.comments is empty", function ()
      local lines = popup.discussion_lines({ comments = {} })
      assert.are.equal(0, #lines)
    end)

    it("preserves the author and body text exactly", function ()
      local discussion = {
        comments = { { author = "x-user_42", body = "looks good 👍" } },
      }
      local lines = popup.discussion_lines(discussion)
      assert.are.equal("x-user_42:", lines[1])
      assert.are.equal("| looks good 👍", lines[2])
    end)

    -- multiline body edge-cases (bug fix: each line of the body should get
    -- its own '| ...' entry rather than being jammed into one string)

    it("splits a body containing a single newline into two '| ...' lines", function ()
      local discussion = {
        comments = { { author = "alice", body = "line one\nline two" } },
      }
      local lines = popup.discussion_lines(discussion)
      -- expect: "alice:", "| line one", "| line two"
      assert.are.equal(3, #lines)
      assert.are.equal("alice:",    lines[1])
      assert.are.equal("| line one", lines[2])
      assert.are.equal("| line two", lines[3])
    end)

    it("splits a body with multiple newlines into one '| ...' line per part", function ()
      local discussion = {
        comments = { { author = "bob", body = "a\nb\nc" } },
      }
      local lines = popup.discussion_lines(discussion)
      -- expect: "bob:", "| a", "| b", "| c"
      assert.are.equal(4, #lines)
      assert.are.equal("bob:", lines[1])
      assert.are.equal("| a",  lines[2])
      assert.are.equal("| b",  lines[3])
      assert.are.equal("| c",  lines[4])
    end)

    it("a trailing newline in the body produces an extra empty '| ' line", function ()
      local discussion = {
        comments = { { author = "carol", body = "hello\n" } },
      }
      local lines = popup.discussion_lines(discussion)
      -- body "hello\n" → parts: "hello", ""
      assert.are.equal(3, #lines)
      assert.are.equal("carol:",  lines[1])
      assert.are.equal("| hello", lines[2])
      assert.are.equal("| ",      lines[3])
    end)

    it("a body that is only a newline produces two empty '| ' lines", function ()
      local discussion = {
        comments = { { author = "dave", body = "\n" } },
      }
      local lines = popup.discussion_lines(discussion)
      -- body "\n" → parts: "", ""
      assert.are.equal(3, #lines)
      assert.are.equal("dave:", lines[1])
      assert.are.equal("| ",    lines[2])
      assert.are.equal("| ",    lines[3])
    end)

    it("correctly interleaves multiline and single-line comments", function ()
      local discussion = {
        comments = {
          { author = "alice", body = "first\nsecond" },
          { author = "bob",   body = "only"          },
        },
      }
      local lines = popup.discussion_lines(discussion)
      -- alice: | first | second  <sep>  bob: | only
      assert.are.equal(6, #lines)
      assert.are.equal("alice:",   lines[1])
      assert.are.equal("| first",  lines[2])
      assert.are.equal("| second", lines[3])
      -- lines[4] is the separator
      assert.are.equal("bob:",     lines[5])
      assert.are.equal("| only",   lines[6])
    end)
  end)

  -- -----------------------------------------------------------------------
  -- wrap_line(line, width)
  -- -----------------------------------------------------------------------

  describe("wrap_line()", function ()
    it("returns the original line unchanged when it is shorter than width", function ()
      local result = popup.wrap_line("hello", 10)
      assert.are.same({ "hello" }, result)
    end)

    it("returns the original line unchanged when it is exactly width characters", function ()
      local result = popup.wrap_line("hello", 5)
      assert.are.same({ "hello" }, result)
    end)

    it("splits a line longer than width into chunks of exactly width characters", function ()
      local result = popup.wrap_line("abcdefgh", 4)
      assert.are.equal("abcd", result[1])
      assert.are.equal("efgh", result[2])
    end)

    it("the last chunk may be shorter than width", function ()
      local result = popup.wrap_line("abcde", 4)
      assert.are.equal("abcd", result[1])
      assert.are.equal("e",    result[2])
    end)

    it("handles a line that is exactly 2x width (produces two equal chunks)", function ()
      local result = popup.wrap_line("abcdef", 3)
      assert.are.equal(2,     #result)
      assert.are.equal("abc", result[1])
      assert.are.equal("def", result[2])
    end)

    it("handles width = 1 (every character becomes its own line)", function ()
      local result = popup.wrap_line("abc", 1)
      assert.are.same({ "a", "b", "c" }, result)
    end)

    it("handles an empty string input (returns a list with one empty string)", function ()
      local result = popup.wrap_line("", 10)
      assert.are.same({ "" }, result)
    end)

    it("never splits a multi-byte character", function ()
      local result = popup.wrap_line("ééééééééé", 5)
      assert.same({ "ééééé", "éééé" }, result)
      for _, l in ipairs(result) do assert.is_not_nil(vim.str_utfindex(l)) end
    end)

    it("measures in display columns: wide characters count double", function ()
      -- each CJK character is 2 columns wide
      assert.same({ "日本", "語で" }, popup.wrap_line("日本語で", 4))
    end)

    it("breaks at spaces instead of mid-word", function ()
      assert.same({ "looks good", "to me" }, popup.wrap_line("looks good to me", 10))
    end)

    it("keeps emoji and accents intact when wrapping a sentence", function ()
      local result = popup.wrap_line("Looks good 👍 naïve café résumé", 12)
      assert.same({ "Looks good", "👍 naïve", "café résumé" }, result)
    end)
  end)

  -- -----------------------------------------------------------------------
  -- compute_size(raw_lines, popup_cfg)
  -- -----------------------------------------------------------------------

  describe("compute_size()", function ()
    local function cfg(overrides)
      return vim.tbl_extend("force", {
        max_width  = 80,
        max_height = 20,
        wrap       = true,
      }, overrides or {})
    end

    -- width --

    it("natural_width is the length of the longest raw line", function ()
      local _, width, _ = popup.compute_size({ "hi", "hello" }, cfg())
      assert.are.equal(5, width)
    end)

    it("caps width at popup_cfg.max_width when the longest line exceeds it", function ()
      local long = string.rep("x", 100)
      local _, width, _ = popup.compute_size({ long }, cfg({ max_width = 40 }))
      assert.are.equal(40, width)
    end)

    it("uses the exact line length when it is less than max_width", function ()
      local _, width, _ = popup.compute_size({ "short" }, cfg({ max_width = 80 }))
      assert.are.equal(5, width)
    end)

    -- height --

    it("height equals the number of display lines when fewer than max_height", function ()
      local lines = { "a", "b", "c" }
      local _, _, height = popup.compute_size(lines, cfg({ wrap = false }))
      assert.are.equal(3, height)
    end)

    it("caps height at popup_cfg.max_height when there are more display lines", function ()
      local lines = {}
      for i = 1, 30 do lines[i] = "line " .. i end
      local _, _, height = popup.compute_size(lines, cfg({ max_height = 10, wrap = false }))
      assert.are.equal(10, height)
    end)

    -- wrapping --

    it("wraps long lines when popup_cfg.wrap is true", function ()
      -- one 20-char line with max_width=10 should produce 2 display lines
      local display, _, _ = popup.compute_size(
        { string.rep("a", 20) },
        cfg({ max_width = 10, wrap = true })
      )
      assert.are.equal(2, #display)
    end)

    it("does not wrap lines when popup_cfg.wrap is false", function ()
      local long = string.rep("a", 20)
      local display, _, _ = popup.compute_size({ long }, cfg({ max_width = 10, wrap = false }))
      assert.are.equal(1, #display)
      assert.are.equal(long, display[1])
    end)

    it("wrapped lines are each at most width characters long", function ()
      local display, width, _ = popup.compute_size(
        { string.rep("z", 25) },
        cfg({ max_width = 10, wrap = true })
      )
      for _, l in ipairs(display) do
        assert.truthy(vim.fn.strdisplaywidth(l) <= width)
      end
    end)

    it("the total number of display lines increases after wrapping long lines", function ()
      local raw = { string.rep("x", 30) }
      local no_wrap, _, _ = popup.compute_size(raw, cfg({ max_width = 10, wrap = false }))
      local wrapped, _, _ = popup.compute_size(raw, cfg({ max_width = 10, wrap = true  }))
      assert.truthy(#wrapped > #no_wrap)
    end)

    -- edge cases --

    it("handles an empty raw_lines list", function ()
      local display, width, height = popup.compute_size({}, cfg())
      assert.are.same({}, display)
      assert.are.equal(1,  width)   -- natural_w starts at 1
      assert.are.equal(0,  height)
    end)

    it("handles a single short line with wrap=true (no splitting occurs)", function ()
      local display, width, height = popup.compute_size({ "hi" }, cfg({ max_width = 80, wrap = true }))
      assert.are.same({ "hi" }, display)
      assert.are.equal(2, width)
      assert.are.equal(1, height)
    end)

    it("respects both max_width and max_height simultaneously", function ()
      -- 5 lines of 20 chars each; max_width=10 wraps each into 2, giving 10
      -- display lines; max_height=6 should cap the height at 6
      local raw = {}
      for i = 1, 5 do raw[i] = string.rep("y", 20) end
      local display, width, height = popup.compute_size(
        raw,
        cfg({ max_width = 10, max_height = 6, wrap = true })
      )
      assert.are.equal(10, width)
      assert.are.equal(6,  height)
      assert.are.equal(10, #display)  -- display_lines is NOT capped, only height is
    end)
  end)
end)
