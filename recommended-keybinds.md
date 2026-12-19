# Recommended keybinds

The plugin maps nothing by default. Two options: let the plugin do it via
`setup({ keymaps = ... })`, or map the commands yourself.
WORDS

## DesignCHANGE

* **Bracket keys move you around.** `]r` / `[r` step through the changes in the
  current file. At the last or first change they stop and tell you so. From there,
  `]u` jumps to the next file you haven't viewed yet, and `]R` / `[R` go to the
  next/previous file in order. (Set `cross_file_navigation = true` if you'd
  rather have `]r` / `[r` continue into the next file.)
* **One prefix, `<leader>r`, one letter per action.** No multi-letter chords for
  things you press constantly. Shift picks a variant (`<leader>rb` / `<leader>rB`).
* **Default Neovim keys are left alone.** `]d` / `[d` are Neovim's diagnostic jumps,
  so discussions use `]n` / `[n` (think "note").
* Pickers use mnemonic letters: **s**elect, **f**iles, **h**unks, **d**iscussions.

## Setup-based (copy/paste):

fuckfuck
fuck

```lua
require("reviewer-nvim").setup({
  keymaps = {
    -- moving around
    next            = "]r",          -- next change in this filessss
    prev            = "[r",          -- previous change in this file
    next_file       = "]R",          -- next file in the review
    prev_file       = "[R",
    next_unviewed   = "]u",          
    next_discussion = "]n",
    prev_discussion = "[n",

    -- the review loop
    comment         = "<leader>rc",  -- open thread at cursor (or start one), start typing (<C-s> to send)
    toggle_viewed   = "<leader>rv",  -- mark file viewed/unviewed

    -- pickers
    select          = "<leader>rs",  -- select review
    files           = "<leader>rf",
    changes         = "<leader>rh",  -- hunks
    discussions     = "<leader>rd",

    -- context
    description     = "<leader>ro",  -- overview
    base_file       = "<leader>rb",  -- file as it was before the review
    base_file_vsplit = "<leader>rB", -- same, in a vertical split

    -- finishing
    submit          = "<leader>rx",  -- send "> " lines (also <C-s> inside reply buffers)
    approve         = "<leader>ra",
    close           = "<leader>rq",  -- end the review, back to your branch
  },
})
```

## Manual equivalents

The same set with `vim.keymap.set`. Use `<cmd>...<cr>` rather than `:...<CR>`:
it runs the command without touching the command line (no flicker, no history
entry) and works from any mode. Mappings are non-recursive by default, so
`noremap = true` is not needed.

```lua
local function map(lhs, cmd, desc)
  vim.keymap.set("n", lhs, "<cmd>" .. cmd .. "<cr>", { silent = true, desc = "Review: " .. desc })
end

-- moving around
map("]r", "ReviewChangeNext",       "next change in file")
map("[r", "ReviewChangePrev",       "prev change in file")
map("]R", "ReviewFileNext",         "next file")
map("[R", "ReviewFilePrev",         "prev file")
map("]u", "ReviewFileNextUnviewed", "next unviewed file")
map("]n", "ReviewDiscussionNext",   "next discussion")
map("[n", "ReviewDiscussionPrev",   "prev discussion")

-- the review loop
map("<leader>rc", "ReviewComment",    "open thread / comment at cursor")
map("<leader>rv", "ReviewFileViewed", "toggle file viewed")

-- pickers
map("<leader>rs", "ReviewSelect",           "select review")
map("<leader>rf", "ReviewFileSelect",       "select file")
map("<leader>rh", "ReviewChangeSelect",     "select change (hunk)")
map("<leader>rd", "ReviewDiscussionSelect", "select discussion")

-- context
map("<leader>ro", "ReviewDescription",          "go to description/overview")
map("<leader>rb", "ReviewFileTarget",           "file before the review")
map("<leader>rB", "vertical ReviewFileTarget",  "file before the review (vsplit)")

-- finishing
map("<leader>rx", "ReviewSubmit",  "submit reply/comment")
map("<leader>ra", "ReviewApprove", "approve")
map("<leader>rq", "ReviewClose",   "close review")
```

Split and tab variants use standard command modifiers: `:vertical`, `:horizontal`
and `:tab` in front of `ReviewFileTarget`, and `:vertical` / `:horizontal` in front
of `ReviewComment`.

`<leader>rc` is also how you *read* a thread: it opens with a `> ` line ready for
a reply. Press `<Esc>` then `q` if you only wanted to look; an empty `> ` line is
never submitted.

If you want only a single mapping: `:Review <Tab>` completes every subcommand.

## Statusline

```lua
-- lualine
sections = { lualine_x = { function() return require("reviewer-nvim").statusline() end } }
```

## Inside reply buffers (automatic)

| Key | Where | Action |
| --- | --- | --- |
| `<CR>` | normal mode in a discussion popup / overview | add a `> ` line and start typing |
| `<C-s>` | normal or insert mode | submit all `> ` lines |
| `q` | discussion popup | close |
