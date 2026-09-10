# reviewer-nvim
a highly configurable neovim plugin for a unified code review experience entirely
within neovim

# Prerequisites:
- nvim 0.10+
- gh CLI (if using GitLab)
- glab CLI (if using GitHub)

## Design
The backend logic is all in Rust, being called directly from lua bindings using
[Mlua](https://github.com/mlua-rs/mlua). The Rust code is compiled into a `.so`
object that can be imported into the lua code
The Rust code is responsible for fetching and storing review content and exposing
various getters via the lua FFI
The Lua handles and stores the state of the review - displaying content to user

## Views
- Review Description:
  - Starting point - normal(ish) buffer containing review description, status and 
    top-level comments
- Diff
  - Shows one changed file, using configured diffview(see diffviews)
- Discussion
  - Popup window with discussion thread
  - Input box for replies

## User commands
- `:SelectReview`
  - Use configured picker to select review
  - Upon selection, initialize/populate review object
  - Once initialized, present user with review description and top-level comments(probably in scratch buffer)
- `:SelectReviewDiscussion`
  - Use configured picker to select discussion
  - Upon selection, jump to file diff on relevant line
- `:SelectReviewComment`
  - Use configured picker to select comment
  - Upon selection, jump to review description with comment in popup window
- `:SelectReviewFile`
  - Use configured picker to select review file
  - Upon selection, jump to file diff
- `:ShowReviewDescription`
  - Jump to buffer with review description
- `:ShowCurrentLineDiscussion`
  - Show discussion on current line in pop-up window
- `:NextReviewFile`
  - Jump to next changed file in review
- `:NextReviewDiscussion`
  - Jump to next changed file in review
- `:ReviewCommentReply` (only works in comment popup)
  - Reply to comment in the current comment popup window
- `:ReviewDiscussionReply`
  - Reply to discussion in the current comment popup window

## Desired Workflow
User selects MR using desired picker(telescope, fzf-lua, native)
on select, the Review object gets populated with changed files, discussions(comments
on a particular line), comments(comments on the review as a whole) and the user
is presented with a buffer containing the description/overview, and comments.
command to view next file in review.
use presented with diff(see diffviews).
Lines with discussions should contain an indicator, command to show discussions
on current line in a popup window

## Diffviews
### Side-by-side
- display old file content on left, new content on right(e.g. diffview)
### mutually exclusive focus of old state/new state
- display new file content, command to switch to old content
### floating window
- display new file content, command to show old content in floating window

## Testing/Dev
First run `cargo build` to generate the .so file and symlink it into the `lua/`
directory
```bash
cd lua && ln -sf ../target/debug/libreviewer_native.so libreviewer_native.so
```

then you can use `test.sh` to run some custom lua that calls the plugin functions

Alternatively, to run the code from the CLI, use `nix run` and it will recompile
the rust code and execute the plugin exactly as-is(meaning it will have no output since since your running it from the
CLI, not within neovim)

To test it as a plugin, make sure to have run `cargo build` and placed the symlink
appropriately, then add this line to your Neovim Config:
```lua
vim.opt.runtimepath:prepend("/path/to/reviewer-nvim")
```

then start neovim and you will be able to run the plugin functions e.g.
```
:lua require('reviewer-nvim').select_review()
```
this will pull up the configured picker

## Next up
### Phase I: Read-only
End State of this phase: user should be able to select a review with configured picker,
which then presents the review description and comments(probably in a scratch buffer),
then select a review file, which jumps to that file in the review, then select a discussion,
which jumps to the line in the file that the discussion pertains to

