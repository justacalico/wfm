#!/bin/sh
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VER="$(cat "$ROOT/filmcraft/VERSION")"
REV="$(cat "$ROOT/filmcraft/REVISION")"
DEVICE_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --device-only) DEVICE_ONLY=1; shift ;;
    *) echo "usage: $0 [--device-only]" >&2; exit 2 ;;
  esac
done
DEST="$ROOT/filmcraft/ios/lib"
CACHE="$ROOT/.cache/filmcraft-ios"
if [ -z "${CARGO_TARGET_DIR+x}" ]; then
  CARGO_TARGET_DIR="$CACHE/target"
  export CARGO_TARGET_DIR
fi

sync_repo() {
  repo=$1
  rev=$2
  dest=$3
  tag=${4:-}
  current=
  if [ -d "$dest/.git" ]; then
    current=$(git -C "$dest" rev-parse HEAD 2>/dev/null || true)
  fi
  if [ "$current" != "$rev" ]; then
    sh "$ROOT/scripts/clone-pinned.sh" "$repo" "$rev" "$dest" "$tag"
  fi
}

SRC="${FILMCRAFT_SRC:-$CACHE/src}"
sync_repo https://github.com/storytold/filmcraft "$REV" "$SRC" "v${VER}"
sh "$ROOT/scripts/verify-pinned-revision.sh" "$SRC" "$REV"

cd "$SRC"
git clean -fd
git restore .
for p in "$ROOT"/filmcraft/patches/*.patch "$ROOT"/filmcraft/patches-native/*.patch "$ROOT"/filmcraft/patches-ios/0001-embedded.patch; do
  git apply "$p"
done

eval "$(python3 - "$SRC/Cargo.toml" <<'PYREV'
import re
import sys
from pathlib import Path

text = Path(sys.argv[1]).read_text()
for repo in ("winit", "egui"):
    match = re.search(rf'git = "https://github\.com/storytold/{repo}\.git", rev = "([0-9a-f]{{40}})"', text)
    if not match:
        raise SystemExit(f"missing pinned storytold/{repo} revision")
    print(f"{repo.upper()}_REV={match.group(1)}")
PYREV
)"

WINIT_SRC="${WINIT_SRC:-$CACHE/winit}"
EGUI_SRC="${EGUI_SRC:-$CACHE/egui}"
sync_repo https://github.com/storytold/winit "$WINIT_REV" "$WINIT_SRC"
sync_repo https://github.com/storytold/egui "$EGUI_REV" "$EGUI_SRC"
sh "$ROOT/scripts/verify-pinned-revision.sh" "$WINIT_SRC" "$WINIT_REV"
sh "$ROOT/scripts/verify-pinned-revision.sh" "$EGUI_SRC" "$EGUI_REV"

cd "$WINIT_SRC"
git clean -fd
git restore .
git apply "$ROOT/filmcraft/patches-ios/winit.patch"
cd "$EGUI_SRC"
git clean -fd
git restore .
git apply "$ROOT/filmcraft/patches-ios/egui.patch"

python3 - "$SRC/Cargo.toml" "$WINIT_SRC" "$EGUI_SRC" <<'PY'
import re
import sys
from pathlib import Path

path = Path(sys.argv[1])
winit = Path(sys.argv[2]).resolve()
egui = Path(sys.argv[3]).resolve()
text = path.read_text()
text = re.sub(
    r'winit = \{ git = "https://github\.com/storytold/winit\.git", rev = "[0-9a-f]{40}" \}',
    f'winit = {{ path = "{winit}" }}',
    text,
)
def replace_egui(match):
    name = match.group(1)
    return f'{name} = {{ path = "{egui}/crates/{name}" }}'
text = re.sub(
    r'(?m)^([A-Za-z0-9_-]+) = \{ git = "https://github\.com/storytold/egui\.git", rev = "[0-9a-f]{40}" \}',
    replace_egui,
    text,
)
path.write_text(text)
PY

if ! grep -q 'path = ' "$SRC/Cargo.toml"; then
  echo "failed to point FilmCraft at the patched winit and egui sources" >&2
  exit 1
fi

build_target() {
  triple=$1
  platform=$2
  cd "$SRC"
  IPHONEOS_DEPLOYMENT_TARGET=15.0 cargo build --release --target "$triple" -p filmcraft-ios
  target_dir="${CARGO_TARGET_DIR:-target}"
  case "$target_dir" in
    /*) ;;
    *) target_dir="$SRC/$target_dir" ;;
  esac
  mkdir -p "$DEST/$platform"
  cp "$target_dir/$triple/release/libfilmcraft_ios.a" "$DEST/$platform/libfilmcraft_ios.a"
}

build_target aarch64-apple-ios iphoneos
if [ "$DEVICE_ONLY" -eq 0 ]; then
  build_target aarch64-apple-ios-sim iphonesimulator
fi
echo "FilmCraft $VER iOS static libraries installed under $DEST"
