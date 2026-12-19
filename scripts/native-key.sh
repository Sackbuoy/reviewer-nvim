#!/bin/sh
# Prints the key that names a prebuilt native library: a hash of the
# committed Rust sources at HEAD. Commits that don't touch these files share
# a key, so they reuse the same binary. Used by CI (to name uploads) and by
# build.sh (to find the binary matching the installed checkout).
set -eu
cd "$(dirname "$0")/.."
if command -v sha256sum >/dev/null 2>&1; then
  hash() { sha256sum; }
else
  hash() { shasum -a 256; }
fi
git ls-tree -r HEAD -- src Cargo.toml Cargo.lock build.rs .cargo | hash | cut -c1-16
