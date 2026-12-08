#!/bin/sh
# Build the pinned DeckCraft web bundle from source with the patches in
# deckcraft/patches/ applied, into deckcraft/dist.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="$(cat "$ROOT/deckcraft/VERSION")"
REV="$(cat "$ROOT/deckcraft/REVISION")"
DEST="$ROOT/deckcraft/dist"
SRC="${DECKCRAFT_SRC:-}"
if [ -z "$SRC" ]; then
  SRC="$(mktemp -d)/deckcraft"
  sh "$ROOT/scripts/retry.sh" 6 sh "$ROOT/scripts/clone-pinned.sh" https://github.com/storytold/deckcraft "$REV" "$SRC"
fi
cd "$SRC"
sh "$ROOT/scripts/verify-pinned-revision.sh" "$SRC" "$REV"
git restore .
for p in "$ROOT"/deckcraft/patches/*.patch; do
  [ -e "$p" ] || continue
  git apply "$p"
done
(cd apps/deckcraft-web && trunk build --release)
rm -rf "$DEST"
mkdir -p "$DEST"
cp -a dist/web/. "$DEST/"
echo "DeckCraft $VER installed to $DEST"
