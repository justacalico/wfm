#!/bin/sh
set -eu
src=$1
rev=$2
if [ -d "$src/.git" ] && [ "$(git -C "$src" rev-parse HEAD)" != "$rev" ]; then
  echo "pinned revision mismatch in $src" >&2
  exit 1
fi
