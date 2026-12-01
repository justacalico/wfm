#!/bin/sh
# Build the pinned FilmCraft web bundle from source with the patches in
# filmcraft/patches/ applied, into filmcraft/dist, plus the matching
# filmcraft-cli the server needs for renders and inspect.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="$(cat "$ROOT/filmcraft/VERSION")"
DEST="$ROOT/filmcraft/dist"
SRC="${FILMCRAFT_SRC:-}"
if [ -z "$SRC" ]; then
  SRC="$(mktemp -d)/filmcraft"
  sh "$ROOT/scripts/retry.sh" 6 sh -c 'git clone --depth 1 --branch "$1" "$2" "$3" || { rm -rf "$3"; exit 1; }' _ "v${VER}" https://github.com/storytold/filmcraft "$SRC"
fi
cd "$SRC"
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
