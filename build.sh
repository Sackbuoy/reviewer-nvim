#!/bin/sh
# Installs the native library as lua/libreviewer_native.so, where Neovim's
# require() looks for it. Plugin managers run this after install/update (see
# the README); you can also run it by hand from anywhere.
#
# 1. Download the prebuilt library that CI built from exactly this checkout's
#    Rust sources (Linux x86_64, macOS arm64), and verify its checksum.
# 2. Otherwise build it with cargo.
#
# Environment:
#   REVIEWER_NVIM_BUILD_FROM_SOURCE=1  skip the download, always use cargo
#   REVIEWER_NVIM_REPO=owner/repo      where to download from (forks)
#   REVIEWER_NVIM_DOWNLOAD_URL=...      base URL of the binaries (mirrors)
set -eu
cd "$(dirname "$0")"

REPO="${REVIEWER_NVIM_REPO:-Sackbuoy/reviewer-nvim}"
DEST=lua/libreviewer_native.so

say() { echo "reviewer-nvim: $*"; }

install_lib() {
  # Replace atomically-ish, and drop any dev symlink first.
  rm -f "$DEST"
  cp "$1" "$DEST"
  say "installed $DEST"
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -d' ' -f1
  else
    shasum -a 256 "$1" | cut -d' ' -f1
  fi
}

fetch() { # url dest
  if command -v curl >/dev/null 2>&1; then
    curl -fsSL --retry 2 -o "$2" "$1"
  elif command -v wget >/dev/null 2>&1; then
    wget -q -O "$2" "$1"
  else
    return 1
  fi
}

target() {
  case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) echo x86_64-unknown-linux-gnu ;;
    Darwin-arm64) echo aarch64-apple-darwin ;;
    *) return 1 ;;
  esac
}

download() {
  t=$(target) || { say "no prebuilt library for $(uname -s) $(uname -m)"; return 1; }
  [ -d .git ] || git rev-parse --git-dir >/dev/null 2>&1 || { say "not a git checkout; can't tell which prebuilt library matches"; return 1; }
  key=$(sh scripts/native-key.sh) || return 1
  name="reviewer_native-$key-$t.so"
  base="${REVIEWER_NVIM_DOWNLOAD_URL:-https://github.com/$REPO/releases/download/native}"
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  say "downloading the prebuilt library ($name)..."
  if ! fetch "$base/$name" "$tmp/lib.so" || ! fetch "$base/$name.sha256" "$tmp/lib.sha256"; then
    say "no prebuilt library for this version (it may be too old or not built yet)"
    return 1
  fi
  expected=$(cut -d' ' -f1 < "$tmp/lib.sha256")
  actual=$(sha256_of "$tmp/lib.so")
  if [ "$expected" != "$actual" ]; then
    say "checksum mismatch for $name (expected $expected, got $actual); not using it"
    return 1
  fi
  install_lib "$tmp/lib.so"
}

build_from_source() {
  if ! command -v cargo >/dev/null 2>&1; then
    say "cargo not found. Install Rust (https://rustup.rs) and run build.sh again." >&2
    exit 1
  fi
  case "$(uname -s)" in
    Darwin) lib=target/release/libreviewer_native.dylib ;;
    Linux | *BSD) lib=target/release/libreviewer_native.so ;;
    *)
      say "$(uname -s) is not supported yet (Linux and macOS only)." >&2
      exit 1
      ;;
  esac
  say "building the native library (cargo build --release)..."
  cargo build --release
  # Neovim looks for "lua/<name>.so" on every Unix, including macOS (.dylib).
  # Copy rather than symlink so `cargo clean` doesn't break the plugin.
  install_lib "$lib"
}

if [ "${REVIEWER_NVIM_BUILD_FROM_SOURCE:-}" = 1 ]; then
  build_from_source
elif ! download; then
  say "building from source instead"
  build_from_source
fi
