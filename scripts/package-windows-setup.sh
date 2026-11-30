#!/bin/sh
# Compile the per-user Windows installer (desktop/windows/wfm.iss) from a
# flutter windows release bundle. Needs Inno Setup's ISCC on PATH or at the
# default install location. Usage:
# scripts/package-windows-setup.sh <version> [out-dir]
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:?usage: $0 <version> [out-dir]}"
OUT="${2:-artifacts}"
BUNDLE="$ROOT/build/windows/x64/runner/Release"
[ -d "$BUNDLE" ] || { echo "no bundle at $BUNDLE; run flutter build first" >&2; exit 1; }
mkdir -p "$ROOT/$OUT"

ISCC="${ISCC:-iscc}"
command -v "$ISCC" >/dev/null 2>&1 || ISCC="/c/Program Files (x86)/Inno Setup 6/ISCC.exe"
"$ISCC" //DMyAppVersion="$VERSION" \
  "//DSourceDir=$(cygpath -w "$BUNDLE")" \
  "//DOutputDir=$(cygpath -w "$ROOT/$OUT")" \
  "$(cygpath -w "$ROOT/desktop/windows/wfm.iss")"
ls -la "$ROOT/$OUT/"
