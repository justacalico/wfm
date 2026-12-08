#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

REPO="$TMP/repo"
mkdir -p "$REPO/scripts" "$REPO/web/icons" \
  "$REPO/build/linux/arm64/release/bundle" "$TMP/bin"
cp "$ROOT/scripts/package-linux-pkg.sh" "$REPO/scripts/"
cp "$ROOT/web/icons/Icon-512.png" "$REPO/web/icons/"
touch "$REPO/build/linux/arm64/release/bundle/wfm"

cat >"$TMP/bin/dpkg-deb" <<'SH'
#!/bin/sh
exit 0
SH

cat >"$TMP/bin/rpmbuild" <<'SH'
#!/bin/sh
set -eu
topdir=""
spec=""
while [ $# -gt 0 ]; do
  case "$1" in
    --define)
      case "$2" in
        _topdir\ *) topdir="${2#_topdir }" ;;
      esac
      shift 2
      ;;
    *.spec)
      spec="$1"
      shift
      ;;
    *)
      shift
      ;;
  esac
done
[ -n "$topdir" ] && [ -n "$spec" ]
cp "$spec" "$MOCK_SPEC_OUT"
mkdir -p "$topdir/RPMS/test"
touch "$topdir/RPMS/test/wfm-test.rpm"
SH

cat >"$TMP/bin/rpm" <<'SH'
#!/bin/sh
echo gtk3
if [ "${RPM_TEST_ROCKCHIP:-0}" = 1 ]; then
  echo 'librockchip_mpp.so.1()(64bit)'
fi
SH

chmod +x "$TMP/bin/dpkg-deb" "$TMP/bin/rpmbuild" "$TMP/bin/rpm"
export MOCK_SPEC_OUT="$TMP/wfm.spec"

run_package() {
  (
    cd "$REPO"
    PATH="$TMP/bin:$PATH" \
      MOCK_SPEC_OUT="$MOCK_SPEC_OUT" \
      RPM_TEST_ROCKCHIP="$1" \
      sh scripts/package-linux-pkg.sh 1.0.0 arm64 "artifacts-$1"
  )
}

run_package 0 >"$TMP/positive.log" 2>&1
grep -Fq '%global __requires_exclude ^librockchip_mpp[.]so[.]1.*$' "$MOCK_SPEC_OUT" || {
  echo "rpm spec does not exclude the Rockchip MPP requirement" >&2
  cat "$MOCK_SPEC_OUT" >&2
  exit 1
}
echo "ok rpm spec excludes optional Rockchip dependency"

set +e
run_package 1 >"$TMP/negative.log" 2>&1
status=$?
set -e
[ "$status" -ne 0 ] || {
  echo "packaging succeeded despite a generated Rockchip requirement" >&2
  exit 1
}
grep -q "rpm must not require the optional Rockchip MPP library" "$TMP/negative.log" || {
  echo "missing validation failure" >&2
  cat "$TMP/negative.log" >&2
  exit 1
}
echo "ok generated Rockchip requirements fail packaging"
