#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"

cat >"$TMP/bin/gh" <<'SH'
#!/bin/bash
set -euo pipefail
args="$*"
if [ "${1:-}" = workflow ] && [ "${2:-}" = run ]; then
  exit 0
fi
if [ "${1:-}" = api ]; then
  case "$args" in
    *actions/workflows/platform-build.yml/runs*)
      now=$(date -u +%Y-%m-%dT%H:%M:%SZ)
      printf '{"workflow_runs":[{"id":123,"created_at":"%s","head_branch":"main","display_title":"platform-456"}]}' "$now"
      exit 0
      ;;
    *actions/runs/123/attempts/1/jobs*)
      cat "$JOBS_FIXTURE"
      exit 0
      ;;
    *actions/runs/123*)
      printf '{"status":"completed","conclusion":"failure","html_url":"https://example.test/run","run_attempt":1}'
      exit 0
      ;;
  esac
fi
echo "unexpected gh invocation: $args" >&2
exit 1
SH

cat >"$TMP/bin/sleep" <<'SH'
#!/bin/sh
exit 0
SH
chmod +x "$TMP/bin/gh" "$TMP/bin/sleep"

cat >"$TMP/missing.json" <<'JSON'
{"jobs":[
{"name":"Build android","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Build ios","conclusion":"cancelled","steps":[],"runner_id":0,"runner_name":""},
{"name":"Desktop app linux-x86_64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app linux-aarch64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app macos-arm64","conclusion":"cancelled","steps":[],"runner_id":0,"runner_name":""},
{"name":"Desktop app windows-x64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"}
]}
JSON

cat >"$TMP/failed.json" <<'JSON'
{"jobs":[
{"name":"Build android","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Build ios","conclusion":"failure","steps":[{"conclusion":"failure"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app linux-x86_64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app linux-aarch64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app macos-arm64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"},
{"name":"Desktop app windows-x64","conclusion":"success","steps":[{"conclusion":"success"}],"runner_id":1,"runner_name":"runner"}
]}
JSON

run_case() {
  local fixture="$1"
  local output="$TMP/output.txt"
  rm -f "$output" "$TMP/stdout" "$TMP/stderr"
  set +e
  (
    cd "$ROOT"
    PATH="$TMP/bin:$PATH" \
    JOBS_FIXTURE="$fixture" \
    GITHUB_REF_NAME=main \
    GITHUB_SHA=0123456789abcdef \
    GITHUB_REPOSITORY=owner/repo \
    GITHUB_RUN_ID=456 \
    GITHUB_OUTPUT="$output" \
    VERSION=1.2.3 \
    bash scripts/platform-release-build.sh
  ) >"$TMP/stdout" 2>"$TMP/stderr"
  local status=$?
  set -e
  printf '%s\n' "$status"
}

status=$(run_case "$TMP/missing.json")
[ "$status" = 0 ] || {
  echo "missing-runner case exited $status" >&2
  cat "$TMP/stderr" >&2
  exit 1
}
grep -q '^run_id=123$' "$TMP/output.txt"
grep -q '^mobile_missing=\["ios"\]$' "$TMP/output.txt"
grep -q '^desktop_missing=\["macos-arm64"\]$' "$TMP/output.txt"
grep -q 'runner unavailable' "$TMP/stdout"

echo "ok runner-starved platforms are omitted"

status=$(run_case "$TMP/failed.json")
[ "$status" = 1 ] || {
  echo "started-failure case exited $status" >&2
  cat "$TMP/stderr" >&2
  exit 1
}
grep -q 'Build ios finished as failure' "$TMP/stderr"

echo "ok started platform failures block the release"
