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
Everything is available as `:Review <subcommand>` (tab-completes) or as a
standalone command. See [user_commands.lua](./lua/reviewer-nvim/user_commands.lua).

| `:Review ...` | Command | What it does |
| --- | --- | --- |
| `select` | `:ReviewSelect` | pick an open review for the current repo and check out its branch with `gh pr checkout` / `glab mr checkout` (`checkout_on_load = false` to skip) |
| `description` | `:ReviewDescription` | show the review overview buffer |
| `next` / `prev` | `:ReviewChangeNext` / `:ReviewChangePrev` | jump to the next/previous change in the current file, with a message at the first/last one (`cross_file_navigation = true` continues into the next/previous file instead) |
| `files` | `:ReviewFileSelect` | pick a changed file (✓ = viewed) |
| `changes` | `:ReviewChangeSelect` | pick an individual hunk across all files |
| `discussions` | `:ReviewDiscussionSelect` | pick a discussion |
| `viewed` | `:ReviewFileViewed` | toggle the current file as viewed (shown as ✓/○ in the window's winbar, so it is always visible; `viewed_indicator = "eol"` puts it on line 1 instead, `false` hides it; `mark_viewed_on_open = true` auto-marks) |
| `unviewed` | `:ReviewFileNextUnviewed` | jump to the next file not yet viewed |
| `comment` | `:ReviewComment` | open the discussion on this line (or start one) and start typing; `<Esc>` / `q` if you only wanted to read it |
| `base` | `:ReviewFileTarget` | show this file as it was before the review |
| `submit` | `:ReviewSubmit` | send lines starting with `> ` |
| `approve` | `:ReviewApprove` | approve the review (asks first; `confirm_approve = false` to skip) |

Also: `:ReviewFileNext/Prev`, `:ReviewDiscussionNext/Prev`.

To open in a split or tab instead, prefix with a standard command modifier:
`:vertical ReviewFileTarget`, `:horizontal ReviewFileTarget`, `:tab ReviewFileTarget`,
`:vertical ReviewComment`, `:horizontal ReviewComment`
(also works through the dispatcher: `:vertical Review base`).

Writing comments: in a discussion popup (or the overview buffer) press `<CR>` to
add a `> ` line and start typing, `<C-s>` to submit. `:ReviewComment` does the
open + start-typing in one step.

`require("reviewer-nvim").statusline()` returns e.g. `#42 3/10 viewed 💬 4` for
use in a statusline.

Optional keymaps (nothing is mapped by default):
```lua
require("reviewer-nvim").setup({
  keymaps = { next = "]r", prev = "[r", toggle_viewed = "<leader>rv", comment = "<leader>rc" },
})
```
Available actions are listed in [keymaps.lua](./lua/reviewer-nvim/keymaps.lua).
See also [recommended-keybinds.md](./recommended-keybinds.md).

Deleted files open their base-branch contents (all lines marked deleted) with a
`✗ DELETED` banner above line 1 instead of a blank buffer; the file picker
labels them `[deleted]`.

## What is diffed
Diffs are computed against the **merge base** of the review's target branch
(preferring the remote-tracking `origin/<target>`) and your checkout, which is
what GitHub/GitLab show. Commits that landed on the target after the branch
was created are not shown as part of the review. The target branch is fetched
(best effort) when a review is loaded. Any file in the review gets diff
highlights/indicators whenever you enter it, however you got there (LSP jump,
`:edit`, quickfix...). The remote defaults to `origin`; set `remote = "..."` in
setup or `$GIT_REMOTE` to override.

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
- [x] author name in review title picker
- [ ] CI to build rust code and lua to auto-download it for each platform
- [x] get rid of need to set GIT_REMOTE 
- [x] marking files as viewed or not and allowing picking/iterating through not 
   viewed files OR all changed files
- [ ] CI status indicator
- [ ] multi-line comment support

bugs:
- [x] adding new comment on a line currently makes a top-level comment instead
   of a discussion on the line(gitlab)
- [x] other code nav tools should still show diff highlights, e.g. so LSP jump-to-def
   will show highlighted changes there. right now it only shows it if the user
   navigates via the Review* commands. they only seem to work if i have already 
   navigated to that item via a Review Command already
- [x] selecting a new review after picking one just brings you back to the current
   review description instead of starting the new review
- [ ] top-level comments can only be on one line
- [x] newly created discussions don't appear in the interface immediately
