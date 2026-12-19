#!/bin/sh
# Builds the native library and installs it as lua/libreviewer_native.so,
# where Neovim's require() looks for it. Plugin managers run this after
# install/update (see the README); you can also run it by hand from anywhere.
set -eu
cd "$(dirname "$0")"

if ! command -v cargo >/dev/null 2>&1; then
  echo "reviewer-nvim: cargo not found. Install Rust (https://rustup.rs), then run build.sh again." >&2
  exit 1
fi

case "$(uname -s)" in
  Darwin) lib=target/release/libreviewer_native.dylib ;;
  Linux | *BSD) lib=target/release/libreviewer_native.so ;;
  *)
    echo "reviewer-nvim: $(uname -s) is not supported yet (Linux and macOS only)." >&2
    exit 1
    ;;
esac

echo "reviewer-nvim: building the native library (cargo build --release)..."
cargo build --release

# Neovim looks for "lua/<name>.so" on every Unix, including macOS (.dylib).
# Copy rather than symlink so `cargo clean` doesn't break the plugin.
rm -f lua/libreviewer_native.so
cp "$lib" lua/libreviewer_native.so
echo "reviewer-nvim: installed lua/libreviewer_native.so"
