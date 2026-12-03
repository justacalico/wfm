#!/bin/sh
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:-}"
cd "$ROOT/desktop/updater"
if [ -n "$TARGET" ]; then
  cargo build --release --locked --target "$TARGET"
  BIN="target/$TARGET/release/wfm-updater"
else
  cargo build --release --locked
  BIN="target/release/wfm-updater"
fi
OUT=wfm-updater
case "${TARGET:-}" in
  *windows*) BIN="$BIN.exe"; OUT=wfm-updater.exe ;;
esac
mkdir -p "$ROOT/desktop/craft"
cp "$BIN" "$ROOT/desktop/craft/$OUT"
echo "wfm-updater installed to desktop/craft/$OUT"
