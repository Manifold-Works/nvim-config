#!/usr/bin/env bash
# Run tests/test_*.lua (or the files given) in a headless nvim that loads this config.
# `nvim -l` would skip init.lua, so tests go through -c luafile.
set -u
cd "$(dirname "$0")/.."
status=0
files=("$@")
[ ${#files[@]} -eq 0 ] && files=(tests/test_*.lua)
for f in "${files[@]}"; do
  echo "== $f"
  if ! timeout 600 nvim --headless -c "luafile $f"; then
    echo "FAILED: $f"
    status=1
  fi
done
exit $status
