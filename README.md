# reviewer-nvim

Review GitHub pull requests and GitLab merge requests without leaving Neovim.

Instead of a side-by-side diff with panes for files and comments, reviewer-nvim
leans into a vim workflow: picking a review checks out its branch, and you read
the real files in normal buffers, with the review's changes highlighted, 💬 on
lines with discussions and the base version of any file one command away. Your
LSP, search and jump-to-definition all keep working, and every file you visit,
however you got there, is decorated.

## Features

- Pick an open PR/MR (telescope, fzf-lua or `vim.ui.select`). Its branch is
  checked out and an overview buffer shows the description, approval status
  and top-level comments.
- Added and changed lines are highlighted in place; deleted lines are marked in
  the sign column. `:ReviewFileTarget` opens the file as it was before the review.
- Step through changes (`:ReviewChangeNext`), files, or files you haven't
  viewed yet. Mark files viewed; the current file's state is always shown in
  the winbar.
- Read discussions in a popup, reply, or start a new discussion on any line.
  Comment on the review as a whole from the overview buffer.
- Approve the review.
- Deleted files open their base-branch contents flagged `✗ DELETED`; added files
  have no base version and say so.

## Requirements

- Neovim 0.10 or newer (developed and tested on 0.12)
- Linux or macOS
- `curl` or `wget`, to download the prebuilt native library on Linux x86_64
  and macOS arm64. Anywhere else, [Rust](https://rustup.rs) (`cargo`) to build it
- `git`
- For GitHub: [gh](https://cli.github.com/) 2.0 or newer, logged in (`gh auth login`)
- For GitLab: [glab](https://gitlab.com/gitlab-org/cli) 1.25 or newer, logged in (`glab auth login`)

The forge is detected from your git remote's URL (`github` or `gitlab` in it).
All API calls go through `gh` / `glab`, so they use the accounts and hosts
you've already set up there. Self-hosted GitLab works as long as `gitlab`
appears in the remote URL.

## Installation

The plugin includes a small native library (written in Rust). `build.sh`
installs it, and plugin managers run it after install and update: on Linux
x86_64 and macOS arm64 it downloads the library CI built from the exact
version you installed (checksum-verified); anywhere else, or for versions too
old to still have a prebuilt library, it builds it with `cargo`.

[lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "Sackbuoy/reviewer-nvim",
  main = "reviewer-nvim",
  build = "./build.sh",
  opts = {}, -- see Configuration
}
```

[vim-plug](https://github.com/junegunn/vim-plug):

```vim
Plug 'Sackbuoy/reviewer-nvim', { 'do': './build.sh' }
```

[packer.nvim](https://github.com/wbthomason/packer.nvim):

```lua
use { "Sackbuoy/reviewer-nvim", run = "./build.sh" }
```

With vim-plug or packer, call setup yourself:

```lua
require("reviewer-nvim").setup({})
```

`setup()` registers the commands, so call it even with no options.

## Quick start

1. Open Neovim inside the repository and run `:ReviewSelect`. Pick a review:
   its branch is checked out (`gh pr checkout` / `glab mr checkout`) and the
   overview opens.
2. `:ReviewFileSelect` to pick a changed file (`✓` = viewed), or
   `:ReviewFileNextUnviewed` to go through them in order.
3. `:ReviewChangeNext` / `:ReviewChangePrev` move between the changes in the file.
4. On any line, `:ReviewComment` opens the discussion there (or starts one)
   ready to type. Write on the `> ` line and press `<C-s>` to send.
5. `:ReviewFileViewed` marks the file done. When you're finished, `:ReviewApprove`,
   then `:ReviewClose` to clean up and go back to the branch you were on.

Map the commands you use; see [Keymaps](#keymaps).

## Commands

Everything is available as `:Review <subcommand>` (tab-completes) or as a
standalone command.

| `:Review ...` | Command | What it does |
| --- | --- | --- |
| `select` | `:ReviewSelect` | pick an open review for the current repo and check out its branch (`checkout_on_load = false` to skip) |
| `description` | `:ReviewDescription` | go to the overview buffer |
| `files` | `:ReviewFileSelect` | pick a changed file (`✓` = viewed) |
| `changes` | `:ReviewChangeSelect` | pick an individual change (hunk) across all files |
| `discussions` | `:ReviewDiscussionSelect` | pick a discussion |
| `next` / `prev` | `:ReviewChangeNext` / `:ReviewChangePrev` | next/previous change in the current file; at the last/first one it says so (`cross_file_navigation = true` continues into the next/previous file) |
| `viewed` | `:ReviewFileViewed` | toggle the current file as viewed; remembered across restarts, and reset if the file changes afterwards |
| `unviewed` | `:ReviewFileNextUnviewed` | jump to the next file not viewed yet |
| `comment` | `:ReviewComment` | open the discussion on this line (or start one), ready to type; `<Esc>` then `q` if you only wanted to read it |
| `base` | `:ReviewFileTarget` | open this file as it was before the review |
| `submit` | `:ReviewSubmit` | send the lines starting with `> ` (same as `<C-s>`) |
| `approve` | `:ReviewApprove` | approve the review (asks first; `confirm_approve = false` to skip) |
| `close` | `:ReviewClose` | end the review: remove all highlights and the plugin's buffers, and check out the branch you were on before (`return_to_branch = false` to stay) |

Also: `:ReviewFileNext` / `:ReviewFilePrev` and `:ReviewDiscussionNext` /
`:ReviewDiscussionPrev`.

To open in a split or tab, put a command modifier in front:
`:vertical ReviewFileTarget`, `:horizontal ReviewFileTarget`, `:tab ReviewFileTarget`,
`:vertical ReviewComment`, `:horizontal ReviewComment` (also through the
dispatcher: `:vertical Review base`).

### Writing comments

Discussion popups and the overview buffer are normal buffers. Press `<CR>` to
add a `> ` line and start typing, then `<C-s>` in normal or insert mode to
send. Only lines starting with `> ` are sent, so start each line of a longer
comment with `> `. `q` closes a popup.
In the overview, a `> ` line under a comment replies to it (GitLab threads),
and one at the bottom adds a new top-level comment.

## Keymaps

Nothing is mapped by default. Let the plugin map what you want:

```lua
require("reviewer-nvim").setup({
  keymaps = {
    next = "]r", prev = "[r",              -- changes in this file
    next_file = "]R", prev_file = "[R",
    next_unviewed = "]u",
    comment = "<leader>rc",
    toggle_viewed = "<leader>rv",
  },
})
```

[recommended-keybinds.md](./recommended-keybinds.md) has a complete set with
the reasoning behind it, and the same set as plain `vim.keymap.set` calls. All
actions are listed in [keymaps.lua](./lua/reviewer-nvim/keymaps.lua).

## Configuration

Defaults:

```lua
require("reviewer-nvim").setup({
  picker = "native",         -- "telescope" | "fzf-lua" | "native" (vim.ui.select)
  remote = "origin",         -- git remote that points at the forge; $GIT_REMOTE overrides

  checkout_on_load = true,   -- check out the review's branch when you pick it
  confirm_approve = true,    -- ask before :ReviewApprove
  return_to_branch = true,   -- :ReviewClose checks out the branch you were on before
  auto_show_discussion = false, -- open the popup when jumping to a discussion
  cross_file_navigation = false, -- :ReviewChangeNext/Prev continue into the next/previous file
  mark_viewed_on_open = false,   -- opening a file through the plugin marks it viewed
  persist_viewed = true,         -- remember viewed files across restarts (reset when a file changes)
  viewed_indicator = "winbar",   -- "winbar" | "eol" (end of line 1) | false

  keymaps = nil,             -- see Keymaps

  popup = {
    max_width = 80,
    max_height = 20,
    wrap = true,
    border = "rounded",      -- any nvim_open_win border
  },

  -- Passed to nvim_set_hl: { link = "Group" } or { fg = "#rrggbb", bg = ... }.
  -- A bare string is shorthand for { link = string }.
  highlights = {
    addition = { link = "DiffAdd" },      -- added lines
    deletion = { link = "DiffDelete" },   -- deleted lines (base-version view)
    changed = { link = "DiffText" },      -- changed characters within a line
    viewed = { link = "DiagnosticOk" },   -- "✓ viewed" in the winbar
    not_viewed = { link = "DiagnosticWarn" },
  },

  indicators = {
    show = true,
    discussion_sign = "💬",
    discussion_hl = { link = "DiagnosticInfo" },
    deletion_sign = "▾",                  -- where lines were deleted
    deletion_sign_hl = { link = "DiffDelete" },
  },
})
```

### Statusline

`require("reviewer-nvim").statusline()` returns a short summary such as
`#42 3/10 viewed ✓ 💬 4` (empty when no review is loaded):

```lua
-- lualine
sections = { lualine_x = { function() return require("reviewer-nvim").statusline() end } }
```

## How diffs are computed

Changes are shown relative to the merge base of the review's target branch
(preferring the remote-tracking `origin/<target>`) and the checked-out branch,
which matches what GitHub and GitLab show: commits that landed on the target
after the branch was created are not part of the review. The target branch is
fetched (best effort) when a review is loaded.

## Troubleshooting

Start with `:checkhealth reviewer-nvim`: it checks the native library, your
picker, the repository's remote and whether `gh` / `glab` is logged in.

- **"the native library isn't built"**: run `./build.sh` in the plugin's
  directory and look at its output, then restart Neovim. If the download keeps
  failing, `REVIEWER_NVIM_BUILD_FROM_SOURCE=1 ./build.sh` builds it with cargo.
- **`no git remote 'origin' here`**: start Neovim inside the repository, or set
  `remote = "upstream"` (or whatever your forge remote is called).
- **`` `gh pr list` failed: ... ``**: the message after "failed:" comes from
  `gh` / `glab`. Usually you need to log in (`gh auth status`, `glab auth status`).
- **"could not check out ..."**: usually uncommitted changes that the review's
  branch would overwrite. Commit or stash them and pick the review again, or set
  `checkout_on_load = false`.

## Development

Build the native library and link it into `lua/` so edits to the Rust code
are picked up:

```bash
cargo build && ln -sf ../target/debug/libreviewer_native.so lua/libreviewer_native.so
# or with Nix
nix build && ln -sf ../result/lib/libreviewer_native.so lua/libreviewer_native.so
```

Point Neovim at your checkout:

```lua
vim.opt.runtimepath:prepend("/path/to/reviewer-nvim")
require("reviewer-nvim").setup({})
```

Tests (`nix develop` provides everything):

```bash
busted        # Lua tests, run inside Neovim via nlua
cargo test    # Rust tests
```

The Rust code (`src/`) wraps `gh`, `glab` and `git` and exposes reviews,
files, diffs and discussions to Lua through [mlua](https://github.com/mlua-rs/mlua).
The Lua code (`lua/reviewer-nvim/`) owns all the UI.

### Prebuilt libraries

[`.github/workflows/native.yml`](./.github/workflows/native.yml) builds the
library for Linux x86_64 (against glibc 2.17, so it loads on old distros) and
macOS arm64 whenever the Rust sources change on `main`, and uploads it to the
rolling [`native`](../../releases/tag/native) release. Each binary is named by
a hash of the Rust sources ([`scripts/native-key.sh`](./scripts/native-key.sh)),
so commits that only touch Lua or docs reuse the previous binary, and
`build.sh` can work out which file matches a checkout without any network
lookups. Binaries for the newest 40 versions are kept. Pushing a `v*` tag also
attaches that version's binaries to the tag's release.

## Roadmap

- [ ] edit/delete comments
- [ ] indicate status of review somewhere
- [ ] file/discussion/change preview in pickers
- [ ] CI status indicator
- [ ] multi-line comment support

## License

MIT, see [LICENSE](./LICENSE).
