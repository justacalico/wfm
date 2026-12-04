#!/bin/sh
# Build the pinned FilmCraft native binary from source with the shared
# patches in filmcraft/patches/ plus the native-only ones in
# filmcraft/patches-native/ applied, into desktop/craft/wfm-filmcraft.
# Linux needs: alsa-lib, libxkbcommon, wayland, libxcb, gtk3 dev packages.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="$(cat "$ROOT/filmcraft/VERSION")"
TARGET=""
while [ $# -gt 0 ]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    *) echo "usage: $0 --target <rust-triple>" >&2; exit 2 ;;
  esac
done
[ -n "$TARGET" ] || { echo "usage: $0 --target <rust-triple>" >&2; exit 2; }
DEST="$ROOT/desktop/craft"
SRC="${FILMCRAFT_SRC:-}"
if [ -z "$SRC" ]; then
  SRC="$(mktemp -d)/filmcraft"
  sh "$ROOT/scripts/retry.sh" 6 sh -c 'git -c core.autocrlf=false clone --depth 1 --branch "$1" "$2" "$3" || { rm -rf "$3"; exit 1; }' _ "v${VER}" https://github.com/storytold/filmcraft "$SRC"
fi
cd "$SRC"
git clean -fd
git restore .
for p in "$ROOT"/filmcraft/patches/*.patch "$ROOT"/filmcraft/patches-native/*.patch; do
  git apply "$p"
done
cargo build --release --target "$TARGET" -p filmcraft -p filmcraft-cli
BIN=filmcraft
CLI_BIN=filmcraft-cli
OUT=wfm-filmcraft
CLI_OUT=wfm-filmcraft-cli
case "$TARGET" in
  *windows*) BIN=filmcraft.exe; CLI_BIN=filmcraft-cli.exe; OUT=wfm-filmcraft.exe; CLI_OUT=wfm-filmcraft-cli.exe ;;
esac
TARGET_DIR="${CARGO_TARGET_DIR:-target}"
mkdir -p "$DEST"
cp "$TARGET_DIR/$TARGET/release/$BIN" "$DEST/$OUT"
cp "$TARGET_DIR/$TARGET/release/$CLI_BIN" "$DEST/$CLI_OUT"
echo "FilmCraft $VER (patched, native) installed to $DEST/$OUT"
echo "filmcraft-cli $VER (patched, native) installed to $DEST/$CLI_OUT"
