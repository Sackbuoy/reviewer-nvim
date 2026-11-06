# Recommended keybinds

The plugin maps nothing by default. Two options: let the plugin do it via
`setup({ keymaps = ... })`, or map the commands yourself.

## Design

* One prefix, **`<leader>r`**, one letter per action. No multi-letter chords
  (`<leader>rft`-style) for the things you press constantly.
* The hot loop is on bracket keys, matching vim's `]c`/`[c` convention:
  `]r` / `[r` walk through *every change in the review*, crossing file
  boundaries. Most of a review is just these two keys.
* Pickers share a letter family; mnemonic first letters.

## Setup-based (copy/paste)

```lua
require("reviewer-nvim").setup({
  picker = "telescope",
  keymaps = {
    -- the hot loop
    next           = "]r",          -- next change (crosses files)
    prev           = "[r",
    comment        = "<leader>rc",  -- open thread at cursor, start typing (<C-s> to send)
    toggle_viewed  = "<leader>rv",  -- mark file viewed/unviewed
    next_unviewed  = "<leader>rn",  -- jump to next file not viewed yet

    -- pickers
    select         = "<leader>rs",  -- select review
    files          = "<leader>rf",
    changes        = "<leader>rh",  -- hunks
    discussions    = "<leader>rd",

    -- context
    description    = "<leader>ro",  -- overview
    discussion     = "<leader>rt",  -- view thread at cursor
    base_file      = "<leader>rb",  -- file before the review
    base_file_vsplit = "<leader>rB",
    next_discussion = "]d",
    prev_discussion = "[d",

    -- finishing
    approve        = "<leader>ra",
  },
})
```

`submit` is bound inside reply buffers (`<C-s>`) so it does not need a global key,
but `submit = "<leader>rS"` is available if you want one.

## Manual equivalents

```lua
local map = vim.keymap.set
map("n", "]r", "<cmd>Review next<cr>",  { desc = "Review: next change" })
map("n", "[r", "<cmd>Review prev<cr>",  { desc = "Review: prev change" })
map("n", "<leader>rc", "<cmd>Review comment<cr>", { desc = "Review: comment" })
map("n", "<leader>rv", "<cmd>Review viewed<cr>",  { desc = "Review: toggle viewed" })
map("n", "<leader>rs", "<cmd>Review select<cr>",  { desc = "Review: select" })
```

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
