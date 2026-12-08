#!/bin/sh
# Build the pinned FilmCraft web bundle from source with the patches in
# filmcraft/patches/ applied, into filmcraft/dist, plus the matching
# filmcraft-cli the server needs for renders and inspect.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="$(cat "$ROOT/filmcraft/VERSION")"
REV="$(cat "$ROOT/filmcraft/REVISION")"
DEST="$ROOT/filmcraft/dist"
SRC="${FILMCRAFT_SRC:-}"
if [ -z "$SRC" ]; then
  SRC="$(mktemp -d)/filmcraft"
  sh "$ROOT/scripts/retry.sh" 6 sh "$ROOT/scripts/clone-pinned.sh" https://github.com/storytold/filmcraft "$REV" "$SRC"
fi
cd "$SRC"
sh "$ROOT/scripts/verify-pinned-revision.sh" "$SRC" "$REV"
git restore .
for p in "$ROOT"/filmcraft/patches/*.patch; do
  git apply "$p"
done
cargo xtask web
cargo build --release -p filmcraft-cli
rm -rf "$DEST"
mkdir -p "$DEST"
cp -a target/web/dist/. "$DEST/"
cp target/release/filmcraft-cli "$ROOT/filmcraft/filmcraft-cli"
echo "FilmCraft $VER (patched) installed to $DEST"
echo "filmcraft-cli $VER (patched) installed to $ROOT/filmcraft/filmcraft-cli"
