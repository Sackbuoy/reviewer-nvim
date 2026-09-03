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
