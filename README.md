# reviewer-nvim
a highly configurable neovim plugin for a unified code review experience entirely
within neovim

# Prerequisites:
- nvim 0.10+
- [gh](https://cli.github.com/) >= 2.0.0 (if using GitHub)
- [glab](https://gitlab.com/gitlab-org/cli) >= 1.25.0 (if using GitLab)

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
read [user_commands.lua](./lua/reviewer-nvim/user_commands.lua)

## Desired Workflow
User selects MR using desired picker(telescope, fzf-lua, native)
on select, the Review object gets populated with changed files, discussions(comments
on a particular line), comments(comments on the review as a whole) and the user
is presented with a buffer containing the description/overview, and comments.
command to view next file in review.
use presented with diff.
Lines with discussions should contain an indicator, command to show discussions
on current line in a popup window

Instead of a side-by-side diff with panes for comments/changed files, i leaned into
a more vim-focused workflow:
Starting a review checks out the target branch and presents a description/overview,
diffs shown with appropriate highlighting for additions, with a command to show
the contents of the current file on the _target_ branch
Commands for the following:
- select review for current repo
- selecting Discussion(file/line) 
- selecting changed file in review

## Testing/Dev
First run `cargo build` or `nix build` to generate the .so file and symlink it into the `lua/`
directory
```bash
# if built with nix
cd lua && ln -sf ../result/lib/libreviewer_native.so libreviewer_native.so
```

```bash
# if built with cargo
cd lua && ln -sf ../target/debug/libreviewer_native.so libreviewer_native.so
```


To test it as a plugin, make sure to have run the build and placed the symlink
appropriately, then add this to your Neovim Config:
```lua
vim.opt.runtimepath:prepend("/path/to/reviewer-nvim")
require('reviewer-nvim').setup({
    enabled = true,
    picker = "telescope", -- or "fzf-lua" or "native"
})

```
then in your repo with the review, set the GIT_REMOTE env var(`export GIT_REMOTE=origin`)
this is just useful for testing github/gitlab right now, will fix later

then start neovim and you will be able to run the plugin functions e.g.
Select review:
```
:ReviewSelect
```
This will populate the Description and top-level comments and present them in a
scratch buffer

Select Discussion
```
:ReviewDiscussionSelect
```
this will populate the discussions(comments on specific lines) and present them
to you in the picker, selecting will jump to that line/file on the source branch

Select Review File
```
:ReviewFileSelect
```
this will populate the changed files and present them
to you in the picker, selecting will jump to that file on the source branch

## Upcoming work:
features/improvements:
- [x] autofocus change in a file, or maybe just jump to changes in files instead of files?
- [ ] edit/delete comments
- [ ] indicate status of review somewhere
- [ ] file/discussion/change preview in telescope window(idk if other pickers support this)
- [ ] author name in review title picker
- [ ] CI to build rust code and lua to auto-download it for each platform
- [ ] get rid of need to set GIT_REMOTE 
- [ ] marking files as viewed or not and allowing picking/iterating through not 
   viewed files OR all changed files
- [ ] CI status indicator
- [ ] multi-line comment support

bugs:
- [x] adding new comment on a line currently makes a top-level comment instead
   of a discussion on the line(gitlab)
- [ ] other code nav tools should still show diff highlights, e.g. so LSP jump-to-def
   will show highlighted changes there. right now it only shows it if the user
   navigates via the Review* commands. they only seem to work if i have already 
   navigated to that item via a Review Command already
- [ ] selecting a new review after picking one just brings you back to the current
   review description instead of starting the new review
- [ ] top-level comments can only be on one line
- [ ] newly created discussions don't appear in the interface immediately
